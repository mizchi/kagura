// The stdio half of the MCP server. What the messages mean is decided in
// cmd/playtest; this owns the pipes, the sessions and the files.
import {realpathSync} from 'node:fs';
import {createInterface} from 'node:readline';
import {basename, dirname, isAbsolute, join, relative, resolve, sep} from 'node:path';
import {compareGames, createMcpServer, mcpToolResult, receiveMcp, reportText} from '../../playtest/playtest.generated.js';
import {buildGame, resolveGame} from './build-game.mjs';
import {playFile, saveSession} from './playtest-file.mjs';
import {pictureNote, REPLAY_LIMIT, startSession} from './session.mjs';

const MAX_SESSIONS = 4;
const text = (...parts) => ({type: 'text', text: parts.filter(Boolean).join('\n')});
const picture = frame => ({type: 'image', data: Buffer.from(frame.png).toString('base64'), mimeType: 'image/png'});

/** Files come from the model, so they stay below the directory the server serves. */
function inside(base, path) {
  const file = resolve(base, path);
  let known = file;
  const rest = [];
  // The file, or the folders to it, may not exist yet.
  for (;;) {
    try { known = realpathSync(known); break; }
    catch { rest.unshift(basename(known)); known = dirname(known); }
  }
  const real = join(known, ...rest);
  const way = relative(realpathSync(base), real);
  if (way === '..' || way.startsWith('..' + sep) || isAbsolute(way)) throw new Error(`${path} is outside ${base}`);
  return real;
}

export function createTools({cwd, root}) {
  const sessions = new Map();
  let nextSession = 1;
  // Two builds at once can write the bundle a session is about to load.
  let building = Promise.resolve();
  function exclusively(work) {
    const result = building.then(work);
    building = result.catch(() => {});
    return result;
  }
  async function find(id) {
    const entry = sessions.get(id);
    if (!entry) throw new Error(`no session ${id}. ${sessions.size ? `Open: ${[...sessions.keys()].join(', ')}` : 'Call play_start'}`);
    return entry;
  }
  /** One session does one thing at a time, in the order it was asked. */
  async function on(id, signal, work) {
    const entry = await find(id);
    const result = entry.busy.then(async () => {
      signal.throwIfAborted();
      const stop = () => entry.session.stop('cancelled');
      signal.addEventListener('abort', stop);
      try { return await work(entry); }
      finally { signal.removeEventListener('abort', stop); }
    });
    entry.busy = result.catch(() => {});
    return result;
  }
  const logged = lines => lines.length ? 'log:\n' + lines.map(line => '  ' + line).join('\n') : '';

  const tools = {
    play_start: ({project, seed, width, height, initial_state: initialState}, signal) => exclusively(async () => {
      signal.throwIfAborted();
      if (sessions.size >= MAX_SESSIONS) {
        throw new Error(`${MAX_SESSIONS} sessions are open (${[...sessions.keys()].join(', ')}). End one with play_stop`);
      }
      const game = await resolveGame(project, {cwd, root});
      // An example named by itself may come from the checkout instead.
      if (!root || relative(root, game.directory).startsWith('..')) inside(cwd, game.directory);
      const bundle = await buildGame(game, {signal});
      const session = await startSession({bundle, directory: game.directory, seed, width, height, initialState});
      if (signal.aborted) { await session.close(); signal.throwIfAborted(); }
      const id = `s${nextSession++}`;
      sessions.set(id, {session, game, busy: Promise.resolve()});
      return [text(`session ${id}: ${game.name}, ${session.width}x${session.height}, seed ${session.options.seed}`,
        logged(session.log), await session.observe())];
    }),
    play_act: ({session: id, script, screenshot}, signal) => on(id, signal, async ({session}) => {
      const report = await session.act(script);
      const frame = screenshot ? await session.frame() : null;
      return Object.assign([text(reportText(JSON.stringify(report)), frame && pictureNote(frame)), ...(frame ? [picture(frame)] : [])],
        {failed: !report.ok});
    }),
    play_observe: ({session: id, source, path}, signal) => on(id, signal, async ({session}) =>
      [text(await session.observe(source, path))]),
    play_screenshot: ({session: id}, signal) => on(id, signal, async ({session}) => {
      const frame = await session.frame();
      return [text(`tick ${await session.tick()}, ${frame.width}x${frame.height}`, pictureNote(frame)), picture(frame)];
    }),
    play_reload: ({session: id}, signal) => on(id, signal, async entry => {
      const script = await entry.session.history();
      const before = {facts: await entry.session.facts(), png: (await entry.session.frame()).png};
      const next = await exclusively(async () =>
        startSession({...entry.session.options, bundle: await buildGame(entry.game, {signal})}));
      await entry.session.close();
      entry.session = next;
      if (!script.length) return [text('rebuilt, at the start', logged(next.log), await next.observe())];
      const report = {...await next.act(script, REPLAY_LIMIT), changes: [], hidden_changes: 0};
      const same = Buffer.compare(before.png, (await next.frame()).png) === 0;
      return Object.assign([text(
        `rebuilt and played ${script.length} lines again`, reportText(JSON.stringify(report)),
        `compared with before the rebuild, the frame ${same ? 'is the same' : 'differs'}`,
        compareGames(before.facts, await next.facts()),
      )], {failed: !report.ok});
    }),
    play_save: ({session: id, path}, signal) => on(id, signal, async ({session}) => {
      if (!path.endsWith('.json')) throw new Error('path must end in .json');
      return [text(await saveSession(session, inside(cwd, path)))];
    }),
    async play_run({path, exact}, signal) {
      const file = inside(cwd, path);
      let stop;
      const {session, report} = await exclusively(() => playFile(file, {exact, signal, onProject: directory => inside(cwd, directory), onSession(session) {
        stop = () => session.stop('cancelled');
        signal.addEventListener('abort', stop);
      }}));
      signal.removeEventListener('abort', stop);
      await session.close();
      return Object.assign([text(`${report.ok ? 'passed' : 'failed'}: ${path}`, reportText(JSON.stringify(report)))], {failed: !report.ok});
    },
    async play_stop({session: id}) {
      const {session} = await find(id);
      sessions.delete(id);
      await session.close();
      return [text(`ended ${id}`)];
    },
  };
  return {
    call: (name, values, signal) => tools[name](values, signal),
    close: () => Promise.all([...sessions.values()].map(({session}) => session.close())),
  };
}

