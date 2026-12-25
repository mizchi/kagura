// Options and records of the motion pipeline. Pure; the work is in
// motion-pipeline.ts.
import { resolve } from "node:path";

import { DEFAULT_GAME } from "./character-pipeline-utils.ts";
import type { CharacterEntry, CharacterIndex } from "./character-pipeline-utils.ts";

export type MotionName = "idle" | "walk" | "run" | "jump" | "action";

export interface MotionKind {
  loop: boolean;
  /** Seconds the longest cycle takes. */
  longest?: number;
}

/** Left, top, width and height in pixels. */
export type Crop = [number, number, number, number];

export interface MotionOptions {
  name: string;
  url: string;
  video: string;
  character: string;
  as: MotionName;
  /** Seconds in the video. */
  from: number;
  /** Seconds in the video, or null for its end. */
  to: number | null;
  /** Whether --from or --to was given. */
  ranged: boolean;
  crop: Crop | null;
  speed: number;
  loop: boolean;
  game: string;
  fresh: boolean;
}

/** Seconds in the video. */
export interface TimeRange {
  from: number;
  to: number;
}

/** The video as `just motion` keeps it in `source.json`. */
export interface VideoInfo {
  file: string;
  title: string;
  author?: string;
  url?: string;
  license?: string | null;
}

export interface MotionSource extends TimeRange {
  title: string;
  author?: string;
  url?: string;
  license?: string;
}

/** What this pipeline reads and changes of a character. */
export interface MovingCharacter extends Pick<CharacterEntry, "id" | "motions"> {
  /** Body heights per second at which the walk or the run was made. */
  paces?: Record<string, number>;
  sources?: Record<string, MotionSource>;
}

export interface MotionUse {
  character: string;
  as: MotionName;
  clip: string;
  /** 0 for motions that stay in place. */
  pace: number;
  source: MotionSource;
}

export type MotionPaths = ReturnType<typeof motionPaths>;

export const FPS = 30;
/** Longer sources need a range: reading a pose takes about 0.2 seconds per frame. */
export const WHOLE_VIDEO_SECONDS = 15;
export const MAX_SECONDS = 30;

/** What the game can play, and whether the motion repeats. */
export const MOTIONS: Record<MotionName, MotionKind> = {
  idle: { loop: true, longest: 10 },
  walk: { loop: true, longest: 3 },
  run: { loop: true, longest: 2 },
  jump: { loop: false },
  action: { loop: false },
};

export const USAGE = `usage: just motion <name> "<options>"
       just motion <name> --video "a path with spaces.mp4" <options>

  --url <url>          video to download with yt-dlp
  --video <path>       local video instead of --url
  --character <id>     character to add the motion to (made by "just character")
  --as <motion>        ${Object.keys(MOTIONS).join(" | ")}
  --from <time>        start in the video, such as 12.5 or 1:02 (default: the beginning)
  --to <time>          end in the video (default: the end)
  --crop <x,y,w,h>     part of the picture that shows one person, in pixels
  --speed <factor>     play this many times faster; for slow-motion videos (default: 1)
  --no-loop            keep the whole range instead of looking for one cycle
  --game <dir>         game that has the character (default: ${DEFAULT_GAME})
  --fresh              ignore finished steps`;

/** Seconds from `12.5`, `1:02` or `1:02:03.5`. */
export function parseTime(flag: string, text: string) {
  if (!/^(\d+:){0,2}\d+(\.\d+)?$/.test(text)) throw new Error(`${flag} is not a time: ${text}`);
  return text.split(":").reduce((sum, part) => sum * 60 + Number(part), 0);
}

function parseCrop(text: string): Crop {
  const parts = text.split(",").map(Number);
  const [x, y, width, height] = parts;
  if (parts.length !== 4 || !parts.every(Number.isInteger) || x < 0 || y < 0 || width < 1 || height < 1) {
    throw new Error(`--crop needs x,y,width,height in pixels: ${text}`);
  }
  return parts as Crop;
}

/** `just motion name "--a b --c d"` passes all options as one argument. */
const splitOptions = (argv: string[]) =>
  argv.flatMap((part) => (/^--\S+\s/.test(part) ? part.trim().split(/\s+/) : [part]));

