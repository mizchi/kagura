// Video -> frames -> 3D pose -> motion of a playable character.
//
//   just motion stroll "--url <url> --from 1 --to 6 --character knight --as walk"
//
// yt-dlp downloads, vlmkit cuts the video into timed frames, and MediaPipe finds
// the body in a local browser page. The results stay in output/motions/<name>/.
import { execFile } from "node:child_process";
import type { ExecFileException } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync } from "node:fs";
import { mkdir, readFile, readdir, rm } from "node:fs/promises";
import { basename, relative, resolve } from "node:path";
import { promisify } from "node:util";

import sharp from "sharp";
import type { OverlayOptions } from "sharp";

import { replaceFile, withLock, writeJson } from "./character-files.ts";
import type { CharacterIndex } from "./character-pipeline-utils.ts";
import { withPage } from "./motion-browser.ts";
import { addMotion, modelHeight, readSkeleton } from "./motion-glb.ts";
import {
  airHeights,
  closeLoop,
  correctLean,
  faceFront,
  findLoop,
  hiddenLimbs,
  mainHeading,
  naturalPace,
  resample,
  solveMotion,
} from "./motion-solve.ts";
import type { Detection, PoseLandmarks } from "./motion-solve.ts";
import {
  FPS,
  MOTIONS,
  USAGE,
  WHOLE_VIDEO_SECONDS,
  chooseRange,
  motionPaths,
  parseMotionArgs,
  sourceRecord,
  thinFrames,
  useMotion,
} from "./motion-utils.ts";
import type { Crop, MotionOptions, MotionPaths, MovingCharacter, VideoInfo } from "./motion-utils.ts";

/** A picture cut out of the video, as listed in vlmkit's `frames.json`. */
interface VideoFrame {
  /** Relative to the manifest. */
  file: string;
  atMs: number;
}

/** What `pose.json` holds for each picture. */
type FrameDetection = VideoFrame & Detection;

/** What yt-dlp writes about a download, as far as it is used here. */
interface DownloadInfo {
  ext: string;
  title: string;
  channel?: string;
  uploader?: string;
  webpage_url: string;
  license?: string | null;
}

interface CheckRequest {
  model: string;
  clip: string;
  /** Length of the clip. */
  seconds: number;
  heading: number;
  /** Time in the video of a time in the clip, both from the start. */
  sourceMs: (time: number) => number;
  crop: Crop | null;
}

const POSE_MODEL =
  "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_heavy/float16/1/pose_landmarker_heavy.task";
const POSE_MODEL_SHA256 = "64437af838a65d18e5ba7a0d39b465540069bc8aae8308de3e318aad31fcbc7b";

const exec = promisify(execFile);
const log = (step: string, message: string) => console.log(`[${step}] ${message}`);
const sha256 = (value: string | Uint8Array) => createHash("sha256").update(value).digest("hex");
const digest = (value: unknown) => sha256(JSON.stringify(value)).slice(0, 16);
const readJson = async <T>(path: string): Promise<T> => JSON.parse(await readFile(path, "utf8"));
const here = (path: string) => relative(process.cwd(), path);

async function run(command: string, args: string[], missing: string) {
  try {
    return (await exec(command, args, { maxBuffer: 1 << 28 })).stdout;
  } catch (error) {
    if ((error as ExecFileException).code === "ENOENT") throw new Error(missing);
    throw new Error(`${command} failed: ${((error as ExecFileException).stderr || (error as Error).message).trim().slice(-800)}`);
  }
}

const vlmkit = (...args: string[]) =>
  run(resolve(import.meta.dirname, "../node_modules/.bin/vlmkit"), args, "vlmkit is missing; run pnpm install");

/** yt-dlp from the PATH, or run through uv. */
async function ytDlp(args: string[]) {
  const missing = "yt-dlp is missing; install yt-dlp or uv, or download the video yourself and pass --video";
  const flags = ["--js-runtimes", "node", "--no-playlist", ...args];
  const installed = await exec("yt-dlp", ["--version"]).then(() => true, () => false);
  try {
    return await (installed
      ? run("yt-dlp", flags, missing)
      : run("uvx", ["--from", "yt-dlp[default]", "yt-dlp", ...flags], missing));
  } catch (error) {
    if (!/\b429\b|not a bot/i.test((error as Error).message)) throw error;
    throw new Error(
      "the site refuses downloads from this machine for now; try again later, or pass a file you have with --video",
    );
  }
}

