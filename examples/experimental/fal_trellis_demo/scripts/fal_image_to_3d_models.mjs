// Image-to-3D endpoints the demo can call, one entry per model family.
// `buildInput` maps the shared options onto each endpoint's own field names.
// `faces` is a request, not a guarantee: read the triangle count off the GLB.

export const DEFAULT_MODEL = "tripo";

const compact = (input) =>
  Object.fromEntries(Object.entries(input).filter(([, value]) => value != null));

export const IMAGE_TO_3D_MODELS = {
  trellis: {
    endpoint: "fal-ai/trellis-2",
    // The schema calls decimation_target a vertex count, but it behaves as a
    // face count: 25,000 returned 24,423 triangles.
    buildInput: ({ imageUrl, faces, seed, trellis = {} }) =>
      compact({
        ...trellis,
        image_url: imageUrl,
        seed,
        decimation_target: faces == null ? null : Math.max(5000, faces),
      }),
  },
  hunyuan: {
    endpoint: "hunyuan-3d/v3.6/image-to-3d",
    buildInput: ({ imageUrl, faces }) =>
      compact({ image_url: imageUrl, face_count: faces, texture_resolution: "2k" }),
  },
  tripo: {
    endpoint: "tripo3d/h3.5/image-to-3d",
    buildInput: ({ imageUrl, faces, seed }) =>
      compact({ image_url: imageUrl, face_limit: faces, model_seed: seed }),
  },
  meshy: {
    endpoint: "meshy/v7.5/image-to-3d",
    buildInput: ({ imageUrl, faces }) =>
      compact({
        image_url: imageUrl,
        should_remesh: faces == null ? null : true,
        target_polycount: faces,
        target_formats: ["glb"],
      }),
  },
  rodin: {
    endpoint: "fal-ai/hyper3d/rodin/v2.5",
    // Rodin only takes fixed steps, so pick the closest triangle preset.
    buildInput: ({ imageUrl, faces, seed }) =>
      compact({
        image_urls: [imageUrl],
        material: "PBR",
        seed,
        quality_mesh_option: faces == null ? null : nearestRodinPreset(faces),
      }),
  },
  seed3d: {
    endpoint: "bytedance/seed3d/v3",
    // The lowest tier is about 300K faces; it has no game-sized output.
    buildInput: ({ imageUrl }) => ({ image_url: imageUrl, geometry_quality: "low" }),
  },
  lowpoly: {
    endpoint: "hyper3d/lowpoly/image-to-3d",
    // The default "Shaded" material is an emissive texture on black, which
    // renders black in a viewer that reads the base color.
    buildInput: ({ imageUrl, faces }) =>
      compact({
        image_urls: [imageUrl],
        face_count: faces,
        mesh_mode: "Raw",
        material: "PBR",
      }),
  },
};

const RODIN_TRIANGLE_PRESETS = [
  [2_000, "2K Triangle"],
  [20_000, "20K Triangle"],
  [50_000, "50K Triangle"],
  [150_000, "150K Triangle"],
  [500_000, "500K Triangle"],
  [1_000_000, "1M Triangle"],
  [2_000_000, "2M Triangle"],
];

function nearestRodinPreset(faces) {
  return RODIN_TRIANGLE_PRESETS.reduce((best, preset) =>
    Math.abs(preset[0] - faces) < Math.abs(best[0] - faces) ? preset : best,
  )[1];
}

export function resolveImageTo3dModel(name) {
  const model = Object.hasOwn(IMAGE_TO_3D_MODELS, name) ? IMAGE_TO_3D_MODELS[name] : null;
  if (!model) {
    throw new Error(
      `unknown model: ${name} (expected ${Object.keys(IMAGE_TO_3D_MODELS).join(", ")})`,
    );
  }
  return model;
}

/** Endpoints name the result `model_glb` or `model_mesh`. */
export function extractModelUrl(payload) {
  return payload?.model_glb?.url ?? payload?.model_mesh?.url ?? "";
}
