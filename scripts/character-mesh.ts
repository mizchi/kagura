// Prepare a generated mesh for auto-rigging, and shrink the rigged result.
import { Logger, NodeIO } from "@gltf-transform/core";
import type { Document, Node, mat4 } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import {
  clearNodeTransform,
  dequantize,
  flatten,
  prune,
  simplify,
  transformMesh,
  weld,
} from "@gltf-transform/functions";
import { MeshoptSimplifier } from "meshoptimizer";
import sharp from "sharp";

import { turnToFront } from "./character-facing.ts";
import type { Triangle, Vec3 } from "./character-facing.ts";
import type { CharacterKind } from "./character-pipeline-utils.ts";

export interface PrepareOptions {
  kind: CharacterKind;
  maxFaces: number;
  textureSize: number;
  yaw: number | null;
}

/** The rigged model as the game gets it, and what its skin contains. */
export interface FinishedModel {
  bytes: Uint8Array;
  /** Bone names. */
  joints: string[];
  /** Animation names. */
  clips: string[];
  triangles: number;
  /** Size along x, y and z. */
  extent: number[];
}

const createIo = () => new NodeIO().setLogger(new Logger(Logger.Verbosity.WARN)).registerExtensions(ALL_EXTENSIONS);

const meshPrimitives = (document: Document) =>
  document.getRoot().listMeshes().flatMap((mesh) => mesh.listPrimitives());

export function triangleCount(document: Document) {
  return meshPrimitives(document).reduce(
    (sum, primitive) =>
      sum +
      (primitive.getIndices() ?? primitive.getAttribute("POSITION")!).getCount() / 3,
    0,
  );
}

/** `[a, b, c]` corner positions of every triangle. */
function triangles(document: Document) {
  const result: Triangle[] = [];
  for (const primitive of meshPrimitives(document)) {
    const position = primitive.getAttribute("POSITION")!;
    const indices = primitive.getIndices();
    const count = (indices ?? position).getCount();
    const corner = (i: number) => position.getElement<number[]>(indices ? indices.getScalar(i) : i, []) as Vec3;
    for (let i = 0; i + 2 < count; i += 3) result.push([corner(i), corner(i + 1), corner(i + 2)]);
  }
  return result;
}

/** Column-major rotation around +Y. */
function turnMatrix(degrees: number): mat4 {
  const angle = (degrees * Math.PI) / 180;
  const [c, s] = [Math.cos(angle), Math.sin(angle)];
  return [c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1];
}

async function shrinkTextures(document: Document, size: number) {
  for (const texture of document.getRoot().listTextures()) {
    const image = await sharp(Buffer.from(texture.getImage()!))
      .resize(size, size, { fit: "inside", withoutEnlargement: true })
      .jpeg({ quality: 90 })
      .toBuffer();
    texture.setImage(image).setMimeType("image/jpeg").setURI("");
  }
  // The files stay readable by the rigging service and by Kagura's loader.
  for (const extension of document.getRoot().listExtensionsUsed()) {
    if (/webp|draco|quantization|meshopt/i.test(extension.extensionName)) extension.dispose();
  }
}

/** Give the node its own copy of a mesh that other nodes use too. */
function ownMesh(node: Node) {
  const mesh = node.getMesh()!;
  if (mesh.listParents().filter((parent) => parent.propertyType === "Node").length < 2) return;
  const copy = mesh.clone();
  for (const primitive of mesh.listPrimitives()) {
    const own = primitive.clone();
    for (const semantic of own.listSemantics()) {
      own.setAttribute(semantic, own.getAttribute(semantic)!.clone());
    }
    copy.removePrimitive(primitive).addPrimitive(own);
  }
  node.setMesh(copy);
}

async function readFlat(io: NodeIO, bytes: Uint8Array) {
  const document = await io.readBinary(new Uint8Array(bytes));
  await document.transform(dequantize(), flatten());
  for (const node of document.getRoot().listNodes()) {
    if (!node.getMesh()) continue;
    ownMesh(node);
    clearNodeTransform(node);
  }
  return document;
}

/** `turnToFront` for a GLB. */
export async function detectTurn(bytes: Uint8Array, kind: CharacterKind) {
  return turnToFront(triangles(await readFlat(createIo(), bytes)), kind);
}

/**
 * Face +Z, stay within `maxFaces`, and use small JPEG textures. The rigging
 * service does not correct the direction, and Kagura skins on the CPU.
 * `yaw` in degrees overrides the detected turn.
 */
export async function prepareForRigging(bytes: Uint8Array, { kind, maxFaces, textureSize, yaw }: PrepareOptions) {
  const io = createIo();
  const document = await readFlat(io, bytes);
  const { turn, certain } =
    yaw == null ? turnToFront(triangles(document), kind) : { turn: yaw, certain: true };
  for (const mesh of document.getRoot().listMeshes()) transformMesh(mesh, turnMatrix(turn));
  const before = triangleCount(document);
  if (before > maxFaces) {
    await MeshoptSimplifier.ready;
    await document.transform(weld());
    // Allow more change only when the gentle pass stops early.
    for (const error of [0.02, 0.1]) {
      const ratio = maxFaces / triangleCount(document);
      if (ratio < 1) {
        await document.transform(simplify({ simplifier: MeshoptSimplifier, ratio, error }));
      }
    }
  }
  await shrinkTextures(document, textureSize);
  await document.transform(prune({ keepSolidTextures: true }));
  return {
    bytes: await io.writeBinary(document),
    turn,
    certain,
    before: Math.round(before),
    after: Math.round(triangleCount(document)),
  };
}

/** Drop the textures Kagura does not draw and report what the skin contains. */
export async function finishRigged(bytes: Uint8Array): Promise<FinishedModel> {
  const io = createIo();
  const document = await io.readBinary(new Uint8Array(bytes));
  const root = document.getRoot();
  for (const material of root.listMaterials()) {
    material
      .setNormalTexture(null)
      .setMetallicRoughnessTexture(null)
      .setOcclusionTexture(null)
      .setEmissiveTexture(null);
  }
  await document.transform(prune({ keepLeaves: true, keepAttributes: true, keepSolidTextures: true }));
  const points = triangles(document).flat();
  const extent = [0, 1, 2].map((axis) => {
    const values = points.map((point) => point[axis]);
    return values.reduce((a, b) => Math.max(a, b)) - values.reduce((a, b) => Math.min(a, b));
  });
  return {
    bytes: await io.writeBinary(document),
    joints: root.listSkins()[0]?.listJoints().map((joint) => joint.getName()) ?? [],
    clips: root.listAnimations().map((animation) => animation.getName()),
    triangles: Math.round(triangleCount(document)),
    extent,
  };
}
