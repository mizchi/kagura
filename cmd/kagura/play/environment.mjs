// The world a game sees during a playtest. Everything that would differ from
// one run to the next is replaced: time, randomness, the network, saved data.
import {readFileSync, realpathSync, statSync} from 'node:fs';
import {relative, isAbsolute, resolve, sep} from 'node:path';
import {fileURLToPath} from 'node:url';

const EPOCH = Date.UTC(2000, 0, 1);
const MAX_LOG_LINES = 100;
const MAX_LOG_LENGTH = 600;

const define = (name, value) =>
  Object.defineProperty(globalThis, name, {value, writable: true, configurable: true, enumerable: true});

/** Time stands still between ticks. Timers fire when it reaches them. */
export function installClock(onError) {
  let now = 0;
  let nextId = 1;
  // Ticks are counted from where the clock stood, so 60 of them make a second.
  let origin = 0, ticks = 0;
  const timers = new Map();
  const RealDate = Date;
  const schedule = (callback, delay, args, repeat) => {
    // At least 1 ms, so a timer that keeps setting itself again ends with the tick.
    const wait = Math.max(Number(delay) || 0, 1);
    timers.set(nextId, {at: now + wait, every: repeat ? wait : 0, callback, args});
    return nextId++;
  };
  const cancel = id => void timers.delete(id);
  performance.now = () => now;
  define('Date', new Proxy(RealDate, {
    construct: (target, args, self) => Reflect.construct(target, args.length ? args : [Math.floor(EPOCH + now)], self),
    apply: () => new RealDate(EPOCH + now).toString(),
    get: (target, key) => key === 'now' ? () => Math.floor(EPOCH + now) : Reflect.get(target, key),
  }));
  define('setTimeout', (callback, delay, ...args) => schedule(callback, delay, args, false));
  define('setInterval', (callback, delay, ...args) => schedule(callback, delay, args, true));
  define('setImmediate', (callback, ...args) => schedule(callback, 0, args, false));
  define('clearTimeout', cancel);
  define('clearInterval', cancel);
  define('clearImmediate', cancel);
  function advanceTo(time) {
    for (;;) {
      let due = null;
      // Map order is creation order, so equal times keep it.
      for (const [id, timer] of timers) if (timer.at <= time && (!due || timer.at < due.timer.at)) due = {id, timer};
      if (!due) break;
      now = Math.max(now, due.timer.at);
      if (due.timer.every) due.timer.at += due.timer.every;
      else timers.delete(due.id);
      try { due.timer.callback(...due.timer.args); } catch (error) { onError(error); }
    }
    now = time;
  }
  return {
    tick() { ticks += 1; advanceTo(origin + ticks * 1000 / 60); },
    /** For a game that waits before it starts. False when nothing is waiting. */
    skipToNextTimer() {
      if (!timers.size) return false;
      advanceTo(Math.max(now, Math.min(...[...timers.values()].map(timer => timer.at))));
      origin = now;
      return true;
    },
  };
}

export function installRandom(random) {
  Math.random = random;
  const fill = array => {
    const bytes = new Uint8Array(array.buffer, array.byteOffset, array.byteLength);
    for (let index = 0; index < bytes.length; index += 1) bytes[index] = Math.floor(random() * 256);
    return array;
  };
  // MoonBit seeds its hash tables from here, which decides how HashMap iterates.
  define('crypto', {
    getRandomValues: fill,
    randomUUID: () => Buffer.from(fill(new Uint8Array(16))).toString('hex')
      .replace(/^(.{8})(.{4}).(.{3}).(.{3})(.{12})$/, '$1-$2-4$3-8$4-$5'),
  });
}

