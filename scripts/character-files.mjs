// File updates that survive an interruption or a second process.
import { mkdir, rename, rm, rmdir, writeFile } from "node:fs/promises";

const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

/** Readers see the old file or the new one, never a part of it. */
export async function replaceFile(path, content) {
  const temporary = `${path}.${process.pid}.tmp`;
  try {
    await writeFile(temporary, content);
    await rename(temporary, path);
  } catch (error) {
    await rm(temporary, { force: true });
    throw error;
  }
}

export const writeJson = (path, value) =>
  replaceFile(path, `${JSON.stringify(value, null, 2)}\n`);

/** Run `change` while no other process holds the lock for `path`. */
export async function withLock(path, change, waitMs = 10_000) {
  const lock = `${path}.lock`;
  const deadline = Date.now() + waitMs;
  for (;;) {
    try {
      await mkdir(lock);
      break;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
      if (Date.now() >= deadline) {
        throw new Error(`${lock} is held by another run; if none is running, remove that directory`);
      }
      await sleep(50);
    }
  }
  try {
    return await change();
  } finally {
    await rmdir(lock);
  }
}

/**
 * Submit a paid job at most once. The record exists from before the request is
 * sent, so an answer that never arrived is noticed instead of submitted again.
 */
export async function submitOnce({ recordPath, record, endpoint, submit }) {
  if (record?.request_id) return record;
  if (record) {
    throw new Error(
      `an earlier run stopped while submitting to ${endpoint}, so the job may already be running and billed. ` +
        `Check the requests in the fal dashboard, then remove ${recordPath} to submit again`,
    );
  }
  await writeJson(recordPath, { endpoint, submitting: true });
  let answer;
  try {
    answer = await submit();
  } catch (error) {
    // A 4xx answer means the job was refused. Anything else leaves it open.
    if (error.status >= 400 && error.status < 500) await rm(recordPath);
    throw error;
  }
  const { request_id, status_url, response_url } = answer;
  const job = { endpoint, request_id, status_url, response_url };
  await writeJson(recordPath, job);
  return job;
}
