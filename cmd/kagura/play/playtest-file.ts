// A playtest on disk: which game, how it was started, and the script.
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname, relative, resolve, sep} from 'node:path';
import {buildGame, findBundle, resolveGame} from './build-game.ts';
import type {ActReport, SessionOptions} from './game-worker.ts';
import {REPLAY_LIMIT, type Session, startSession} from './session.ts';

const SCHEMA = 'kagura.playtest';
interface End {tick: number; digest: string}
interface Playtest {directory: string; options: Pick<SessionOptions, 'seed' | 'width' | 'height' | 'initialState'>; script: string[]; end: End | null}

const messageOf = (error: unknown) => error instanceof Error ? error.message : String(error);
const isSize = (value: number | undefined) => value === undefined || (Number.isInteger(value) && value > 0 && value <= 8192);

function readPlaytest(file: string): Playtest {
  let data;
  try { data = JSON.parse(readFileSync(file, 'utf8')); }
  catch (error) { throw new Error(`cannot read the playtest ${file}: ${messageOf(error)}`); }
  const problem =
    data?.schema !== SCHEMA ? `"schema" must be "${SCHEMA}"` :
    data.version !== 1 ? `version ${data.version} is not supported` :
    typeof data.project !== 'string' ? '"project" must be a directory relative to this file' :
    !Array.isArray(data.script) || data.script.some((line: unknown) => typeof line !== 'string') ? '"script" must be an array of strings' :
    !Number.isInteger(data.seed ?? 1) ? '"seed" must be an integer' :
    !isSize(data.width) || !isSize(data.height) ? '"width" and "height" must be integers from 1 to 8192' :
    data.initial_state !== undefined && typeof data.initial_state !== 'string' ? '"initial_state" must be a string' :
    data.end !== undefined && (!Number.isInteger(data.end?.tick) || typeof data.end?.digest !== 'string') ? '"end" needs a tick and a digest' :
    null;
  if (problem) throw new Error(`${file}: ${problem}`);
  return {
    directory: resolve(dirname(file), data.project),
    options: {seed: data.seed ?? 1, width: data.width, height: data.height, initialState: data.initial_state},
    script: data.script,
    end: data.end ?? null,
  };
}

function writePlaytest(file: string, {directory, options, script, end}: Playtest) {
  if (existsSync(file)) {
    let schema = null;
    try { schema = JSON.parse(readFileSync(file, 'utf8'))?.schema; } catch { /* not a playtest */ }
    if (schema !== SCHEMA) throw new Error(`${file} exists and is not a playtest`);
  }
  mkdirSync(dirname(file), {recursive: true});
  writeFileSync(file, JSON.stringify({
    schema: SCHEMA,
    version: 1,
    project: relative(dirname(file), directory).split(sep).join('/') || '.',
    seed: options.seed,
    width: options.width,
    height: options.height,
    initial_state: options.initialState,
    script,
    end,
  }, null, 2) + '\n');
}

async function endOf(session: Session): Promise<End> {
  return {tick: await session.tick(), digest: await session.digest()};
}

/** Whether a fresh game ends where this one did after the same script. */
async function reproduces(session: Session, script: string[], end: End): Promise<boolean> {
  const again = await startSession(session.options);
  try {
    await again.act(script, REPLAY_LIMIT);
    const second = await endOf(again);
    return second.tick === end.tick && second.digest === end.digest;
  } finally { await again.close(); }
}

/** Save what a session did. Returns a sentence for the reader. */
export async function saveSession(session: Session, file: string): Promise<string> {
  const script = await session.history();
  if (!script.length) throw new Error('nothing has been played yet');
  const end = await endOf(session);
  const same = await reproduces(session, script, end);
  writePlaytest(file, {directory: session.options.directory, options: session.options, script, end});
  const checks = script.filter(line => /^\s*(expect|until)\b/.test(line)).length;
  return [
    `saved ${script.length} lines to ${file}, ending at tick ${end.tick}`,
    same ? 'a second run ended with the same frame and state'
      : 'warning: a second run ended differently, so the game uses something outside a playtest\'s control. kagura play --exact will fail',
    ...(checks ? [] : ['warning: it has no expect or until line, so it only checks that the script can be played']),
  ].join('\n');
}

/** Play a file from the start. Returns the report with the problem, if any. */
export async function playFile(file: string, {exact = false, build = true, signal, onProject, onSession}: {
  exact?: boolean; build?: boolean; signal?: AbortSignal;
  onProject?: (directory: string) => void; onSession?: (session: Session) => void;
} = {}): Promise<{session: Session; report: ActReport}> {
  const playtest = readPlaytest(file);
  onProject?.(playtest.directory);
  const project = await resolveGame(playtest.directory);
  const bundle = build ? await buildGame(project, {signal}) : findBundle(project);
  const session = await startSession({bundle, directory: project.directory, ...playtest.options});
  try {
    onSession?.(session);
    // What changed since the first tick is only worth reading when it stopped short.
    const played = await session.act(playtest.script, REPLAY_LIMIT);
    const report = played.ok ? {...played, changes: [], hidden_changes: 0} : played;
    if (exact && report.ok) {
      const end = await endOf(session);
      const message = !playtest.end ? 'the file has no "end" to compare with'
        : end.tick !== playtest.end.tick ? `ended at tick ${end.tick}, but was saved at tick ${playtest.end.tick}`
        : end.digest !== playtest.end.digest ? 'the final frame or state is not what was saved' : null;
      if (message) return {session, report: {...report, ok: false, problem: {line: 0, text: '', message}}};
    }
    return {session, report};
  } catch (error) { await session.close(); throw error; }
}