async function fetchVideo(options: MotionOptions, paths: MotionPaths): Promise<VideoInfo> {
  if (options.video) {
    return { file: resolve(options.video), title: basename(options.video) };
  }
  await ytDlp([
    "--force-overwrites",
    "--write-info-json",
    "-f", "bv*[height<=1080][ext=mp4]/bv*[height<=1080]/b",
    "-o", resolve(paths.work, "video.%(ext)s"),
    "--", options.url,
  ]);
  const infoPath = resolve(paths.work, "video.info.json");
  const info = await readJson<DownloadInfo>(infoPath);
  await rm(infoPath);
  return {
    file: resolve(paths.work, `video.${info.ext}`),
    title: info.title,
    author: info.channel ?? info.uploader,
    url: info.webpage_url,
    license: info.license ?? null,
  };
}

const videoSeconds = async (file: string) =>
  Number(await run(
    "ffprobe",
    ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", file],
    "ffprobe is missing; install ffmpeg",
  ));

async function poseModel() {
  const path = resolve("output/motions/pose_landmarker_heavy.task");
  if (existsSync(path) && sha256(await readFile(path)) === POSE_MODEL_SHA256) return path;
  log("pose", "downloading the pose model (30 MB, once)");
  const response = await fetch(POSE_MODEL);
  if (!response.ok) throw new Error(`the pose model could not be downloaded: ${response.status}`);
  const bytes = Buffer.from(await response.arrayBuffer());
  if (sha256(bytes) !== POSE_MODEL_SHA256) throw new Error("the downloaded pose model is not the expected file");
  await replaceFile(path, bytes);
  return path;
}

async function detectPoses(options: MotionOptions, paths: MotionPaths, frames: VideoFrame[]) {
  const { width, height } = await sharp(resolve(paths.frames, frames[0].file)).metadata();
  const [x, y, w, h] = options.crop ?? [0, 0, width, height];
  if (x + w > width || y + h > height) throw new Error(`--crop goes outside the ${width}x${height} video`);
  return withPage(await poseModel(), async (page, share) => {
    await page.evaluate(() => window.startDetection());
    const detections: FrameDetection[] = [];
    for (const [i, { file, atMs }] of frames.entries()) {
      const found = await page.evaluate(
        ([url, at, crop]) => window.detect(url, at, crop),
        [share(resolve(paths.frames, file)), atMs, options.crop] as const,
      );
      detections.push({ atMs, file, ...found });
      if ((i + 1) % 50 === 0) log("pose", `${i + 1} of ${frames.length} frames`);
    }
    return detections;
  });
}

/** Source above, character below, at eight moments of the finished motion. */
async function drawCheck(
  paths: MotionPaths,
  detections: FrameDetection[],
  { model, clip, seconds, heading, sourceMs, crop }: CheckRequest,
) {
  const [size, count] = [260, 8];
  const times = Array.from({ length: count }, (_, i) => (seconds * i) / count);
  const drawn = await withPage(null, (page, share) =>
    page.evaluate((request) => window.drawPoses(request), { model: share(model), clip, times, heading, size }));
  const found = detections.filter(({ image }) => image) as (FrameDetection & PoseLandmarks)[];
  const tiles: OverlayOptions[] = [];
  for (const [i, time] of times.entries()) {
    const at = sourceMs(time);
    const { file, image } = found.reduce((a, b) => (Math.abs(b.atMs - at) < Math.abs(a.atMs - at) ? b : a));
    const range = (offset: number) => {
      const values = image.filter((_, k) => k % 4 === offset);
      return [Math.min(...values), Math.max(...values)];
    };
    const [[x0, x1], [y0, y1]] = [range(0), range(1)];
    const half = Math.ceil(Math.max(x1 - x0, y1 - y0) * 0.62);
    const [left, top] = [
      Math.round((x0 + x1) / 2 + (crop?.[0] ?? 0)) - half,
      Math.round((y0 + y1) / 2 + (crop?.[1] ?? 0)) - half,
    ];
    const picture = sharp(resolve(paths.frames, file));
    const { width, height } = await picture.metadata();
    const inside = {
      left: Math.max(0, left), top: Math.max(0, top),
      right: Math.min(width, left + half * 2), bottom: Math.min(height, top + half * 2),
    };
    const part = await picture
      .extract({ left: inside.left, top: inside.top, width: inside.right - inside.left, height: inside.bottom - inside.top })
      .extend({
        left: inside.left - left, top: inside.top - top,
        right: left + half * 2 - inside.right, bottom: top + half * 2 - inside.bottom,
        background: "#f4f4f4",
      })
      .toBuffer();
    tiles.push(
      { input: await sharp(part).resize(size, size).toBuffer(), left: i * size, top: 0 },
      { input: Buffer.from(drawn[i].split(",")[1], "base64"), left: i * size, top: size },
    );
  }
  const sheet = sharp({ create: { width: size * count, height: size * 2, channels: 3, background: "#f4f4f4" } });
  await replaceFile(paths.check, await sheet.composite(tiles).png().toBuffer());
}