export function parseMotionArgs(input: string[]) {
  const argv = splitOptions(input);
  const options: MotionOptions = {
    name: "", url: "", video: "", character: "", as: "" as MotionName,
    from: 0, to: null, ranged: false, crop: null, speed: 1, loop: true, game: DEFAULT_GAME, fresh: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const flag = argv[i];
    if (!flag.startsWith("--")) {
      if (options.name) throw new Error(`unexpected argument: ${flag}`);
      options.name = flag;
      continue;
    }
    if (flag === "--fresh") { options.fresh = true; continue; }
    if (flag === "--no-loop") { options.loop = false; continue; }
    const value = argv[(i += 1)];
    if (value == null || value.startsWith("--")) throw new Error(`${flag} needs a value`);
    switch (flag) {
      case "--url": options.url = value; break;
      case "--video": options.video = value; break;
      case "--character": options.character = value; break;
      case "--as": options.as = value as MotionName; break;
      case "--game": options.game = value; break;
      case "--from": options.from = parseTime(flag, value); options.ranged = true; break;
      case "--to": options.to = parseTime(flag, value); options.ranged = true; break;
      case "--crop": options.crop = parseCrop(value); break;
      case "--speed":
        options.speed = Number(value);
        if (!(options.speed > 0 && options.speed <= 100)) throw new Error(`--speed has an invalid value: ${value}`);
        break;
      default: throw new Error(`unknown option: ${flag}`);
    }
  }
  const id = /^[a-z0-9][a-z0-9-]*$/;
  if (!id.test(options.name)) throw new Error("the motion needs a name made of a-z, 0-9 and -");
  if (Boolean(options.url) === Boolean(options.video)) throw new Error("pass either --url or --video");
  if (options.url && !/^https?:\/\//.test(options.url)) throw new Error(`--url is not a web address: ${options.url}`);
  if (!id.test(options.character)) throw new Error("--character needs the id of a character");
  if (!Object.hasOwn(MOTIONS, options.as)) throw new Error(`--as needs one of ${Object.keys(MOTIONS).join(", ")}`);
  if (options.to != null && options.to <= options.from) throw new Error("--to must be later than --from");
  options.loop &&= MOTIONS[options.as].loop;
  return options;
}

/** The part of the video to read, or `null` when the user has to choose one. */
export function chooseRange(
  { from, to, ranged }: Pick<MotionOptions, "from" | "to" | "ranged">,
  duration: number,
): TimeRange | null {
  if (from >= duration) throw new Error(`--from is after the end of the video (${duration.toFixed(1)} s)`);
  if (!ranged && duration > WHOLE_VIDEO_SECONDS) return null;
  const end = Math.min(to ?? duration, duration);
  if (end - from > MAX_SECONDS) throw new Error(`the range is ${(end - from).toFixed(1)} s; keep it within ${MAX_SECONDS} s`);
  return { from, to: end };
}

/** Frames about 1/30 s apart; a 60 fps source has twice as many as needed. */
export function thinFrames<Frame extends { atMs: number }>(frames: Frame[], fps = FPS) {
  const kept: Frame[] = [];
  for (const frame of frames) {
    if (kept.length === 0 || frame.atMs - kept.at(-1)!.atMs >= 1000 / fps - 2) kept.push(frame);
  }
  return kept;
}

/** Where the motion came from; Creative Commons asks for title, author and link. */
export function sourceRecord(
  info: Omit<VideoInfo, "file">,
  options: Pick<MotionOptions, "url">,
  range: TimeRange,
): MotionSource {
  return {
    title: info.title,
    ...(info.author ? { author: info.author } : {}),
    ...(info.url ? { url: info.url } : {}),
    ...(options.url ? { license: info.license ?? "not stated" } : {}),
    from: range.from,
    to: range.to,
  };
}

/** Point one motion of a character at a new clip. */
export function useMotion(
  index: CharacterIndex<MovingCharacter>,
  { character, as, clip, pace, source }: MotionUse,
): CharacterIndex<MovingCharacter> {
  const characters = index.characters.map((entry) => {
    if (entry.id !== character) return entry;
    const paces = { ...entry.paces };
    delete paces[as];
    if (pace) paces[as] = pace;
    const { paces: _, ...rest } = entry;
    return {
      ...rest,
      motions: { ...entry.motions, [as]: clip },
      ...(Object.keys(paces).length > 0 ? { paces } : {}),
      sources: { ...entry.sources, [as]: source },
    };
  });
  return { ...index, characters };
}

export function motionPaths(options: Pick<MotionOptions, "name" | "game" | "character">, root = process.cwd()) {
  const work = resolve(root, "output/motions", options.name);
  const characters = resolve(root, options.game, "assets/characters");
  return {
    work,
    state: resolve(work, "state.json"),
    info: resolve(work, "source.json"),
    overview: resolve(work, "overview.png"),
    frames: resolve(work, "frames"),
    pose: resolve(work, "pose.json"),
    check: resolve(work, "check.png"),
    model: resolve(characters, `${options.character}.glb`),
    index: resolve(characters, "index.json"),
  };
}
