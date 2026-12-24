#!/usr/bin/env node

/**
 * Visual review loop for game UI: render a frame directly, gate it
 * deterministically, then ask a VLM only about what a gate cannot measure.
 *
 *   node scripts/vlm-ui-review.ts ui_demo --frames 3 --dry-run
 *   OPENROUTER_API_KEY=... node scripts/vlm-ui-review.ts ui_demo --frames 3
 *
 * No browser and no Playwright are involved: the frame comes from the engine's
 * headless path through the CPU rasterizer, which is also why this runs in CI
 * on Linux where the canvas capture and the Dawn readback both fail.
 *
 * The ordering is the point. `scripts/ui-integrity-gate.ts` proves text
 * overflow, clipping, off-screen nodes, collisions, hit-box drift, and WCAG
 * contrast from the snapshot plus frame PNG; those are settled before a model
 * sees anything, and by default a defect there stops the run. What the model is
 * asked is the residue -- hierarchy, balance, perceptual contrast beyond the
 * crop -- which no measurement settles.
 */

import { execFileSync, type ExecException } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { PNG } from "pngjs";

import { prepareBundle, renderExampleState } from "./render-frame.ts";
import { matrixCells } from "./ui-matrix-utils.ts";
import { analyzeSnapshot } from "./ui-integrity-utils.ts";
import {
  buildReviewHeaders,
  buildReviewPrompt,
  buildReviewRequest,
  deterministicVerdict,
  extractStructuredReview,
  formatReviewReport,
  parseVlmkitDiff,
  parseVlmUiReviewArgs,
  resolveReviewApiConfig,
  vlmUiReviewUsage,
} from "./vlm-ui-review-utils.ts";
import type { HeadlessInputStep, RenderHeadlessFrame } from "./render-frame-utils.ts";
import type { VerificationManifest } from "./ui-matrix-utils.ts";
import type {
  ReviewApiConfig,
  ReviewMessage,
  ReviewRequest,
  UiReview,
  VlmkitDiff,
  VlmUiReviewOptions,
} from "./vlm-ui-review-utils.ts";

/** One frame to review. */
export interface ReviewJob {
  /** Also names the artifacts. */
  state: string;
  frames: number;
  width: number | null;
  height: number | null;
  cursorX: number | null;
  cursorY: number | null;
  keys: number[];
  initialState?: string;
  inputs?: HeadlessInputStep[];
}

export interface ReviewOneOptions
  extends ReviewJob, Pick<VlmUiReviewOptions, "model" | "notes" | "compare" | "forceVlm" | "dryRun"> {
  example: string;
  bundlePath: string;
  outDir: string;
  provider: string;
  renderHeadlessFrame: RenderHeadlessFrame;
}

const REPO_ROOT = dirname(import.meta.dirname);

async function main(argv: string[]) {
  const options = parseVlmUiReviewArgs(argv);
  if (options.help) {
    process.stdout.write(`${vlmUiReviewUsage()}\n`);
    return 0;
  }

  const outDir = options.outDir ?? join(REPO_ROOT, "output", "ui-review", options.example!);
  const { bundlePath, exampleDir } = prepareBundle(options.example!, { build: options.build });
  const { renderHeadlessFrame } = await import("../assets/web/kagura-headless-frame.js");
  const jobs: ReviewJob[] = options.matrix ? matrixReviewJobs(exampleDir) : [options];
  let failed = false;
  for (const job of jobs) {
    const code = await reviewOne({
      ...(options as VlmUiReviewOptions & { example: string }),
      ...job,
      bundlePath,
      renderHeadlessFrame,
      outDir,
    });
    if (code !== 0) failed = true;
  }
  return failed ? 1 : 0;
}

function matrixReviewJobs(exampleDir: string): ReviewJob[] {
  const manifestPath = join(exampleDir, "editor/verification.json");
  const manifest: VerificationManifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  return matrixCells(manifest).map((cell) => ({
    state: cell.name,
    frames: cell.frames,
    width: cell.width,
    height: cell.height,
    initialState: cell.initialState,
    inputs: cell.inputs,
    cursorX: null,
    cursorY: null,
    keys: [],
  }));
}

