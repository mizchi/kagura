import test from "node:test";
import assert from "node:assert/strict";

import {
  EXAMPLE_GENERATED_DIR,
  applyFalTrellisPreset,
  defaultOutputPathForImage,
  parseFalTrellisAssetArgs,
  toDemoQueryAssetPath,
  trellisOptions,
} from "./fal_trellis_asset_utils.mjs";
import {
  IMAGE_TO_3D_MODELS,
  extractModelUrl,
  resolveImageTo3dModel,
} from "./fal_image_to_3d_models.mjs";

test("every model forwards the image and never sends null fields", () => {
  for (const [name, model] of Object.entries(IMAGE_TO_3D_MODELS)) {
    const input = model.buildInput({ imageUrl: "data:image/png;base64,AAA=", faces: 50000, seed: null });
    assert.match(JSON.stringify(input), /base64,AAA=/, name);
    assert.ok(Object.values(input).every((value) => value != null), name);
  }
});

test("faces maps onto each endpoint's own field", () => {
  const build = (name, faces) => IMAGE_TO_3D_MODELS[name].buildInput({ imageUrl: "x", faces });
  assert.equal(build("trellis", 50000).decimation_target, 50000);
  assert.equal(build("trellis", 1000).decimation_target, 5000);
  assert.equal(build("hunyuan", 50000).face_count, 50000);
  assert.equal(build("tripo", 50000).face_limit, 50000);
  assert.equal(build("meshy", 50000).target_polycount, 50000);
  assert.equal(build("meshy", 50000).should_remesh, true);
  assert.equal(build("rodin", 45000).quality_mesh_option, "50K Triangle");
  assert.equal(build("lowpoly", 4000).face_count, 4000);
});

test("resolveImageTo3dModel rejects unknown and inherited names", () => {
  assert.throws(() => resolveImageTo3dModel("nope"), /unknown model: nope/);
  assert.throws(() => resolveImageTo3dModel("toString"), /unknown model/);
});

test("extractModelUrl reads both result shapes", () => {
  assert.equal(extractModelUrl({ model_glb: { url: "a" } }), "a");
  assert.equal(extractModelUrl({ model_mesh: { url: "b" } }), "b");
  assert.equal(extractModelUrl({}), "");
});

test("parseFalTrellisAssetArgs requires either image or image-url", () => {
  assert.throws(() => parseFalTrellisAssetArgs([]), /either --image or --image-url is required/);
});

test("parseFalTrellisAssetArgs parses image, preset, preprocess and remesh", () => {
  const args = parseFalTrellisAssetArgs([
    "--image",
    "assets/input.png",
    "--model",
    "trellis",
    "--preset",
    "hard-surface",
    "--preprocess",
    "isolate",
    "--remesh",
    "false",
  ]);
  assert.equal(args.image, "assets/input.png");
  assert.equal(args.preset, "hard-surface");
  assert.equal(args.preprocess, "isolate");
  assert.equal(args.remesh, false);
});

test("Trellis tuning flags are refused for other models instead of being ignored", () => {
  assert.throws(
    () => parseFalTrellisAssetArgs(["--image", "a.png", "--preset", "hard-surface"]),
    /need --model trellis/,
  );
});

test("applyFalTrellisPreset fills hard-surface defaults", () => {
  const args = applyFalTrellisPreset({
    image: "assets/input.png",
    imageUrl: "",
    output: "",
    seed: null,
    preset: "hard-surface",
    preprocess: "",
    resolution: null,
    textureSize: null,
    preprocessPadding: 0.14,
    preprocessSize: 1024,
    ssGuidanceStrength: null,
    shapeSlatGuidanceStrength: null,
    shapeSlatSamplingSteps: null,
    remesh: null,
    pollIntervalMs: 1500,
  });
  assert.equal(args.resolution, 1024);
  assert.equal(args.textureSize, 2048);
  assert.equal(args.remesh, true);
});

test("trellis tuning flags reach the request and unset ones are dropped", () => {
  const args = parseFalTrellisAssetArgs(["--image", "a.png", "--model", "trellis", "--resolution", "1024", "--remesh", "--seed", "42"]);
  const input = IMAGE_TO_3D_MODELS.trellis.buildInput({
    imageUrl: "x", seed: args.seed, faces: args.faces, trellis: trellisOptions(args),
  });
  assert.deepEqual(input, { resolution: 1024, remesh: true, image_url: "x", seed: 42 });
});

test("defaultOutputPathForImage resolves into the demo generated dir", () => {
  const output = defaultOutputPathForImage("examples/experimental/fal_trellis_demo/assets/fal_samples/chest-open.png");
  assert.match(output, new RegExp(`${EXAMPLE_GENERATED_DIR.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}.+chest-open-tripo\\.glb$`));
});

test("defaultOutputPathForImage names the file after the model", () => {
  assert.match(defaultOutputPathForImage("chest.png", "tripo"), /chest-tripo\.glb$/);
});

test("toDemoQueryAssetPath rewrites generated paths into local demo asset paths", () => {
  const queryPath = toDemoQueryAssetPath(
    "/tmp/repo/examples/experimental/fal_trellis_demo/assets/generated/chest-open-trellis.glb",
    "/tmp/repo",
  );
  assert.equal(queryPath, "./assets/generated/chest-open-trellis.glb");
});