/** Answer until the client closes the pipe. */
export async function serveMcp({root, version, cwd = process.cwd(), input = process.stdin, output = process.stdout}) {
  // Only messages may reach the client's end of stdout.
  console.log = console.info = console.debug = console.error;
  const server = createMcpServer(version);
  const tools = createTools({cwd: realpathSync(cwd), root});
  const running = new Map();
  const send = message => output.write(message + '\n');
  output.on('error', () => process.exit(0));
  async function call({id, modern, tool, arguments: values}) {
    const key = JSON.stringify(id);
    const abort = new AbortController();
    running.set(key, abort);
    let content, failed = false;
    try {
      content = await tools.call(tool, values, abort.signal);
      failed = content.failed === true;
    } catch (error) {
      content = [text(error.message)];
      failed = true;
    }
    running.delete(key);
    // A cancelled request gets no answer.
    if (!abort.signal.aborted) send(mcpToolResult(server, key, modern, JSON.stringify([...content]), failed));
  }
  const pending = new Set();
  for await (const line of createInterface({input, crlfDelay: Infinity})) {
    if (!line.trim()) continue;
    const reaction = JSON.parse(receiveMcp(server, line));
    if (reaction.do === 'reply') send(JSON.stringify(reaction.message));
    else if (reaction.do === 'cancel') running.get(JSON.stringify(reaction.id))?.abort();
    else if (reaction.do === 'call') {
      const work = call(reaction).finally(() => pending.delete(work));
      pending.add(work);
    }
  }
  await Promise.all(pending);
  await tools.close();
  return 0;
}