async function reviewOne(options: ReviewOneOptions) {
  const outDir = options.outDir;
  const { frame, meta, written } = await renderExampleState({
    exampleName: options.example,
    bundlePath: options.bundlePath,
    outDir,
    state: {
      name: options.state,
      frames: options.frames,
      width: options.width,
      height: options.height,
      cursorX: options.cursorX,
      cursorY: options.cursorY,
      keys: options.keys,
      initialState: options.initialState,
      inputs: options.inputs,
    },
    renderHeadlessFrame: options.renderHeadlessFrame,
  });

  const snapshot = frame.uiSnapshot;
  const gate = snapshot == null ? null : analyzeSnapshot(snapshot, { image: PNG.sync.read(frame.png) });
  const verdict = deterministicVerdict({ meta, gate });

  const artifacts = Object.fromEntries(
    Object.entries(written).map(([kind, path]) => [kind, relative(REPO_ROOT, path)]),
  );

  const prompt = buildReviewPrompt({
    example: options.example,
    state: options.state,
    meta,
    snapshot,
    verdict,
    notes: options.notes,
  });
  const config = resolveReviewApiConfig({ provider: options.provider, model: options.model });
  const imageDataUrl = `data:image/png;base64,${frame.png.toString("base64")}`;
  const request = buildReviewRequest({ config, prompt, imageDataUrl });

  mkdirSync(outDir, { recursive: true });
  const promptPath = join(outDir, `${options.state}.prompt.md`);
  writeFileSync(promptPath, `${prompt}\n`);
  artifacts.prompt = relative(REPO_ROOT, promptPath);

  const diff = options.compare == null ? null : diffAgainstBaseline({
    baseline: options.compare,
    current: written.png,
    elements: written.elements ?? null,
  });

  let review: UiReview | null = null;
  let skipReason: string | null = null;
  if (!verdict.ok && !options.forceVlm) {
    skipReason = "the deterministic gate found defects";
  } else if (options.dryRun) {
    skipReason = "--dry-run";
    // The image is megabytes of base64 and adds nothing to a readable bundle;
    // the PNG itself is already written next to it.
    const requestPath = join(outDir, `${options.state}.request.json`);
    writeFileSync(
      requestPath,
      `${JSON.stringify({ ...request, messages: redactImages(request.messages) }, null, 2)}\n`,
    );
    artifacts.request = relative(REPO_ROOT, requestPath);
  } else {
    review = await callReviewApi({ config, request });
    const reviewPath = join(outDir, `${options.state}.review.json`);
    writeFileSync(reviewPath, `${JSON.stringify(review, null, 2)}\n`);
    artifacts.review = relative(REPO_ROOT, reviewPath);
  }

  const report = formatReviewReport({
    example: options.example,
    state: options.state,
    meta,
    verdict,
    review,
    skipReason,
    diff,
    artifacts,
  });
  const reportPath = join(outDir, `${options.state}.report.md`);
  writeFileSync(reportPath, report);
  process.stdout.write(report);
  if (skipReason != null && skipReason !== "--dry-run") {
    process.stdout.write(`\nVLM review skipped: ${skipReason}. Re-run with --force-vlm to override.\n`);
  }
  process.stdout.write(`\nreport: ${relative(REPO_ROOT, reportPath)}\n`);

  // A deterministic defect fails the run; the VLM's judgement never does. A
  // subjective opinion must not be able to break a build.
  return verdict.ok ? 0 : 1;
}

/**
 * Ask vlmkit what changed between the baseline and this frame, and which UI
 * node owns the change. This is the half of the loop that closes a fix: it says
 * whether the edit moved the pixels it was supposed to move.
 */
function diffAgainstBaseline({ baseline, current, elements }: {
  baseline: string;
  current: string;
  elements: string | null;
}): VlmkitDiff {
  if (!existsSync(baseline)) {
    throw new Error(`baseline frame not found: ${baseline}`);
  }
  const args = ["exec", "vlmkit", "diff", "png", baseline, current];
  if (elements != null) args.push("--elements-json", elements);
  try {
    const stdout = execFileSync("pnpm", args, { cwd: REPO_ROOT, encoding: "utf8" });
    return parseVlmkitDiff(stdout);
  } catch (error) {
    // vlmkit exits non-zero when a diff exceeds its own threshold, and the
    // report is still on stdout -- a difference is the expected outcome here.
    const stdout = (error as ExecException).stdout;
    if (typeof stdout === "string" && stdout.includes("diff:")) return parseVlmkitDiff(stdout);
    throw error;
  }
}

function redactImages(messages: ReviewMessage[]): ReviewMessage[] {
  return messages.map((message) => {
    if (!Array.isArray(message.content)) return message;
    return {
      ...message,
      content: message.content.map((part) =>
        part.type === "image_url" ? { type: "image_url", image_url: { url: "<frame png omitted>" } } : part,
      ),
    };
  });
}

async function callReviewApi({ config, request }: { config: ReviewApiConfig; request: ReviewRequest }) {
  const apiKey = process.env[config.apiKeyEnv];
  if (!apiKey) {
    throw new Error(
      `${config.apiKeyEnv} is not set. Use --dry-run to build the request without calling the API.`,
    );
  }
  const response = await fetch(config.apiUrl, {
    method: "POST",
    headers: buildReviewHeaders({ apiKey, provider: config.provider }),
    body: JSON.stringify(request),
  });
  if (!response.ok) {
    const body = await response.text();
    throw new Error(`${config.provider} returned ${response.status}: ${body.slice(0, 400)}`);
  }
  return extractStructuredReview(await response.json());
}

if (process.argv[1] === new URL(import.meta.url).pathname) {
  main(process.argv.slice(2)).then(
    (code) => {
      process.exitCode = code;
    },
    (error) => {
      process.stderr.write(`${error.message}\n`);
      process.exitCode = 1;
    },
  );
}

export { main, matrixReviewJobs, reviewOne };
