// Picture -> textured mesh -> rig -> playable character in a game. A prop goes
// into the game without the rig.
//
//   just character knight "--image knight.png"
//   just character chest "--image chest.png --kind prop --role treasure"
//
// Every step leaves its result in output/characters/<name>/, and a re-run
// continues from there. Submitted jobs are recorded before polling, so a lost
// connection does not pay for the same job twice.
import { createHash } from "node:crypto";
import { existsSync } from "node:fs";
import { mkdir, readFile, rm } from "node:fs/promises";
import { basename, dirname, relative, resolve } from "node:path";

import {
  extractModelUrl,
  resolveImageTo3dModel,
} from "../examples/experimental/fal_trellis_demo/scripts/fal_image_to_3d_models.mjs";
import {
  bytesToDataUri,
  mimeTypeFromImagePath,
} from "../examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset_utils.mjs";
import { replaceFile, submitOnce, withLock, writeJson } from "./character-files.ts";
import type { JobRecord, RequestError } from "./character-files.ts";
import { finishModel, prepareModel } from "./character-mesh.ts";
import {
  RIGGING_ENDPOINT,
  USAGE,
  characterPaths,
  isRigged,
  kindDefaults,
  parseCharacterArgs,
  modelProblems,
  riggingInput,
  castCharacter,
  describeFit,
  upsertCharacter,
} from "./character-pipeline-utils.ts";
import type { CharacterEntry, CharacterIndex } from "./character-pipeline-utils.ts";

/** One entry of the image-to-3D list, which is not typed itself. */
interface ImageTo3dModel {
  endpoint: string;
  buildInput(options: { imageUrl: string; faces: number }): unknown;
}

const QUEUE = "https://queue.fal.run";
const UPLOAD = "https://rest.alpha.fal.ai/storage/upload/initiate?storage_type=fal-cdn-v3";
const POLL_MS = 4000;

const log = (step: string, message: string) => console.log(`[${step}] ${message}`);
const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms));
const digest = (value: string | Uint8Array) => createHash("sha256").update(value).digest("hex").slice(0, 16);
const readJson = async <T>(path: string): Promise<T> => JSON.parse(await readFile(path, "utf8"));

function authorization() {
  const key = process.env.FAL_KEY || process.env.FAL_API_KEY || process.env.FAL_AI;
  if (!key) throw new Error("FAL_KEY or FAL_API_KEY or FAL_AI is required");
  return { Authorization: `Key ${key}` };
}

async function request(url: string, options: RequestInit = {}) {
  const response = await fetch(url, options);
  if (!response.ok) {
    const error: RequestError = new Error(`${new URL(url).host} answered ${response.status}: ${(await response.text()).slice(0, 500)}`);
    error.status = response.status;
    error.retryable = response.status >= 500 || response.status === 429;
    throw error;
  }
  return response;
}

/** Only for reads: repeating a submit would pay twice. */
async function read(url: string, options?: RequestInit) {
  for (let attempt = 1; ; attempt += 1) {
    try {
      return await request(url, options);
    } catch (error) {
      if ((error as RequestError).retryable === false || attempt >= 5) throw error;
      await sleep(1500 * attempt);
    }
  }
}

async function runJob(step: string, endpoint: string, recordPath: string, buildInput: () => unknown): Promise<unknown> {
  const record = existsSync(recordPath) ? await readJson<JobRecord>(recordPath) : null;
  const body = record ? null : JSON.stringify(await buildInput());
  const headers = { ...authorization(), "Content-Type": "application/json" };
  const job = await submitOnce({
    recordPath,
    record,
    endpoint,
    submit: async () =>
      (await request(`${QUEUE}/${endpoint}`, { method: "POST", headers, body })).json(),
  });
  log(step, record ? `continuing ${job.request_id}` : `submitted to ${endpoint} (${job.request_id})`);
  let last = "";
  for (;;) {
    const { status }: { status: string } = await (await read(job.status_url, { headers: authorization() })).json();
    if (status !== last) log(step, status);
    last = status;
    if (status === "COMPLETED") break;
    if (["FAILED", "ERROR", "CANCELLED"].includes(status)) break;
    await sleep(POLL_MS);
  }
  try {
    return await (await read(job.response_url, { headers: authorization() })).json();
  } catch (error) {
    // The job itself was rejected and will stay so; let a re-run submit. Other
    // errors, such as a key without access, say nothing about the job.
    if ((error as RequestError).status === 400 || (error as RequestError).status === 422) await rm(recordPath);
    throw error;
  }
}

async function upload(path: string) {
  const started = await request(UPLOAD, {
    method: "POST",
    headers: { ...authorization(), "Content-Type": "application/json" },
    body: JSON.stringify({ content_type: "model/gltf-binary", file_name: basename(path) }),
  });
  const { upload_url, file_url }: { upload_url: string; file_url: string } = await started.json();
  await request(upload_url, {
    method: "PUT",
    headers: { "Content-Type": "model/gltf-binary" },
    body: await readFile(path),
  });
  return file_url;
}

async function download(result: unknown, path: string) {
  const url: string = extractModelUrl(result);
  if (!url) throw new Error(`the result has no model: ${JSON.stringify(result).slice(0, 500)}`);
  await replaceFile(path, Buffer.from(await (await read(url)).arrayBuffer()));
}