async function main() {
  const options = parseMotionArgs(process.argv.slice(2));
  const paths = motionPaths(options);
  if (!existsSync(paths.index) || !existsSync(paths.model)) {
    throw new Error(`${options.game} has no character ${options.character}; make it with "just character" first`);
  }
  if (!(await readJson<CharacterIndex>(paths.index)).characters.some(({ id }) => id === options.character)) {
    throw new Error(`${options.character} is not in ${here(paths.index)}`);
  }
  const joints = await readSkeleton(await readFile(paths.model));
  if (joints.LeftWing) throw new Error(`${options.character} has wings; only human bodies can be read from a video`);
  await mkdir(paths.work, { recursive: true });

  const state: Record<string, string> = !options.fresh && existsSync(paths.state) ? await readJson(paths.state) : {};
  const step = async (name: string, key: string, isThere: () => boolean, work: () => Promise<void>) => {
    if (state[name] === key && isThere()) return log(name, "already done");
    // An interruption must not leave the old key next to new files.
    delete state[name];
    await writeJson(paths.state, state);
    await work();
    state[name] = key;
    await writeJson(paths.state, state);
  };

  const fetchKey = digest(options.url || sha256(await readFile(options.video)));
  await step("fetch", fetchKey, () => existsSync(paths.info), async () => {
    const info = await fetchVideo(options, paths);
    await writeJson(paths.info, info);
    log("fetch", `${info.title}${info.author ? ` (${info.author})` : ""}`);
  });
  // The same content may have moved to another path.
  if (options.video) await writeJson(paths.info, await fetchVideo(options, paths));
  const info = await readJson<VideoInfo>(paths.info);
  if (!existsSync(info.file)) throw new Error(`${here(info.file)} is gone; run again with --fresh`);
  if (options.url) {
    log("fetch", `license: ${info.license ?? "not stated"}`);
    if (!/creative commons/i.test(info.license ?? "")) {
      log("fetch", "check that you may use this video before you publish the motion");
    }
  }

  const range = chooseRange(options, await videoSeconds(info.file));
  if (!range) {
    const folder = resolve(paths.work, "overview");
    await rm(folder, { recursive: true, force: true });
    await vlmkit("scan", "video", info.file, "--overview", "--out", folder);
    await vlmkit("snapshot", "strip", "--manifest", resolve(folder, "frames.json"), "--out", paths.overview);
    log("frames", `the video is longer than ${WHOLE_VIDEO_SECONDS} s; pick --from and --to from ${here(paths.overview)}`);
    process.exitCode = 2;
    return;
  }

  const framesKey = digest([fetchKey, range]);
  const manifest = resolve(paths.frames, "frames.json");
  await step("frames", framesKey, () => existsSync(manifest), async () => {
    await rm(paths.frames, { recursive: true, force: true });
    await vlmkit(
      "scan", "video", info.file, "--out", paths.frames,
      "--from", `${range.from}s`, "--to", `${range.to}s`,
    );
    log("frames", `${(await readdir(paths.frames)).length - 1} frames, ${range.from}-${range.to.toFixed(2)} s`);
  });

  await step("pose", digest([framesKey, options.crop, POSE_MODEL_SHA256]), () => existsSync(paths.pose), async () => {
    const frames = thinFrames((await readJson<{ frames: VideoFrame[] }>(manifest)).frames);
    log("pose", `reading ${frames.length} frames`);
    await writeJson(paths.pose, await detectPoses(options, paths, frames));
  });
  const detections = await readJson<FrameDetection[]>(paths.pose);
  const found = detections.filter(({ world }) => world);
  if (found.length < detections.length * 0.7) {
    throw new Error(`a person was found in ${found.length} of ${detections.length} frames; choose another range or --crop`);
  }

  const { frames, longestGap } = resample(detections, { fps: FPS, speed: options.speed });
  if (longestGap > 0.3) log("pose", `the person is lost for ${longestGap.toFixed(1)} s; the motion is guessed there`);
  for (const [limb, share] of Object.entries(hiddenLimbs(frames))) {
    if (share > 0.5) log("pose", `the ${limb} is hidden in ${Math.round(share * 100)}% of the range; it may be wrong`);
  }
  const heading = mainHeading(frames);
  if (["walk", "run"].includes(options.as) && Math.abs(Math.cos(heading)) > 0.9) {
    log("pose", "the person walks along the camera's view, which makes steps too short; a view from the side works better");
  }
  const upright = faceFront(correctLean(frames), heading);
  let motion = solveMotion(upright, joints, { air: options.as === "jump" ? airHeights(frames) : null });
  let used = { start: 0, end: frames.length - 1 };
  if (options.loop) {
    const loop = findLoop(upright, FPS, { max: MOTIONS[options.as].longest });
    if (!loop) {
      throw new Error("no part of the range repeats; show at least one and a half cycles, or pass --no-loop");
    }
    used = loop;
    motion = closeLoop(motion, loop);
  }
  const seconds = (used.end - used.start) / FPS;
  const sourceMs = (time: number) => found[0].atMs + (used.start / FPS + time) * 1000 * options.speed;
  log(
    "motion",
    `${seconds.toFixed(2)} s${options.loop ? " cycle" : ""} from ${(sourceMs(0) / 1000).toFixed(2)}-${(sourceMs(seconds) / 1000).toFixed(2)} s of the video`,
  );
  // The clip is scaled to the legs of the rig, so its pace is that of the rig.
  const pace = ["walk", "run"].includes(options.as)
    ? Number((naturalPace(upright.slice(used.start, used.end + 1), FPS) * motion.scale
        / await modelHeight(await readFile(paths.model))).toFixed(2))
    : 0;
  if (pace) log("motion", `made at ${pace} body heights per second`);

  // Each use has its own clip, so one name can serve as a walk and as a run.
  const clip = `${options.name}-${options.as}`;
  await withLock(paths.index, async () => {
    const index = await readJson<CharacterIndex<MovingCharacter>>(paths.index);
    const before = await readFile(paths.model);
    await replaceFile(paths.model, await addMotion(before, clip, { fps: FPS, ...motion }));
    try {
      await writeJson(paths.index, useMotion(index, {
        character: options.character,
        as: options.as,
        clip,
        pace,
        source: sourceRecord(info, options, range),
      }));
    } catch (error) {
      // An old pace must not stay next to a new clip.
      await replaceFile(paths.model, before);
      throw error;
    }
  });
  log("register", `${options.character} now uses ${clip} to ${options.as}`);
  await drawCheck(paths, detections, {
    model: paths.model, clip, seconds, heading, sourceMs, crop: options.crop,
  });
  log("check", `compare the video and the character in ${here(paths.check)}`);
  log("play", `just dev ${basename(resolve(options.game))}, then open http://127.0.0.1:8080/?character=${options.character}`);
}

main().catch((error) => {
  console.error(error.message);
  if (process.argv.length <= 3) console.error(`\n${USAGE}`);
  process.exitCode = 1;
});
