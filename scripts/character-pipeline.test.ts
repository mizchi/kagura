import assert from "node:assert/strict";
import { mkdtemp, readFile, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { Document, NodeIO } from "@gltf-transform/core";
import sharp from "sharp";

import { turnToFront } from "./character-facing.ts";
import type { Triangle, Vec3 } from "./character-facing.ts";
import { replaceFile, submitOnce, withLock, writeJson } from "./character-files.ts";
import type { JobRecord, QueuedJob } from "./character-files.ts";
import { finishModel, prepareModel } from "./character-mesh.ts";
import {
  CHARACTER_KINDS,
  castCharacter,
  characterPaths,
  describeFit,
  parseCharacterArgs,
  modelProblems,
  riggingInput,
  upsertCharacter,
} from "./character-pipeline-utils.ts";
import type { CharacterIndex } from "./character-pipeline-utils.ts";

/** Triangles of an axis-aligned box from `lo` to `hi`. */
function box([x0, y0, z0]: Vec3, [x1, y1, z1]: Vec3): Triangle[] {
  const p: Vec3[] = [
    [x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
    [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1],
  ];
  const faces = [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]];
  return faces.flatMap(([a, b, c, d]) => [[p[a], p[b], p[c]], [p[a], p[c], p[d]]]);
}

function turned(triangles: Triangle[], degrees: number) {
  const angle = (degrees * Math.PI) / 180;
  const [c, s] = [Math.cos(angle), Math.sin(angle)];
  return triangles.map((t) => t.map(([x, y, z]) => [x * c + z * s, y, -x * s + z * c]) as Triangle);
}

// Both face +Z: toes in front of the legs, a raised head and a low tail.
const person = [
  ...box([-0.3, 0.9, -0.12], [0.3, 1.8, 0.12]),
  ...box([-0.28, 0, -0.08], [-0.08, 0.9, 0.08]),
  ...box([0.08, 0, -0.08], [0.28, 0.9, 0.08]),
  ...box([-0.28, 0, 0.08], [-0.08, 0.08, 0.26]),
  ...box([0.08, 0, 0.08], [0.28, 0.08, 0.26]),
];
const dragon = [
  ...box([-0.2, 0.5, -0.6], [0.2, 0.9, 0.6]),
  ...box([-0.1, 0.9, 0.5], [0.1, 1.5, 0.9]),
  ...box([-0.08, 0.3, -1.6], [0.08, 0.5, -0.6]),
  ...box([-1.6, 1, -0.2], [-0.2, 1.05, 0.3]),
  ...box([0.2, 1, -0.2], [1.6, 1.05, 0.3]),
];

const angleBetween = (a: number, b: number) => Math.abs(((a - b + 540) % 360) - 180);

test("a character is turned to +Z from any direction", () => {
  for (const [kind, model] of [["human", person], ["dragon", dragon]] as const) {
    for (const degrees of [0, 90, 180, -90, 25]) {
      const { turn, certain } = turnToFront(turned(model, degrees), kind);
      assert.ok(angleBetween(turn, -degrees) <= 4, `${kind} at ${degrees}: ${turn}`);
      assert.ok(certain);
    }
  }
});

test("a model with the same front and back is reported as uncertain", () => {
  assert.equal(turnToFront(box([-0.4, 0, -0.1], [0.4, 1.8, 0.1]), "human").certain, false);
});

async function glb(triangles: Triangle[]) {
  const document = new Document();
  const buffer = document.createBuffer();
  const position = document
    .createAccessor()
    .setType("VEC3")
    .setArray(new Float32Array(triangles.flat(2)))
    .setBuffer(buffer);
  const uv = document
    .createAccessor()
    .setType("VEC2")
    .setArray(new Float32Array((triangles.length * 3) * 2))
    .setBuffer(buffer);
  const png = await sharp({ create: { width: 64, height: 64, channels: 3, background: "red" } })
    .png()
    .toBuffer();
  const texture = (name: string) => document.createTexture(name).setImage(png).setMimeType("image/png");
  const material = document
    .createMaterial()
    .setBaseColorTexture(texture("color"))
    .setNormalTexture(texture("normal"));
  const primitive = document
    .createPrimitive()
    .setAttribute("POSITION", position)
    .setAttribute("TEXCOORD_0", uv)
    .setMaterial(material);
  const node = document.createNode("body").setMesh(document.createMesh().addPrimitive(primitive));
  document.createScene().addChild(node);
  return new NodeIO().writeBinary(document);
}

test("the mesh for the rigging service faces +Z and has small JPEG textures", async () => {
  const result = await prepareModel(await glb(turned(person, 90)), {
    kind: "human",
    maxFaces: 1000,
    textureSize: 32,
    yaw: null,
  });
  assert.ok(angleBetween(result.turn, -90) <= 4);
  const document = await new NodeIO().readBinary(result.bytes);
  const position = document.getRoot().listMeshes()[0].listPrimitives()[0].getAttribute("POSITION")!;
  // Depth, front to back, is now along Z and the shoulders are along X.
  assert.ok(Math.abs(position.getMax([])[0] - 0.3) < 0.03);
  assert.ok(position.getMax([])[2] > 0.24);
  for (const texture of document.getRoot().listTextures()) {
    assert.equal(texture.getMimeType(), "image/jpeg");
    assert.deepEqual(texture.getSize(), [32, 32]);
  }
  const byHand = await prepareModel(await glb(person), {
    kind: "human", maxFaces: 1000, textureSize: 32, yaw: 45,
  });
  assert.equal(byHand.turn, 45);
});

test("the finished model keeps only the texture Kagura draws", async () => {
  const result = await finishModel(await glb(person));
  const document = await new NodeIO().readBinary(result.bytes);
  assert.deepEqual(document.getRoot().listTextures().map((texture) => texture.getName()), ["color"]);
  assert.ok(Math.abs(result.extent[1] - 1.8) < 1e-6);
  assert.deepEqual([result.joints, result.clips], [[], []]);
});

test("options are checked before anything is paid for", () => {
  const options = parseCharacterArgs(["knight", "--image", "k.png", "--yaw", "-90"]);
  assert.equal(options.kind, "human");
  assert.equal(options.yaw, -90);
  assert.equal(options.height, CHARACTER_KINDS.human.height);
  assert.equal(parseCharacterArgs(["gate", "--glb", "g.glb", "--kind", "prop"]).height, 1);
  for (const [argv, message] of [
    [["--image", "k.png"], /needs a name/],
    [["../up", "--image", "k.png"], /needs a name/],
    [["knight"], /either --image or --glb/],
    [["knight", "--image", "k.png", "--glb", "k.glb"], /either --image or --glb/],
    [["knight", "--image", "k.png", "--kind", "fish"], /unknown kind/],
    [["knight", "--image", "k.png", "--model", "none"], /unknown model/],
    [["knight", "--image", "k.png", "--faces", "0"], /invalid value/],
    [["knight", "--image", "k.png", "--texture-size", "1.5"], /invalid value/],
    [["knight", "--image"], /needs a value/],
    [["knight", "--image", "k.png", "--role", ""], /needs a value/],
    [["knight", "--image", "k.png", "--typo", "1"], /unknown option/],
  ] satisfies [string[], RegExp][]) {
    assert.throws(() => parseCharacterArgs(argv), message);
  }
});

test("results go to the chosen game", () => {
  const paths = characterPaths({ name: "knight", game: "examples/games/mine" }, "/repo");
  assert.equal(paths.model, "/repo/examples/games/mine/assets/characters/knight.glb");
  assert.equal(paths.work, "/repo/output/characters/knight");
});

test("the rig request avoids the stretching default and asks for in-place motions", () => {
  const human = riggingInput("human", "u");
  assert.equal(human.skinning_method, "core");
  assert.equal(human.in_place, true);
  assert.equal(human.animation_presets!.length, 5);
  assert.equal("animation_presets" in riggingInput("dragon", "u"), false);
});

test("an unusable rig is reported", () => {
  const { requiredJoints, motions } = CHARACTER_KINDS.human;
  const good = { joints: requiredJoints, clips: Object.values(motions), extent: [1, 2, 1] };
  assert.deepEqual(modelProblems("human", good), []);
  assert.match(modelProblems("human", { ...good, joints: ["Hips"] })[0], /missing bones: Spine/);
  assert.match(modelProblems("human", { ...good, clips: [] })[0], /missing motions/);
});

test("registering again replaces the entry in place", () => {
  const first = upsertCharacter(null, { id: "a", height: 1 });
  const both = upsertCharacter(first, { id: "b", height: 1 });
  assert.deepEqual(upsertCharacter(both, { id: "a", height: 2 }), {
    version: 1,
    characters: [{ id: "a", height: 2 }, { id: "b", height: 1 }],
  });
});

test("a new model takes over a part, and the rest of the cast stays", () => {
  const cast = { rival: { character: "mannequin", height: 2, color: "#ff7366" }, gate: { height: 3 } };
  const index = upsertCharacter({ version: 1, characters: [{ id: "mannequin" }], cast }, { id: "knight" });
  assert.deepEqual(index.cast, cast);
  assert.deepEqual(castCharacter(index, "rival", "knight"), {
    version: 1,
    characters: [{ id: "mannequin" }, { id: "knight" }],
    cast: { ...cast, rival: { character: "knight", height: 2, color: "#ff7366" } },
  });
  assert.deepEqual(castCharacter(index, "gate", "knight").cast!.gate, { height: 3, character: "knight" });
  assert.throws(() => castCharacter(index, "coach", "knight"), /no part coach \(there is: rival, gate\)/);
  assert.throws(() => castCharacter(null, "coach", "knight"), /there is: none/);
});

test("two nodes that share a mesh keep their own places", async () => {
  const io = new NodeIO();
  const document = await io.readBinary(await glb(box([-0.1, 0, -0.1], [0.1, 1, 0.1])));
  const [node] = document.getRoot().listNodes();
  node.setTranslation([-1, 0, 0]);
  const twin = document.createNode("twin").setMesh(node.getMesh()).setTranslation([1, 0, 0]);
  document.getRoot().listScenes()[0].addChild(twin);
  const result = await prepareModel(await io.writeBinary(document), {
    kind: "human", maxFaces: 1000, textureSize: 32, yaw: 0,
  });
  const sides = (await io.readBinary(result.bytes)).getRoot().listMeshes().map(
    (mesh) => Math.round(mesh.listPrimitives()[0].getAttribute("POSITION")!.getMin([])[0]),
  );
  assert.deepEqual(sides.sort((a, b) => a - b), [-1, 1]);
});

/** A box and, on a hinge of its own, a lid that a clip opens. */
async function chest() {
  const io = new NodeIO();
  const document = await io.readBinary(await glb(box([-0.5, 0, -0.3], [0.5, 1, 0.3])));
  const [buffer] = document.getRoot().listBuffers();
  const [body] = document.getRoot().listNodes();
  const hinge = document.createNode("hinge").setTranslation([0, 1, -0.3]);
  hinge.addChild(document.createNode("lid").setMesh(body.getMesh()).setScale([1, 0.2, 1]).setTranslation([0, 0, 0.3]));
  document.getRoot().listScenes()[0].addChild(hinge);
  const accessor = (type: "SCALAR" | "VEC4", values: number[]) =>
    document.createAccessor().setType(type).setArray(new Float32Array(values)).setBuffer(buffer);
  const sampler = document.createAnimationSampler()
    .setInput(accessor("SCALAR", [0, 1]))
    .setOutput(accessor("VEC4", [0, 0, 0, 1, -Math.SQRT1_2, 0, 0, Math.SQRT1_2]));
  const channel = document.createAnimationChannel().setSampler(sampler).setTargetNode(hinge).setTargetPath("rotation");
  document.createAnimation("open").addSampler(sampler).addChannel(channel);
  return io.writeBinary(document);
}

test("a prop keeps its nodes, its clips and, without --yaw, its direction", async () => {
  const options = { kind: "prop", maxFaces: 1000, textureSize: 32 } as const;
  const straight = await prepareModel(await chest(), { ...options, yaw: null });
  assert.deepEqual([straight.turn, straight.certain, straight.after], [0, false, 24]);
  const result = await finishModel(straight.bytes);
  assert.deepEqual([result.joints, result.clips, result.triangles], [[], ["open"], 24]);
  assert.deepEqual(result.extent.map((value) => Number(value.toFixed(4))), [1, 1.2, 0.6]);
  assert.deepEqual(modelProblems("prop", result), []);
  const root = (await new NodeIO().readBinary(result.bytes)).getRoot();
  assert.equal(root.listAnimations()[0].listChannels()[0].getTargetNode()!.getName(), "hinge");
  assert.deepEqual(root.listTextures().map((texture) => texture.getSize()), [[32, 32]]);
  // Turned as a whole, so that the clip still opens the lid to the back.
  const turned = await finishModel((await prepareModel(await chest(), { ...options, yaw: 90 })).bytes);
  assert.deepEqual(turned.extent.map((value) => Number(value.toFixed(4))), [0.6, 1.2, 1]);
});

test("only the glass of a prop keeps a texture that can be seen through", async () => {
  const io = new NodeIO();
  const document = await io.readBinary(await chest());
  const root = document.getRoot();
  const clear = await sharp({ create: { width: 64, height: 64, channels: 4, background: { r: 0, g: 0, b: 255, alpha: 0.5 } } })
    .png().toBuffer();
  const [body] = root.listMeshes()[0].listPrimitives();
  body.getMaterial()!.getBaseColorTexture()!.setImage(clear);
  const glass = document.createMaterial("glass").setAlphaMode("BLEND")
    .setBaseColorTexture(document.createTexture("pane").setImage(clear).setMimeType("image/png"));
  root.listMeshes()[0].addPrimitive(body.clone().setMaterial(glass));
  const source = await io.writeBinary(document);
  for (const [kind, pane] of [["prop", "image/png"], ["human", "image/jpeg"]] as const) {
    const result = await prepareModel(source, { kind, maxFaces: 1000, textureSize: 32, yaw: 0 });
    const textures = (await io.readBinary(result.bytes)).getRoot().listMaterials()
      .map((material) => material.getBaseColorTexture()!);
    assert.deepEqual(textures.map((texture) => texture.getMimeType()), ["image/jpeg", pane]);
    const { hasAlpha, width } = await sharp(Buffer.from(textures[1].getImage()!)).metadata();
    assert.deepEqual([hasAlpha, width], [kind === "prop", 32]);
  }
});

test("a prop is compared with the block it takes the place of", () => {
  assert.equal(
    describeFit({ height: 2.4, width: 3, depth: 0.5 }, 1, [1, 1.2, 0.6]),
    "2.00 x 2.40 x 1.20 wide, high and deep; the block is 3.00 x 2.40 x 0.50",
  );
  // The sizes that `Role` has for a part that leaves them out.
  assert.match(describeFit({ height: 2 }, 1, [1, 1, 1]), /the block is 0\.70 x 2\.00 x 0\.70$/);
  // Without a height, the part is as high as its character.
  assert.equal(
    describeFit({}, 1, [4, 2, 2]),
    "2.00 x 1.00 x 1.00 wide, high and deep; the block is 0.35 x 1.00 x 0.35",
  );
});

async function workspace(run: (directory: string) => Promise<void>) {
  const directory = await mkdtemp(join(tmpdir(), "kagura-character-"));
  try {
    await run(directory);
  } finally {
    await rm(directory, { recursive: true });
  }
}

const load = async <T>(path: string): Promise<T> => JSON.parse(await readFile(path, "utf8"));

test("a failed write keeps the old file and leaves nothing behind", () =>
  workspace(async (directory) => {
    const path = join(directory, "state.json");
    await writeJson(path, { step: 1 });
    // Not something the types allow, so that the write itself fails.
    await assert.rejects(replaceFile(path, { not: "bytes" } as unknown as Uint8Array));
    assert.deepEqual(await load(path), { step: 1 });
    assert.deepEqual(await readdir(directory), ["state.json"]);
  }));

test("characters registered at the same time are all kept", () =>
  workspace(async (directory) => {
    const path = join(directory, "index.json");
    await writeJson(path, null);
    const ids = ["a", "b", "c", "d"];
    await Promise.all(ids.map((id) => withLock(path, async () =>
      writeJson(path, upsertCharacter(await load<CharacterIndex<{ id: string }> | null>(path), { id })),
    )));
    assert.deepEqual((await load<CharacterIndex>(path)).characters.map(({ id }) => id).sort(), ids);
    await withLock(path, () => assert.rejects(withLock(path, () => {}, 60), /held by another run/));
  }));

test("a paid job is not submitted again unless it was clearly refused", () =>
  workspace(async (directory) => {
    const recordPath = join(directory, "job.json");
    let calls = 0;
    const run = async (submit: () => Partial<QueuedJob>) => {
      const record = await load<JobRecord>(recordPath).catch(() => null);
      return submitOnce({ recordPath, record, endpoint: "e", submit: () => { calls += 1; return submit() as QueuedJob; } });
    };
    const refuse = () => { throw Object.assign(new Error("bad"), { status: 422 }); };
    const vanish = () => { throw new Error("connection lost"); };
    await assert.rejects(run(refuse), /bad/);
    await assert.rejects(run(vanish), /connection lost/);
    await assert.rejects(run(() => ({ request_id: "x" })), /may already be running/);
    assert.equal(calls, 2);
    await rm(recordPath);
    assert.equal((await run(() => ({ request_id: "x" }))).request_id, "x");
    assert.equal((await run(vanish)).request_id, "x");
    assert.equal(calls, 3);
  }));
