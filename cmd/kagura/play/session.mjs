// The outside of a game being played: it can be asked, and it can be ended.
import {isMainThread, parentPort, Worker, workerData} from 'node:worker_threads';
import {serveGame} from './game-worker.mjs';

/** Seconds of real time one script may take, and a replay of many. */
const SCRIPT_LIMIT = 60;
export const REPLAY_LIMIT = 600;

/**
 * `replyLimit` is the seconds anything but a script may take. One tick that
 * takes longer than a script's time and this ends the game.
 * @param {{bundle: string, directory: string, seed?: number, width?: number, height?: number, initialState?: string, replyLimit?: number}} options
 */
export async function startSession({seed = 1, replyLimit = 30, ...options}) {
  // This file, or the bundle it is part of, is also what runs inside.
  const worker = new Worker(new URL(import.meta.url), {
    workerData: {kaguraPlaytest: {seed, ...options}}, execArgv: [], stdout: true, stderr: true,
  });
  const waiting = new Map();
  let nextId = 0, ended = null;
  function end(reason) {
    ended ??= reason;
    for (const {reject} of waiting.values()) reject(new Error(ended));
    waiting.clear();
  }
  worker.on('message', ({id, value, error, log}) => {
    const request = waiting.get(id);
    waiting.delete(id);
    if (error == null) request?.resolve(value);
    else request?.reject(new Error([error, ...(log ?? []).map(line => '  ' + line)].join('\n')));
  });
  worker.on('error', error => end(`the game stopped working: ${error.message}`));
  worker.on('exit', () => end('the game has ended'));
  function ask(operation, values = [], limit = replyLimit) {
    if (ended) return Promise.reject(new Error(ended));
    const id = nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        // A tick that never returns cannot be asked to stop.
        end(`the game did not answer for ${limit} seconds. It may be in an endless loop`);
        worker.terminate();
      }, limit * 1000);
      const settle = finish => value => { clearTimeout(timer); finish(value); };
      waiting.set(id, {resolve: settle(resolve), reject: settle(reject)});
      worker.postMessage({id, operation, arguments: values});
    });
  }
  const session = {
    options: {seed, ...options},
    act: (lines, limit = SCRIPT_LIMIT) => ask('act', [lines, limit], limit + replyLimit),
    observe: (source = '', path = '') => ask('observe', [source, path]),
    frame: () => ask('frame'),
    digest: () => ask('digest'),
    history: () => ask('history'),
    tick: () => ask('tick'),
    facts: () => ask('facts'),
    /** End the script in progress at the next tick. */
    stop: reason => worker.postMessage({stop: reason}),
    close: () => worker.terminate(),
  };
  try { return Object.assign(session, await ask('start')); }
  catch (error) { await worker.terminate(); throw error; }
}

/** The CPU renderer draws 2D only; a picture that lacks something says so. */
export function pictureNote(frame) {
  return frame.skippedCommands > 0
    ? `${frame.skippedCommands} 3D draw commands are missing from this picture; read source scene for them` : '';
}

if (!isMainThread && workerData?.kaguraPlaytest) await serveGame(parentPort, workerData.kaguraPlaytest);
