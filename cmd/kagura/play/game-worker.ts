// One game, alone in a worker thread, stepped on request.
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import type {MessagePort} from 'node:worker_threads';
import {beginScript, createPlaytest, createRandom, describeGame, gameFacts, nextInput, recordCrash, scriptHistory, scriptReport,
  stopScript, type Playtest, type ScriptReport} from '../../playtest/playtest.generated.js';
import {createHeadlessRequest, installHeadlessViewport} from '../../../platform_web/host/kagura-headless-frame.js';
import {installClock, installConsole, installFiles, installRandom, installStorage} from './environment.ts';

const START_LIMIT_MS = 10_000;

export interface SessionOptions {
  bundle: string;
  directory: string;
  seed: number;
  width?: number;
  height?: number;
  initialState?: string;
  /** Saved data to begin with. */
  store?: Record<string, string>;
}

/** What `engine/headless_js.mbt` leaves on `globalThis` for a paused game. */
interface HeadlessSession {
  step(input: unknown): boolean;
  render(): {width: number; height: number; png: Uint8Array; skipped_commands: number; drawn_triangles: number} | undefined;
  ticks(): number;
}

/** What games and the engine publish for tools. All of it is optional. */
interface GameGlobals {
  __kaguraHeadless?: object;
  __kaguraHeadlessSession?: HeadlessSession;
  __kaguraHeadlessError?: string;
  __kaguraHeadlessFrame?: unknown;
  __kaguraHeadlessViewport?: {width: number; height: number};
  __kaguraUISnapshot?: {json: string};
  __kaguraScene3DSnapshot?: {json: string};
  kaguraGame?: {snapshot?(): unknown};
  kaguraSceneRuntime?: {
    observe?(): {state: unknown};
    snapshot?(): unknown;
    fieldEditor?: {
      pause(paused: boolean): void;
      read(): {revision: number; scope: string};
      edit(change: {subject: string; field: string; value: number}, seen: {revision: number; scope: string}): void;
    };
  };
}
const game = globalThis as unknown as GameGlobals;

export interface Picture {png: Uint8Array; width: number; height: number; skippedCommands: number; drawnTriangles: number}
/** A picture that a `shot` line asked for. */
export interface Shot extends Picture {file: string; tick: number}
export interface ActReport extends ScriptReport {log: string[]; shots: Shot[]}

/** What the thread outside can ask for. */
export interface Operations {
  start(): Promise<{width: number; height: number; log: string[]}>;
  act(lines: string[], limit: number): Promise<ActReport>;
  frame(): Picture;
  digest(): string;
  observe(source: string, path: string): string;
  history(): string[];
  tick(): number;
  facts(): string;
  saved(): Record<string, string>;
}
export interface Request {id: number; operation: keyof Operations; arguments: unknown[]}
export interface Reply {id: number; value?: unknown; error?: string; log?: string[]}

const messageOf = (error: unknown) => error instanceof Error ? error.message : String(error);

/** The error, and the lines of the game it came from. */
function describeError(error: unknown): string {
  if (!(error instanceof Error)) return String(error);
  const stack = String(error.stack ?? '').split('\n');
  const first = stack.findIndex(line => /^\s+at /.test(line));
  const message = (first < 0 ? stack : stack.slice(0, first)).join('\n').trim() || `${error.name}: ${error.message}`;
  const frames = first < 0 ? [] : stack.slice(first)
    .filter(line => !/node:internal|game-worker\.ts|at data:text/.test(line)).slice(0, 8);
  return [message, ...frames].join('\n');
}

