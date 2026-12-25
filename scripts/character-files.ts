// File updates that survive an interruption or a second process.
import { mkdir, rename, rm, rmdir, writeFile } from "node:fs/promises";

/** An answer other than 2xx. A lost connection is an `Error` without a status. */
export interface RequestError extends Error {
  status?: number;
  retryable?: boolean;
}

/** The part of the queue's answer to a submit that is needed to follow the job. */
export interface QueuedJob {
  request_id: string;
  status_url: string;
  response_url: string;
}

export interface SubmittedJob extends QueuedJob {
  endpoint: string;
}

/** Stands in the record from before the request is sent until it is answered. */
export interface PendingJob {
  endpoint: string;
  submitting: true;
  request_id?: undefined;
}

export type JobRecord = PendingJob | SubmittedJob;

export interface Submission {
  recordPath: string;
  /** What `recordPath` holds, or null when nothing was submitted yet. */
  record: JobRecord | null;
  endpoint: string;
  submit: () => QueuedJob | Promise<QueuedJob>;
}

const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms));

/** Readers see the old file or the new one, never a part of it. */
export async function replaceFile(path: string, content: string | Uint8Array) {
  const temporary = `${path}.${process.pid}.tmp`;
  try {
    await writeFile(temporary, content);
    await rename(temporary, path);
  } catch (error) {
    await rm(temporary, { force: true });
    throw error;
  }
}

export const writeJson = (path: string, value: unknown) =>
  replaceFile(path, `${JSON.stringify(value, null, 2)}\n`);

/** Run `change` while no other process holds the lock for `path`. */
export async function withLock<T>(path: string, change: () => T | Promise<T>, waitMs = 10_000): Promise<T> {
  const lock = `${path}.lock`;
  const deadline = Date.now() + waitMs;
  for (;;) {
    try {
      await mkdir(lock);
      break;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "EEXIST") throw error;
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
export async function submitOnce({ recordPath, record, endpoint, submit }: Submission): Promise<SubmittedJob> {
  if (record?.request_id) return record;
  if (record) {
    throw new Error(
      `an earlier run stopped while submitting to ${endpoint}, so the job may already be running and billed. ` +
        `Check the requests in the fal dashboard, then remove ${recordPath} to submit again`,
    );
  }
  await writeJson(recordPath, { endpoint, submitting: true });
  let answer: QueuedJob;
  try {
    answer = await submit();
  } catch (error) {
    // A 4xx answer means the job was refused. Anything else leaves it open.
    if ((error as RequestError).status! >= 400 && (error as RequestError).status! < 500) await rm(recordPath);
    throw error;
  }
  const { request_id, status_url, response_url } = answer;
  const job = { endpoint, request_id, status_url, response_url };
  await writeJson(recordPath, job);
  return job;
}
