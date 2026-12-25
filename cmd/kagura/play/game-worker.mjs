// One game, alone in a worker thread, stepped on request.
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {beginScript, createPlaytest, createRandom, describeGame, gameFacts, nextInput, recordCrash, scriptHistory, scriptReport,
  stopScript} from '../../playtest/playtest.generated.js';
import {createHeadlessRequest, installHeadlessViewport} from '../../../platform_web/host/kagura-headless-frame.js';
import {installClock, installConsole, installFiles, installRandom, installStorage} from './environment.mjs';

const START_LIMIT_MS = 10_000;

/** The error, and the lines of the game it came from. */
function describeError(error) {
  if (!(error instanceof Error)) return String(error);
  const stack = String(error.stack ?? '').split('\n');
  const first = stack.findIndex(line => /^\s+at /.test(line));
  const message = (first < 0 ? stack : stack.slice(0, first)).join('\n').trim() || `${error.name}: ${error.message}`;
  const frames = first < 0 ? [] : stack.slice(first)
    .filter(line => !/node:internal|game-worker\.mjs|at data:text/.test(line)).slice(0, 8);
  return [message, ...frames].join('\n');
}

export async function serveGame(port, options) {
  // Kept from before the game's world replaces them.
  const realNow = performance.now.bind(performance);
  const nextTurn = () => new Promise(resolve => realSetImmediate(resolve));
  const realSetImmediate = setImmediate, realSetTimeout = setTimeout;
  process.setSourceMapsEnabled(true);

  const log = installConsole();
  // A browser reports these and carries on.
  let uncaught = 0;
  const report = error => { uncaught += 1; log.error(describeError(error)); };
  process.on('unhandledRejection', report);
  process.on('uncaughtException', report);
  const clock = installClock(report);
  installRandom(createRandom(options.seed));
  installStorage();
  const readFile = installFiles(options.directory);
  installHeadlessViewport({width: options.width, height: options.height});
  globalThis.__kaguraHeadless = Object.assign(
    createHeadlessRequest({width: options.width, height: options.height, initialState: options.initialState}),
    // Games that cannot wait for a promise read `assets/` with this.
    {session: true, seed: options.seed, read_file: readFile});

  let playtest, session, crashed = null, stopRequest = null;

  async function start() {
    const deadline = realNow() + START_LIMIT_MS;
    try { await import(pathToFileURL(options.bundle).href); }
    catch (error) { throw new Error(`the game failed while starting:\n${describeError(error)}`); }
    // A game may load its files before it runs.
    for (let quiet = 0; !globalThis.__kaguraHeadlessSession;) {
      if (globalThis.__kaguraHeadlessError) throw new Error(globalThis.__kaguraHeadlessError);
      if (globalThis.__kaguraHeadlessFrame) {
        throw new Error('this game uses a Kagura version without playtest sessions. Update mizchi/kagura_engine and rebuild');
      }
      if (realNow() > deadline) throw new Error(`the game did not call @engine.run within ${START_LIMIT_MS / 1000} seconds`);
      await nextTurn();
      if (globalThis.__kaguraHeadlessSession) break;
      if (clock.skipToNextTimer()) { quiet = 0; continue; }
      quiet += 1;
      if (uncaught && quiet > 40) throw new Error('the game failed before it called @engine.run');
      if (quiet > 20) await new Promise(resolve => realSetTimeout(resolve, 5));
    }
    session = globalThis.__kaguraHeadlessSession;
    await nextTurn();
    const {width, height} = globalThis.__kaguraHeadlessViewport;
    playtest = createPlaytest(width, height);
    return {width, height, log: log.take()};
  }

  const publish = value => value === undefined ? '' : JSON.stringify(value);
  const sources = {
    tick: () => String(session.ticks()),
    viewport: () => {
      const {width, height} = globalThis.__kaguraHeadlessViewport;
      return JSON.stringify([width, height]);
    },
    ui: () => globalThis.__kaguraUISnapshot?.json ?? '',
    scene: () => globalThis.__kaguraScene3DSnapshot?.json ?? '',
    state: () => {
      const runtime = globalThis.kaguraSceneRuntime;
      if (runtime?.observe) return publish(runtime.observe().state);
      return publish((runtime?.snapshot ?? globalThis.kaguraGame?.snapshot)?.());
    },
    fields: () => publish(globalThis.kaguraSceneRuntime?.fieldEditor?.read()),
  };
  function read(name) {
    try { return sources[name]?.() ?? ''; }
    catch (error) {
      log.error(`reading ${name} failed: ${describeError(error)}`);
      return '';
    }
  }
  function edit(subject, field, value) {
    const editor = globalThis.kaguraSceneRuntime?.fieldEditor;
    if (!editor) return 'this game publishes no fields to set (engine/inspection register_fields)';
    // The editor contract only accepts edits to a paused game.
    editor.pause(true);
    try {
      const {revision, scope} = editor.read();
      editor.edit({subject, field, value}, {revision, scope});
      return '';
    } catch (error) { return error.message; }
    finally { editor.pause(false); }
  }

  async function act(lines, limit) {
    if (crashed) throw new Error(`the game is not running any more: ${crashed}`);
    stopRequest = null;
    const deadline = realNow() + limit * 1000;
    let running = true, stopped = false;
    const fail = message => { crashed = message.split('\n')[0]; recordCrash(playtest, message); };
    beginScript(playtest, lines, read);
    for (;;) {
      if (realNow() > deadline) stopRequest ??= `stopped after ${limit} seconds of real time`;
      if (stopRequest && !stopped) {
        stopped = true;
        stopScript(playtest, stopRequest);
      }
      const input = nextInput(playtest, read, edit);
      if (!input) break;
      if (!running) { fail('the game stopped its own loop, so no more ticks run'); break; }
      clock.tick();
      try { running = session.step(JSON.parse(input)); }
      catch (error) { fail(describeError(error)); break; }
      // Let the game's promises finish, and a request to stop come in.
      await nextTurn();
    }
    return {...JSON.parse(scriptReport(playtest, read)), log: log.take()};
  }

  function frame() {
    const picture = session.render();
    if (!picture) throw new Error(globalThis.__kaguraHeadlessError ?? 'the game drew no frame');
    return {png: picture.png, width: picture.width, height: picture.height,
      skippedCommands: picture.skipped_commands, drawnTriangles: picture.drawn_triangles};
  }

  /** What two runs of one script must agree on. */
  function digest() {
    const hash = createHash('sha256').update(frame().png);
    for (const name of ['ui', 'state', 'scene']) hash.update(`\0${name}\0${read(name)}`);
    return 'sha256:' + hash.digest('hex');
  }

  const operations = {
    start, act, frame, digest,
    observe: (source, path) => describeGame(read, source, path),
    history: () => scriptHistory(playtest),
    tick: () => session.ticks(),
    facts: () => gameFacts(read),
  };
  let queue = Promise.resolve();
  port.on('message', message => {
    if (message.stop) { stopRequest ??= message.stop; return; }
    queue = queue.then(async () => {
      try { port.postMessage({id: message.id, value: await operations[message.operation](...message.arguments)}); }
      catch (error) { port.postMessage({id: message.id, error: error.message, log: log.take()}); }
    });
  });
}
