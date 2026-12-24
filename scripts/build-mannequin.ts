// Makes the shared mannequin and motions of the 3D starter from the Universal
// Animation Library by Quaternius (CC0), "Standard" pack, Godot GLB:
//   node scripts/build-mannequin.ts AnimationLibrary_Godot_Standard.glb
// https://quaternius.com/packs/universalanimationlibrary.html
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { resolve } from "node:path";

import { type Accessor, Document, type GLTF, type Node, NodeIO, type TypedArray } from "@gltf-transform/core";
import { ALL_EXTENSIONS, EXTMeshoptCompression } from "@gltf-transform/extensions";
import { dedup, joinPrimitives, prune, quantize, simplifyPrimitive, unpartition, weldPrimitive } from "@gltf-transform/functions";
import { MeshoptDecoder, MeshoptEncoder, MeshoptSimplifier } from "meshoptimizer";
import { PNG } from "pngjs";

const FPS = 30;
const TRIANGLES = 5000;
const OUT = resolve(import.meta.dirname, "../examples/demos-3d/character_starter/assets/characters");

/** Clip names of the library, by the name games use. */
export const CLIPS = {
  idle: "Idle_Loop",
  walk: "Walk_Loop",
  run: "Jog_Fwd_Loop",
  jump: "Jump_Loop",
  action: "Punch_Cross",
  sprint: "Sprint_Loop",
  crouch: "Crouch_Idle_Loop",
  crouch_walk: "Crouch_Fwd_Loop",
  roll: "Roll",
  hit: "Hit_Chest",
  death: "Death01",
  sword: "Sword_Attack",
  cast: "Spell_Simple_Shoot",
  interact: "Interact",
  pick_up: "PickUp_Table",
  push: "Push_Loop",
  sit: "Sitting_Idle_Loop",
  talk: "Idle_Talking_Loop",
  dance: "Dance_Loop",
};

/** The bone names `just character` models use. */
export function boneName(name: string): string {
  const [base, side] = name.replace(/^DEF-/, "").split(/\.(?=[LR]$)/);
  const sides: Record<string, string> = { L: "Left", R: "Right" };
  const prefix = sides[side] ?? "";
  const bones: Record<string, string> = {
    hips: "Hips", "spine.001": "Spine", "spine.002": "Spine1", "spine.003": "Spine2", neck: "Neck", head: "Head",
    shoulder: "Shoulder", upper_arm: "Arm", forearm: "ForeArm", hand: "Hand",
    thigh: "UpLeg", shin: "Leg", foot: "Foot", toe: "ToeBase",
  };
  const plain = bones[base];
  if (plain) return prefix + plain;
  const finger = /^(?:f_)?(thumb|index|middle|ring|pinky)\.0([123])$/.exec(base);
  return finger ? `${prefix}Hand${finger[1][0].toUpperCase()}${finger[1].slice(1)}${finger[2]}` : name;
}

const normalize = (v: number[]) => {
  const length = Math.hypot(...v);
  return v.map((x) => x / length);
};

/** Value of a linear sampler, as the engine reads it. */
function sampleAt(times: number[], values: ArrayLike<number> & { slice(from: number, to: number): Iterable<number> }, size: number, time: number): number[] {
  let i = times.findIndex((t) => t > time);
  if (i < 0) i = times.length;
  const from = Math.max(i - 1, 0);
  const to = Math.min(i, times.length - 1);
  const t = to > from ? Math.max(0, (time - times[from]) / (times[to] - times[from])) : 0;
  const a = [...values.slice(from * size, from * size + size)];
  const b = [...values.slice(to * size, to * size + size)];
  const sign = size === 4 && a.reduce((sum, x, k) => sum + x * b[k], 0) < 0 ? -1 : 1;
  const mixed = a.map((x, k) => x + (sign * b[k] - x) * t);
  return size === 4 ? normalize(mixed) : mixed;
}

