// Options and records of the character pipeline. Network and mesh work live in
// character-pipeline.ts and character-mesh.ts.
import { resolve } from "node:path";

import {
  DEFAULT_MODEL,
  resolveImageTo3dModel,
} from "../examples/experimental/fal_trellis_demo/scripts/fal_image_to_3d_models.mjs";
import type { FinishedModel } from "./character-mesh.ts";

export const RIGGING_ENDPOINT = "hyper3d/rigging";
export const DEFAULT_GAME = "examples/games/arena3d";

/** Kinds that get bones. */
export type RiggedKind = "human" | "dragon";
/** A prop is used as it is: no bones, and only the clips it came with. */
export type CharacterKind = RiggedKind | "prop";

export interface RiggedKindSpec {
  template: string;
  height: number;
  motions: Record<string, string>;
  requiredJoints: string[];
}

export interface CharacterOptions {
  name: string;
  image: string;
  glb: string;
  kind: CharacterKind;
  model: string;
  faces: number;
  textureSize: number;
  height: number;
  yaw: number | null;
  /** Part of the game's `cast` that the character takes over, or "". */
  role: string;
  game: string;
  fresh: boolean;
}

/** A character in the game's `assets/characters/index.json`. */
export interface CharacterEntry {
  id: string;
  model: string;
  height: number;
  /** What the game asks for -> the name of a clip in the model. */
  motions: Record<string, string>;
}

export interface CharacterIndex<Entry = CharacterEntry> {
  version: number;
  characters: Entry[];
  /** Who plays each part. Without a `character` a block stands there. */
  cast?: Record<string, {character?: string; [field: string]: unknown}>;
}

/**
 * `motions` maps what the game asks for to a preset of the rigging service.
 * It has no preset for dragons, so `game/avatar3d` moves their bones itself.
 */
export const CHARACTER_KINDS: Record<RiggedKind, RiggedKindSpec> = {
  human: {
    template: "human",
    height: 1.7,
    motions: {
      idle: "human_000090",
      walk: "human_000089",
      run: "human_000118",
      jump: "human_000171",
      action: "human_000108",
    },
    requiredJoints: ["Hips", "Spine", "Head", "LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"],
  },
  dragon: {
    template: "dragon",
    height: 1.8,
    motions: {},
    requiredJoints: ["Hips", "Head", "LeftWing", "RightWing", "LeftUpLeg", "RightUpLeg", "Tail1"],
  },
};

export const isRigged = (kind: CharacterKind): kind is RiggedKind => Object.hasOwn(CHARACTER_KINDS, kind);

/** What the list says about a new model, unless `--height` does. */
export const kindDefaults = (kind: CharacterKind): { height: number; motions: Record<string, string> } =>
  isRigged(kind) ? CHARACTER_KINDS[kind] : { height: 1, motions: {} };

const KINDS = [...Object.keys(CHARACTER_KINDS), "prop"];

export const USAGE = `usage: just character <name> "<options>"

  --image <path>       picture to turn into a character
  --glb <path>         start from an existing model instead of generating one
  --kind <kind>        ${KINDS.join(" | ")} (default: human; use it for robots too).
                       A prop, such as a chest or a gate, gets no bones
  --model <model>      image-to-3D service (default: ${DEFAULT_MODEL})
  --faces <count>      triangle limit (default: 12000)
  --texture-size <px>  texture limit (default: 1024)
  --height <units>     height in the game (default: by kind)
  --yaw <degrees>      turn to the front by hand when the detected one is wrong
  --role <name>        part of the game's cast that this character takes over
  --game <dir>         game to register the character in (default: ${DEFAULT_GAME})
  --fresh              ignore finished steps and pay for new jobs`;

const number = (flag: string, value: string, accepts = (parsed: number) => parsed > 0) => {
  const parsed = Number(value);
  if (value === "" || !Number.isFinite(parsed) || !accepts(parsed)) {
    throw new Error(`${flag} has an invalid value: ${value}`);
  }
  return parsed;
};

const count = (parsed: number) => Number.isInteger(parsed) && parsed > 0;