export async function serveGame(port: MessagePort, options: SessionOptions) {
  // Kept from before the game's world replaces them.
  const realNow = performance.now.bind(performance);
  const nextTurn = () => new Promise<void>(resolve => realSetImmediate(resolve));
  const realSetImmediate = setImmediate, realSetTimeout = setTimeout;
  process.setSourceMapsEnabled(true);

  const log = installConsole();
  // A browser reports these and carries on.
  let uncaught = 0;
  const report = (error: unknown) => { uncaught += 1; log.error(describeError(error)); };
  process.on('unhandledRejection', report);
  process.on('uncaughtException', report);
  const clock = installClock(report);
  installRandom(createRandom(options.seed));
  const saved = installStorage(options.store);
  const readFile = installFiles(options.directory);
  // Plain JavaScript, and the types inferred from it miss what has no default.
  const size = {width: options.width, height: options.height};
  installHeadlessViewport(size as Parameters<typeof installHeadlessViewport>[0]);
  const request = {...size, initialState: options.initialState};
  game.__kaguraHeadless = Object.assign(
    createHeadlessRequest(request as Parameters<typeof createHeadlessRequest>[0]),
    // Games that cannot wait for a promise read `assets/` with this.
    {session: true, seed: options.seed, read_file: readFile});

  let playtest!: Playtest, session!: HeadlessSession;
  let crashed: string | null = null, stopRequest: string | null = null;

  async function start() {
    const deadline = realNow() + START_LIMIT_MS;
    try { await import(pathToFileURL(options.bundle).href); }
    catch (error) { throw new Error(`the game failed while starting:\n${describeError(error)}`); }
    // A game may load its files before it runs.
    for (let quiet = 0; !game.__kaguraHeadlessSession;) {
      if (game.__kaguraHeadlessError) throw new Error(game.__kaguraHeadlessError);
      if (game.__kaguraHeadlessFrame) {
        throw new Error('this game uses a Kagura version without playtest sessions. Update mizchi/kagura_engine and rebuild');
      }
      if (realNow() > deadline) throw new Error(`the game did not call @engine.run within ${START_LIMIT_MS / 1000} seconds`);
      await nextTurn();
      if (game.__kaguraHeadlessSession) break;
      if (clock.skipToNextTimer()) { quiet = 0; continue; }
      quiet += 1;
      if (uncaught && quiet > 40) throw new Error('the game failed before it called @engine.run');
      if (quiet > 20) await new Promise(resolve => realSetTimeout(resolve, 5));
    }
    session = game.__kaguraHeadlessSession;
    await nextTurn();
    const {width, height} = game.__kaguraHeadlessViewport!;
    playtest = createPlaytest(width, height);
    return {width, height, log: log.take()};
  }

  const publish = (value: unknown) => value === undefined ? '' : JSON.stringify(value);
  const sources: Record<string, (() => string) | undefined> = {
    tick: () => String(session.ticks()),
    viewport: () => {
      const {width, height} = game.__kaguraHeadlessViewport!;
      return JSON.stringify([width, height]);
    },
    ui: () => game.__kaguraUISnapshot?.json ?? '',
    scene: () => game.__kaguraScene3DSnapshot?.json ?? '',
    state: () => {
      const runtime = game.kaguraSceneRuntime;
      if (runtime?.observe) return publish(runtime.observe().state);
      return publish((runtime?.snapshot ?? game.kaguraGame?.snapshot)?.());
    },
    fields: () => publish(game.kaguraSceneRuntime?.fieldEditor?.read()),
    // Games on playkit say these too.
    passing: () => globalThis.playkit?.read?.('passing') ?? '',
    sounds: () => globalThis.playkit?.read?.('sounds') ?? '',
    problems: () => globalThis.playkit?.read?.('problems') ?? '',
    cutscene: () => globalThis.playkit?.read?.('cutscene') ?? '',
  };
  function read(name: string): string {
    try { return sources[name]?.() ?? ''; }
    catch (error) {
      log.error(`reading ${name} failed: ${describeError(error)}`);
      return '';
    }
  }
  function edit(subject: string, field: string, value: number): string {
    const editor = game.kaguraSceneRuntime?.fieldEditor;
    if (!editor) return 'this game publishes no fields to set (engine/inspection register_fields)';
    // The editor contract only accepts edits to a paused game.
    editor.pause(true);
    try {
      const {revision, scope} = editor.read();
      editor.edit({subject, field, value}, {revision, scope});
      return '';
    } catch (error) { return messageOf(error); }
    finally { editor.pause(false); }
  }

  async function act(lines: string[], limit: number): Promise<ActReport> {
    if (crashed) throw new Error(`the game is not running any more: ${crashed}`);
    stopRequest = null;
    const deadline = realNow() + limit * 1000;
    let running = true, stopped = false;
    const shots: Shot[] = [];
    const shoot = (file: string) => {
      try { shots.push({...frame(), file, tick: session.ticks()}); return ''; }
      catch (error) { return messageOf(error); }
    };
    const fail = (message: string) => { crashed = message.split('\n')[0]; recordCrash(playtest, message); };
    beginScript(playtest, lines, read);
    for (;;) {
      if (realNow() > deadline) stopRequest ??= `stopped after ${limit} seconds of real time`;
      if (stopRequest && !stopped) {
        stopped = true;
        stopScript(playtest, stopRequest);
      }
      const input = nextInput(playtest, read, edit, shoot);
      if (!input) break;
      if (!running) { fail('the game stopped its own loop, so no more ticks run'); break; }
      clock.tick();
      try { running = session.step(JSON.parse(input)); }
      catch (error) { fail(describeError(error)); break; }
      // Let the game's promises finish, and a request to stop come in.
      await nextTurn();
    }
    return {...JSON.parse(scriptReport(playtest, read)) as ScriptReport, log: log.take(), shots};
  }

  function frame(): Picture {
    const picture = session.render();
    if (!picture) throw new Error(game.__kaguraHeadlessError ?? 'the game drew no frame');
    return {png: picture.png, width: picture.width, height: picture.height,
      skippedCommands: picture.skipped_commands, drawnTriangles: picture.drawn_triangles};
  }

  /** What two runs of one script must agree on. */
  function digest() {
    const hash = createHash('sha256').update(frame().png);
    for (const name of ['ui', 'state', 'scene']) hash.update(`\0${name}\0${read(name)}`);
    return 'sha256:' + hash.digest('hex');
  }

  const operations: Operations = {
    start, act, frame, digest,
    saved,
    observe: (source, path) => describeGame(read, source, path),
    history: () => scriptHistory(playtest),
    tick: () => session.ticks(),
    facts: () => gameFacts(read),
  };
  let queue = Promise.resolve();
  port.on('message', (message: Request | {stop: string}) => {
    if ('stop' in message) { stopRequest ??= message.stop; return; }
    const {id, operation, arguments: values} = message;
    const answer = (reply: Reply) => port.postMessage(reply);
    queue = queue.then(async () => {
      try { answer({id, value: await (operations[operation] as (...values: unknown[]) => unknown)(...values)}); }
      catch (error) { answer({id, error: messageOf(error), log: log.take()}); }
    });
  });
}