/** Drop the frames that the line between their neighbours already gives. */
function thin(times: number[], frames: number[][], tolerance: number): number[] {
  const size = frames[0].length;
  const kept = [0];
  const fits = (from: number, to: number) => {
    for (let i = from + 1; i < to; i += 1) {
      const line = sampleAt([times[from], times[to]], [...frames[from], ...frames[to]], size, times[i]);
      const sign = size === 4 && line.reduce((sum, x, k) => sum + x * frames[i][k], 0) < 0 ? -1 : 1;
      if (Math.max(...line.map((x, k) => Math.abs(sign * x - frames[i][k]))) > tolerance) return false;
    }
    return true;
  };
  for (let i = 2; i < frames.length; i += 1) if (!fits(kept.at(-1)!, i)) kept.push(i - 1);
  const last = frames.length - 1;
  if (last > 0 && !(kept.length === 1 && frames.every((f) => f.every((x, k) => Math.abs(x - frames[0][k]) <= tolerance)))) kept.push(last);
  return kept;
}

/** Nodes of the skeleton with their rest pose, in a new document. */
function copyNodes(target: Document, source: Node): Node {
  const copy = target.createNode(boneName(source.getName()))
    .setTranslation(source.getTranslation()).setRotation(source.getRotation()).setScale(source.getScale());
  for (const child of source.listChildren()) if (!child.getMesh()) copy.addChild(copyNodes(target, child));
  return copy;
}

function motionLibrary(source: Document): Document {
  const root = source.getRoot();
  const target = new Document();
  const buffer = target.createBuffer();
  const skin = root.listSkins()[0];
  const top = skin.listJoints()[0];
  const nodes: Record<string, Node> = {};
  const scene = target.createScene().addChild(copyNodes(target, top.getParentNode() ?? top));
  scene.traverse((node) => { nodes[node.getName()] = node; });
  const joints = target.createSkin("motions");
  for (const joint of skin.listJoints()) joints.addJoint(nodes[boneName(joint.getName())]);
  const accessor = (type: GLTF.AccessorType, array: TypedArray, normalized = false) =>
    target.createAccessor().setType(type).setArray(array).setNormalized(normalized).setBuffer(buffer);
  const inputs = new Map<string, Accessor>();
  for (const [name, original] of Object.entries(CLIPS)) {
    const clip = root.listAnimations().find((animation) => animation.getName() === original);
    if (!clip) throw new Error(`the library has no clip ${original}`);
    const duration = Math.max(...clip.listSamplers().map((sampler) => sampler.getInput()!.getMax([])[0]));
    const count = Math.max(1, Math.round(duration * FPS));
    const times = Array.from({ length: count + 1 }, (_, i) => (i * duration) / count);
    const animation = target.createAnimation(name);
    for (const channel of clip.listChannels()) {
      const bone = boneName(channel.getTargetNode()!.getName());
      const path = channel.getTargetPath()!;
      if (bone === "root" || path === "scale" || (path === "translation" && bone !== "Hips")) continue;
      const size = path === "rotation" ? 4 : 3;
      const input = [...channel.getSampler()!.getInput()!.getArray()!];
      const values = channel.getSampler()!.getOutput()!.getArray()!;
      const frames = times.map((time) => sampleAt(input, values, size, time));
      const keys = thin(times, frames, size === 4 ? 0.004 : 0.002);
      const at = keys.map((i) => times[i]);
      // The clip ends with its last key, so one track always reaches the end.
      if (path === "translation" && at.length === 1) { keys.push(count); at.push(duration); }
      const id = at.join();
      if (!inputs.has(id)) inputs.set(id, accessor("SCALAR", new Float32Array(at)));
      const flat = keys.flatMap((i) => frames[i]);
      const output = size === 4
        ? accessor("VEC4", Int16Array.from(flat, (x) => Math.round(x * 32767)), true)
        : accessor("VEC3", new Float32Array(flat));
      const sampler = target.createAnimationSampler().setInput(inputs.get(id)!).setOutput(output).setInterpolation("LINEAR");
      animation.addSampler(sampler).addChannel(
        target.createAnimationChannel().setTargetNode(nodes[bone]).setTargetPath(path).setSampler(sampler),
      );
    }
  }
  // The engine reads the skeleton from a skin, which needs a node to belong to.
  scene.addChild(target.createNode("motions").setSkin(joints));
  return target;
}

