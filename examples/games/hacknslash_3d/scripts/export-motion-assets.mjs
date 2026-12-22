import { spawnSync } from "node:child_process";
import { writeFile } from "node:fs/promises";
import { fileURLToPath, pathToFileURL } from "node:url";
import { resolveBuildArtifact } from "../../../../scripts/moon-build-artifact-utils.mjs";
import { validateMotionAsset } from "../../../../editor/studio/motions/contract.mjs";
import { roundMotionAsset } from "./motion-asset-json.mjs";
const root = new URL("../", import.meta.url);
const result = spawnSync(
  "moon",
  ["build", "motion_api", "--target", "js", "--release"],
  { cwd: root, stdio: "inherit" },
);
if (result.status !== 0) process.exit(result.status ?? 1);
const artifact = resolveBuildArtifact(
  fileURLToPath(new URL("_build/js/release/build/motion_api.js", root)),
);
if (!artifact) throw Error("Missing motion API build");
const { export_asset, export_hunter_asset, export_wolf_asset, export_zombie_asset } = await import(
  pathToFileURL(artifact)
);
const asset = validateMotionAsset(roundMotionAsset(JSON.parse(export_asset())));
await writeFile(
  new URL("motions/enemies.kgrmotion", root),
  JSON.stringify(asset) + "\n",
);
console.log(
  `${asset.models.length} models / ${asset.weapons.length} weapon sets / ${asset.clips.length} clips exported from game assets`,
);
const hunter = validateMotionAsset(roundMotionAsset(JSON.parse(export_hunter_asset())));
await writeFile(
  new URL("motions/hunter.kgrmotion", root),
  JSON.stringify(hunter) + "\n",
);
console.log(`${hunter.weapons.length} hunter weapon/motion sets exported`);

const wolf = validateMotionAsset(roundMotionAsset(JSON.parse(export_wolf_asset())));
await writeFile(new URL("motions/wolf.kgrmotion", root), JSON.stringify(wolf) + "\n");
console.log(`${wolf.skeleton.length} quadruped joints / ${wolf.clips.length} wolf motions exported`);

const zombie = validateMotionAsset(roundMotionAsset(JSON.parse(export_zombie_asset())));
await writeFile(new URL("motions/zombie.kgrmotion", root), JSON.stringify(zombie) + "\n");
console.log(`${zombie.skeleton.length} biped joints / ${zombie.clips.length} zombie motions exported`);
