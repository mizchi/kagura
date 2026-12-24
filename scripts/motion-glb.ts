// Reads a character's skeleton and writes a solved motion into its GLB.
import { Logger, NodeIO } from "@gltf-transform/core";
import type { Accessor, Document, GLTF, Node } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";

import type { Motion, Skeleton } from "./motion-solve.ts";

/** What an animation in the GLB is made of. */
export interface SampledMotion extends Pick<Motion, "tracks" | "hipsHeight"> {
  fps: number;
}

const createIo = () => new NodeIO().setLogger(new Logger(Logger.Verbosity.WARN)).registerExtensions(ALL_EXTENSIONS);

const skinJoints = (document: Document) => document.getRoot().listSkins()[0]?.listJoints() ?? [];

function readJoints(document: Document): Skeleton {
  const list = skinJoints(document);
  return Object.fromEntries(
    list.map((node) => {
      const parent = node.getParentNode();
      return [
        node.getName(),
        {
          position: node.getWorldTranslation(),
          rotation: node.getWorldRotation(),
          parent: parent && list.includes(parent) ? parent.getName() : null,
          // Where the first bone hangs when its parent is not a bone.
          base: parent?.getWorldRotation() ?? [0, 0, 0, 1],
        },
      ];
    }),
  );
}

/** Joints of the first skin in their rest pose, in world space. */
export async function readSkeleton(bytes: Uint8Array) {
  return readJoints(await createIo().readBinary(new Uint8Array(bytes)));
}

/** Height of the model, which the game scales to the character's height. */
export async function modelHeight(bytes: Uint8Array) {
  const document = await createIo().readBinary(new Uint8Array(bytes));
  const positions = document.getRoot().listMeshes()
    .flatMap((mesh) => mesh.listPrimitives())
    .map((primitive) => primitive.getAttribute("POSITION")!);
  const low = Math.min(...positions.map((position) => position.getMin([])[1]));
  return Math.max(...positions.map((position) => position.getMax([])[1])) - low;
}

/** Add the motion as animation `name`, replacing one of the same name. */
export async function addMotion(bytes: Uint8Array, name: string, { fps, tracks, hipsHeight }: SampledMotion) {
  const io = createIo();
  const document = await io.readBinary(new Uint8Array(bytes));
  const root = document.getRoot();
  const buffer = root.listBuffers()[0];
  for (const old of root.listAnimations().filter((animation) => animation.getName() === name)) {
    const samplers = old.listSamplers();
    const accessors = new Set(samplers.flatMap((sampler) => [sampler.getInput()!, sampler.getOutput()!]));
    for (const property of [...old.listChannels(), ...samplers, old]) property.dispose();
    // Accessors may be shared with other motions; those stay.
    for (const accessor of accessors) {
      if (accessor.listParents().every((parent) => parent === root)) accessor.dispose();
    }
  }
  const joints = Object.fromEntries(skinJoints(document).map((node) => [node.getName(), node]));
  const accessor = (type: GLTF.AccessorType, values: number[]) =>
    document.createAccessor().setType(type).setArray(new Float32Array(values)).setBuffer(buffer);
  const input = accessor("SCALAR", hipsHeight.map((_, i) => i / fps));
  const animation = document.createAnimation(name);
  const add = (node: Node, path: GLTF.AnimationChannelTargetPath, output: Accessor) => {
    const sampler = document.createAnimationSampler().setInput(input).setOutput(output).setInterpolation("LINEAR");
    animation
      .addSampler(sampler)
      .addChannel(document.createAnimationChannel().setTargetNode(node).setTargetPath(path).setSampler(sampler));
  };
  for (const [joint, track] of Object.entries(tracks)) {
    add(joints[joint], "rotation", accessor("VEC4", track.flatMap((q) => q.toArray())));
  }
  const hips = joints.Hips;
  const parent = hips.getParentNode();
  const [x, , z] = hips.getWorldTranslation();
  const local = (y: number) => {
    if (!parent) return [x, y, z];
    const m = parent.getWorldMatrix();
    const offset = [x - m[12], y - m[13], z - m[14]];
    // The parent has no shear: project on its axes.
    return [0, 4, 8].map((axis) => {
      const length = m[axis] ** 2 + m[axis + 1] ** 2 + m[axis + 2] ** 2;
      return (offset[0] * m[axis] + offset[1] * m[axis + 1] + offset[2] * m[axis + 2]) / length;
    });
  };
  add(hips, "translation", accessor("VEC3", hipsHeight.flatMap(local)));
  return io.writeBinary(document);
}