export function parseCharacterArgs(argv: string[]) {
  const options: Omit<CharacterOptions, "height"> & { height: number | null } = {
    name: "",
    image: "",
    glb: "",
    kind: "human",
    model: DEFAULT_MODEL,
    faces: 12_000,
    textureSize: 1024,
    height: null,
    yaw: null,
    role: "",
    game: DEFAULT_GAME,
    fresh: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const flag = argv[i];
    if (!flag.startsWith("--")) {
      if (options.name) throw new Error(`unexpected argument: ${flag}`);
      options.name = flag;
      continue;
    }
    if (flag === "--fresh") {
      options.fresh = true;
      continue;
    }
    const value = argv[(i += 1)];
    if (!value || value.startsWith("--")) throw new Error(`${flag} needs a value`);
    switch (flag) {
      case "--image": options.image = value; break;
      case "--glb": options.glb = value; break;
      case "--kind": options.kind = value as CharacterKind; break;
      case "--model": options.model = value; break;
      case "--game": options.game = value; break;
      case "--role": options.role = value; break;
      case "--faces": options.faces = number(flag, value, count); break;
      case "--texture-size": options.textureSize = number(flag, value, count); break;
      case "--height": options.height = number(flag, value); break;
      case "--yaw": options.yaw = number(flag, value, () => true); break;
      default: throw new Error(`unknown option: ${flag}`);
    }
  }
  // The name becomes a file name and an id in the game.
  if (!/^[a-z0-9][a-z0-9-]*$/.test(options.name)) {
    throw new Error("the character needs a name made of a-z, 0-9 and -");
  }
  if (!KINDS.includes(options.kind)) {
    throw new Error(`unknown kind: ${options.kind} (expected ${KINDS.join(", ")})`);
  }
  if (Boolean(options.image) === Boolean(options.glb)) {
    throw new Error("pass either --image or --glb");
  }
  resolveImageTo3dModel(options.model);
  options.height ??= kindDefaults(options.kind).height;
  return options as CharacterOptions;
}

export function characterPaths(options: Pick<CharacterOptions, "name" | "game">, root = process.cwd()) {
  const work = resolve(root, "output/characters", options.name);
  const target = resolve(root, options.game, "assets/characters");
  return {
    work,
    generated: resolve(work, "1-generated.glb"),
    prepared: resolve(work, "2-prepared.glb"),
    rigged: resolve(work, "3-rigged.glb"),
    model: resolve(target, `${options.name}.glb`),
    index: resolve(target, "index.json"),
  };
}

/** `skinning_method` is set because the default stretches hands to the hips. */
export function riggingInput(kind: RiggedKind, modelUrl: string) {
  const { template, motions } = CHARACTER_KINDS[kind];
  const presets = [...new Set(Object.values(motions))];
  return {
    model_url: modelUrl,
    bone_template: template,
    skinning_method: "core",
    geometry_file_format: "glb",
    ...(presets.length > 0 ? { animation_presets: presets, in_place: true } : {}),
  };
}

/** Problems that would leave the model unusable in the game. */
export function modelProblems(
  kind: CharacterKind,
  { joints, clips, extent }: Pick<FinishedModel, "joints" | "clips" | "extent">,
) {
  const { motions, requiredJoints } = isRigged(kind) ? CHARACTER_KINDS[kind] : { motions: {}, requiredJoints: [] };
  const problems = [];
  const missingJoints = requiredJoints.filter((joint) => !joints.includes(joint));
  if (missingJoints.length > 0) problems.push(`missing bones: ${missingJoints.join(", ")}`);
  const missingClips = [...new Set(Object.values(motions))].filter((clip) => !clips.includes(clip));
  if (missingClips.length > 0) problems.push(`missing motions: ${missingClips.join(", ")}`);
  if (!(extent[1] > 0)) problems.push("the model has no height");
  return problems;
}

/** Add or replace one character, keeping the order of the others. */
export function upsertCharacter<Entry extends { id: string }>(
  index: CharacterIndex<Entry> | null,
  entry: Entry,
): CharacterIndex<Entry> {
  const characters = [...(index?.characters ?? [])];
  const at = characters.findIndex(({ id }) => id === entry.id);
  if (at < 0) characters.push(entry);
  else characters[at] = entry;
  return { ...index, version: 1, characters };
}

/** Let a character play a part. The part keeps the size the scenes were made for. */
export function castCharacter<Entry extends { id: string }>(
  index: CharacterIndex<Entry> | null,
  role: string,
  id: string,
): CharacterIndex<Entry> {
  const cast = index?.cast ?? {};
  if (!index || !Object.hasOwn(cast, role)) {
    throw new Error(`the game's cast has no part ${role} (there is: ${Object.keys(cast).join(", ") || "none"})`);
  }
  return { ...index, cast: { ...cast, [role]: { ...cast[role], character: id } } };
}

/**
 * How a prop fills the place of its block. Only the height is taken from the
 * part, or from the character when the part has none; a gate that is narrower
 * than the block leaves a gap.
 */
export function describeFit(part: Record<string, unknown>, characterHeight: number, extent: number[]) {
  const size = (field: string, otherwise: number) => (typeof part[field] === "number" ? part[field] : otherwise);
  const height = size("height", characterHeight);
  const width = size("width", height * 0.35);
  const depth = size("depth", width);
  const [w, h, d] = extent.map((value) => (value * height) / extent[1]);
  const text = (values: number[]) => values.map((value) => value.toFixed(2)).join(" x ");
  return `${text([w, h, d])} wide, high and deep; the block is ${text([width, height, depth])}`;
}