/** Light body and dark joints in one texture, so that a game can tint both. */
function twoTones() {
  const image = new PNG({ width: 2, height: 1 });
  image.data.set([255, 255, 255, 255, 88, 92, 104, 255]);
  return PNG.sync.write(image);
}

async function mannequin(document: Document): Promise<Document> {
  const root = document.getRoot();
  for (const animation of root.listAnimations()) {
    for (const property of [...animation.listChannels(), ...animation.listSamplers(), animation]) property.dispose();
  }
  for (const joint of root.listSkins()[0].listJoints()) joint.setName(boneName(joint.getName()));
  const [mesh] = root.listMeshes();
  mesh.setName("mannequin");
  const before = mesh.listPrimitives().reduce((sum, primitive) => sum + primitive.getIndices()!.getCount() / 3, 0);
  const texture = document.createTexture("tones").setMimeType("image/png").setImage(twoTones());
  const material = document.createMaterial("mannequin").setBaseColorTexture(texture).setMetallicFactor(0).setRoughnessFactor(0.8);
  material.getBaseColorTextureInfo()!.setMagFilter(9728).setMinFilter(9728);
  const parts = mesh.listPrimitives().map((primitive, tone) => {
    for (const semantic of primitive.listSemantics().filter((name) => name.startsWith("TEXCOORD"))) primitive.setAttribute(semantic, null);
    weldPrimitive(primitive);
    simplifyPrimitive(primitive, { simplifier: MeshoptSimplifier, ratio: TRIANGLES / before, error: 0.02 });
    const uv = new Float32Array(primitive.getAttribute("POSITION")!.getCount() * 2).map((_, i) => (i % 2 ? 0.5 : 0.25 + 0.5 * tone));
    primitive.setAttribute("TEXCOORD_0", document.createAccessor().setType("VEC2").setArray(uv).setBuffer(root.listBuffers()[0]));
    return primitive.setMaterial(material);
  });
  const whole = joinPrimitives(parts);
  for (const part of parts) { mesh.removePrimitive(part); part.dispose(); }
  mesh.addPrimitive(whole);
  await document.transform(dedup(), prune({ keepAttributes: true }), quantize());
  return document;
}

async function main() {
  const [file] = process.argv.slice(2);
  if (!file) throw new Error("usage: node scripts/build-mannequin.ts <AnimationLibrary_Godot_Standard.glb>");
  await Promise.all([MeshoptDecoder.ready, MeshoptEncoder.ready, MeshoptSimplifier.ready]);
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS)
    .registerDependencies({ "meshopt.decoder": MeshoptDecoder, "meshopt.encoder": MeshoptEncoder });
  const source = await io.readBinary(new Uint8Array(await readFile(file)));
  await mkdir(OUT, { recursive: true });
  for (const [name, document] of [["motions", motionLibrary(source)], ["mannequin", await mannequin(source)]] as const) {
    document.getRoot().getAsset().copyright = "CC0 1.0, Quaternius, Universal Animation Library";
    await document.transform(unpartition());
    document.createExtension(EXTMeshoptCompression).setRequired(true)
      .setEncoderOptions({ method: EXTMeshoptCompression.EncoderMethod.QUANTIZE });
    const bytes = await io.writeBinary(document);
    await writeFile(resolve(OUT, `${name}.glb`), bytes);
    console.log(`${name}.glb ${(bytes.length / 1024).toFixed(0)} KB`);
  }
}

if (import.meta.main) await main();
