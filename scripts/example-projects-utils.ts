// Which example/editor-example projects `just check-examples` and
// `just test-examples` run, for a given target, and how that list splits across
// CI shards.
//
// This used to be shell embedded in two long justfile lines. It moved here for
// two reasons: the skip rules are the kind of thing that silently stops covering
// something (a project that skips everywhere is a project nobody builds), and
// sharding needs the list to be the same on every runner. `scripts/*.test.ts`
// runs in CI, so the rules are now pinned by tests.
//
// Kept side-effect-free -- the filesystem scan lives in `example-projects.ts`
// so these rules can be tested without a repo layout.
import { EXTERNAL_EXAMPLES } from "./moon-check-catalog.ts";

export interface ExampleProject {
  /** Relative to the repository, with forward slashes. */
  dir: string;
  srcPkg?: string | null;
}

export interface ClassifiedProject {
  dir: string;
  run: boolean;
  /** Why the project is skipped; null when it runs. */
  reason: string | null;
}

/** `mode` is "check" or "test"; any other value is refused. */
export interface ProjectFilter {
  target: string;
  mode: string;
}

export interface Shard {
  shard: number;
  shardTotal: number;
}

// `examples/<category>/<name>` nests one level deeper than the editor tools'
// flat `editor/<tool>/examples/<name>`, so each root carries its own depth.
export const EXAMPLE_PROJECT_ROOTS = [
  { path: "examples", depth: 2 },
  { path: "editor/modeling3d/examples", depth: 1 },
  { path: "editor/effect-studio/examples", depth: 1 },
];

// These two build against a `mizchi/crater` checkout that is not in this repo,
// so they cannot be built in CI at all.
const CRATER_DEPENDENTS = EXTERNAL_EXAMPLES;

// Checked but not tested on native. The effect studio's test binary is not
// expected to link there, and hacknslash_3d opens its window in a package of
// its own, which the rule below does not see. native_triangle has no tests, and
// `moon test` would rebuild the tests of everything it depends on.
const NATIVE_CHECK_ONLY = new Set([
  "examples/games/hacknslash_3d",
  "examples/smoke/native_triangle",
  "editor/effect-studio/examples/effect_studio",
]);

// An executable that opens a window builds the renderer, GLFW and audio for its
// tests, although its rules are tested on js as well. macOS runners are
// expensive, so on native one of them stands for all.
const HOST_MARKER = /runtime_hooks|kagura_modeling3d\/native/;
const NATIVE_TESTED_HOSTS = new Set(["examples/smoke/runtime_smoke"]);

/**
 * Decide whether one project runs, and say why when it does not.
 *
 * `project.srcPkg` is the root `moon.pkg` text (falling back to `src/moon.pkg`),
 * or null when neither exists. `mode` is "check" or "test": the native skips below apply only to
 * `test`, because checking never links.
 */
export function classifyExampleProject(
  project: ExampleProject,
  { target, mode }: ProjectFilter,
): ClassifiedProject {
  const { dir, srcPkg = null } = project;
  if (mode !== "check" && mode !== "test") {
    throw new RangeError(`mode must be "check" or "test", got ${mode}`);
  }
  const skip = (reason: string) => ({ dir, run: false, reason });
  if (CRATER_DEPENDENTS.has(dir)) {
    return skip("depends on out-of-repo mizchi/crater checkout");
  }
  const supported = srcPkg
    ?.match(/^\s*supported_targets\s*=\s*"([^"]+)"/m)?.[1]
    .split("+");
  if (supported && !supported.includes(target)) {
    return skip(`supports ${supported.join("+")} only`);
  }
  if (mode === "test" && target === "native") {
    if (HOST_MARKER.test(srcPkg ?? "") && !NATIVE_TESTED_HOSTS.has(dir)) {
      return skip("opens a window; its tests run on js");
    }
    if (NATIVE_CHECK_ONLY.has(dir)) {
      return skip("native test limited to check-only");
    }
  }
  return { dir, run: true, reason: null };
}

/** "2/5" -> { shard: 2, shardTotal: 5 }. 1-based, so "1/1" means run everything. */
export function parseShard(spec: string): Shard {
  const match = /^([0-9]+)\/([0-9]+)$/.exec(String(spec));
  if (!match) {
    throw new RangeError(`shard must look like "2/5", got ${spec}`);
  }
  const shard = Number(match[1]);
  const shardTotal = Number(match[2]);
  if (shardTotal < 1) throw new RangeError("shard total must be at least 1");
  if (shard < 1 || shard > shardTotal) {
    throw new RangeError(`shard ${shard} is outside 1..${shardTotal}`);
  }
  return { shard, shardTotal };
}

/**
 * Split the list round-robin rather than in contiguous blocks.
 *
 * Contiguous blocks would put all of `examples/games/*` on one runner, and the
 * games are the expensive ones -- neighbours in this list have similar cost
 * because they sort by category. Interleaving spreads that without needing a
 * per-project cost table to keep up to date.
 */
export function shardExampleProjects(dirs: string[], { shard, shardTotal }: Shard) {
  if (!Number.isSafeInteger(shardTotal) || shardTotal < 1) {
    throw new RangeError("shard total must be a positive integer");
  }
  if (!Number.isSafeInteger(shard) || shard < 1 || shard > shardTotal) {
    throw new RangeError(`shard ${shard} is outside 1..${shardTotal}`);
  }
  return dirs.filter((_dir, index) => index % shardTotal === shard - 1);
}

/**
 * Classify every project, then keep this shard's share of the ones that run.
 *
 * Sharding is applied *after* the skips so the runnable projects divide evenly.
 * Sharding first would hand one runner a shard that is mostly skips -- on native
 * that matters, because only a fraction of the projects link there.
 */
export function selectExampleProjects(
  projects: ExampleProject[],
  { target, mode, shard, shardTotal }: ProjectFilter & Shard,
) {
  const classified = projects.map((project) =>
    classifyExampleProject(project, { target, mode }),
  );
  const skipped = classified.filter((entry) => !entry.run);
  const runnable = classified
    .filter((entry) => entry.run)
    .map((entry) => entry.dir);
  return {
    skipped,
    selected: shardExampleProjects(runnable, { shard, shardTotal }),
    runnableCount: runnable.length,
  };
}