async function main() {
  const options = parseCharacterArgs(process.argv.slice(2));
  const paths = characterPaths(options);
  const source = await readFile(options.image || options.glb);
  const readIndex = async () => (existsSync(paths.index) ? await readJson<CharacterIndex>(paths.index) : null);
  // A part that does not exist is noticed before anything is paid for.
  if (options.role) castCharacter(await readIndex(), options.role, options.name);
  await mkdir(paths.work, { recursive: true });

  // A step is reused only while everything it was made from is the same.
  const generateKey = digest(
    options.image ? `${digest(source)} ${options.model} ${options.faces}` : digest(source),
  );
  const prepareKey = digest(
    `${generateKey} ${options.kind} ${options.faces} ${options.textureSize} ${options.yaw}`,
  );
  const { kind } = options;
  const rigKey = isRigged(kind) ? digest(`${prepareKey} ${JSON.stringify(riggingInput(kind, ""))}`) : "";
  const statePath = resolve(paths.work, "state.json");
  const state: Record<string, string> = !options.fresh && existsSync(statePath) ? await readJson(statePath) : {};
  const done = (step: string, key: string, path: string) => state[step] === key && existsSync(path);
  // An interruption must not leave the old key next to the new file.
  const begin = async (step: string) => {
    delete state[step];
    await writeJson(statePath, state);
  };
  const finish = async (step: string, key: string) => {
    state[step] = key;
    await writeJson(statePath, state);
  };
  const record = (step: string, key: string) => resolve(paths.work, `job-${step}-${key}.json`);
  if (options.fresh) {
    await rm(record("generate", generateKey), { force: true });
    if (rigKey) await rm(record("rig", rigKey), { force: true });
  }

  if (done("generate", generateKey, paths.generated)) {
    log("generate", "already done");
  } else if (options.glb) {
    await begin("generate");
    await replaceFile(paths.generated, source);
    log("generate", `using ${options.glb}`);
  } else {
    const model: ImageTo3dModel = resolveImageTo3dModel(options.model);
    const result = await runJob("generate", model.endpoint, record("generate", generateKey), () =>
      model.buildInput({
        imageUrl: bytesToDataUri(source, mimeTypeFromImagePath(options.image)),
        faces: options.faces,
      }),
    );
    await begin("generate");
    await download(result, paths.generated);
  }
  await finish("generate", generateKey);

  if (done("prepare", prepareKey, paths.prepared)) {
    log("prepare", "already done");
  } else {
    const prepared = await prepareModel(await readFile(paths.generated), {
      kind: options.kind,
      maxFaces: options.faces,
      textureSize: options.textureSize,
      yaw: options.yaw,
    });
    await begin("prepare");
    await replaceFile(paths.prepared, prepared.bytes);
    log("prepare", `turned ${prepared.turn} degrees, ${prepared.before} -> ${prepared.after} triangles`);
    if (prepared.after > options.faces) {
      log("prepare", `could not get down to ${options.faces} triangles without breaking the shape`);
    }
    if (!prepared.certain) {
      log("prepare", isRigged(kind)
        ? "could not tell the front from the back; if it walks backwards, pass --yaw"
        : "a prop keeps its direction; if its front is not where the block had its mark, pass --yaw");
    }
    await finish("prepare", prepareKey);
  }

  if (!isRigged(kind)) {
    log("rig", "a prop needs no bones");
  } else if (done("rig", rigKey, paths.rigged)) {
    log("rig", "already done");
  } else {
    const result = await runJob("rig", RIGGING_ENDPOINT, record("rig", rigKey), async () =>
      riggingInput(kind, await upload(paths.prepared)),
    );
    await begin("rig");
    await download(result, paths.rigged);
    await finish("rig", rigKey);
  }

  const finished = await finishModel(await readFile(isRigged(kind) ? paths.rigged : paths.prepared));
  const problems = modelProblems(kind, finished);
  if (problems.length > 0) {
    throw new Error(`the ${isRigged(kind) ? "rig" : "model"} is not usable: ${problems.join("; ")}`);
  }
  await mkdir(dirname(paths.model), { recursive: true });
  const entry: CharacterEntry = {
    id: options.name,
    model: `./assets/characters/${options.name}.glb`,
    height: options.height,
    motions: kindDefaults(kind).motions,
  };
  let part: Record<string, unknown> | undefined;
  await withLock(paths.index, async () => {
    const added = upsertCharacter(await readIndex(), entry);
    // Before the model is replaced: the part may have gone meanwhile.
    const index = options.role ? castCharacter(added, options.role, options.name) : added;
    // Inside the lock, because "just motion" adds to the same model.
    await replaceFile(paths.model, finished.bytes);
    await writeJson(paths.index, index);
    part = index.cast?.[options.role];
  });
  log(
    "register",
    `${relative(process.cwd(), paths.model)}: ${finished.triangles} triangles, ${finished.joints.length} bones, ${finished.clips.length} motions, ${(finished.bytes.length / 1e6).toFixed(1)} MB`,
  );
  if (part && !isRigged(kind)) log("register", `as ${options.role}: ${describeFit(part, entry.height, finished.extent)}`);
  // A project of `kagura new --3d` keeps its assets in public/.
  const game = basename(resolve(options.game));
  const start = game === "public" ? `kagura dev ${dirname(resolve(options.game))}` : `just dev ${game}`;
  if (!isRigged(kind) && !options.role) {
    log("play", `give it a part: "character": "${options.name}" in the cast of ${relative(process.cwd(), paths.index)}`);
    return;
  }
  log("play", `${start}, then open http://127.0.0.1:8080/${options.role ? "" : `?character=${options.name}`}`);
}

main().catch((error) => {
  console.error(error.message);
  if (process.argv.length <= 3) console.error(`\n${USAGE}`);
  process.exitCode = 1;
});