/** Repeated lines are counted: a warning per frame must not drown the rest. */
export function installConsole() {
  let lines = [];
  let dropped = 0;
  const show = value => {
    if (typeof value === 'string') return value;
    if (value instanceof Error) return value.stack ?? String(value);
    try { return JSON.stringify(value) ?? String(value); } catch { return String(value); }
  };
  const write = level => (...values) => {
    const full = values.map(show).join(' ');
    const text = full.length > MAX_LOG_LENGTH ? full.slice(0, MAX_LOG_LENGTH) + '…' : full;
    const last = lines.find(line => line.level === level && line.text === text);
    if (last) last.count += 1;
    else if (lines.length < MAX_LOG_LINES) lines.push({level, text, count: 1});
    else dropped += 1;
  };
  for (const level of ['log', 'info', 'warn', 'error', 'debug']) console[level] = write(level);
  console.trace = write('debug');
  return {
    error: write('error'),
    take() {
      const result = lines.map(({level, text, count}) =>
        `${level === 'log' ? '' : level + ': '}${text}${count > 1 ? ` (x${count})` : ''}`);
      if (dropped) result.push(`… ${dropped} more lines`);
      lines = [];
      dropped = 0;
      return result;
    },
  };
}

export function installStorage() {
  for (const name of ['localStorage', 'sessionStorage']) {
    const items = new Map();
    define(name, {
      getItem: key => items.get(String(key)) ?? null,
      setItem: (key, value) => void items.set(String(key), String(value)),
      removeItem: key => void items.delete(String(key)),
      clear: () => items.clear(),
      key: index => [...items.keys()][index] ?? null,
      get length() { return items.size; },
    });
  }
}

const TYPES = {json: 'application/json', png: 'image/png', jpg: 'image/jpeg', svg: 'image/svg+xml',
  js: 'text/javascript', mjs: 'text/javascript', css: 'text/css', wasm: 'application/wasm', wav: 'audio/wav'};

/** A finished response: reading it takes no real time, so ticks stay in step. */
function fileResponse(url, status, bytes, type) {
  const text = () => new TextDecoder().decode(bytes);
  return {
    url, status, ok: status === 200, statusText: status === 200 ? 'OK' : 'Not Found', redirected: false, type: 'basic',
    headers: new Headers(type ? {'content-type': type} : {}),
    arrayBuffer: async () => bytes.slice().buffer,
    bytes: async () => bytes.slice(),
    text: async () => text(),
    json: async () => JSON.parse(text()),
    blob: async () => new Blob([bytes], {type}),
    clone: () => fileResponse(url, status, bytes, type),
  };
}

/**
 * The game's own files are served from its directory and, as Vite does, from `public` in it. Nothing else is.
 * Returns the same as a function, for games that cannot wait for a promise: the bytes, or null.
 */
export function installFiles(directory) {
  const root = realpathSync(directory);
  function find(base, asked) {
    try {
      const path = asked.startsWith('file:') ? fileURLToPath(asked) : decodeURIComponent(asked.replace(/[?#].*$/s, '')).replace(/^\/+/, '');
      const file = realpathSync(resolve(base, path));
      const inside = relative(root, file);
      return inside.startsWith('..' + sep) || inside === '..' || isAbsolute(inside) || !statSync(file).isFile() ? null : file;
    } catch { return null; }
  }
  const serve = asked => find(root, asked) ?? find(resolve(root, 'public'), asked);
  define('fetch', async (input, options) => {
    const asked = String(input?.url ?? input);
    if (/^data:/i.test(asked)) {
      const [, type, base64, body] = /^data:([^,;]*)[^,]*?(;base64)?,(.*)$/is.exec(asked) ?? [];
      return fileResponse(asked, 200, new Uint8Array(Buffer.from(base64 ? body : decodeURIComponent(body ?? ''), base64 ? 'base64' : 'utf8')), type);
    }
    if ((options?.method ?? 'GET').toUpperCase() !== 'GET' || (/^[a-z][a-z0-9+.-]*:|^\/\//i.test(asked) && !asked.startsWith('file:'))) {
      throw new TypeError(`A playtest has no network: ${asked}`);
    }
    const file = serve(asked);
    if (!file) return fileResponse(asked, 404, new Uint8Array(), '');
    return fileResponse(asked, 200, new Uint8Array(readFileSync(file)), TYPES[file.split('.').at(-1).toLowerCase()] ?? 'application/octet-stream');
  });
  return asked => {
    const file = serve(asked);
    return file ? new Uint8Array(readFileSync(file)) : null;
  };
}
