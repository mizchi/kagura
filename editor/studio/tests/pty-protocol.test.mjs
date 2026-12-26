import { test } from 'node:test';
import assert from 'node:assert/strict';
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { WebSocket } from 'ws';
import { attachStudioSidecar } from '../sidecar.mjs';
import { openShell } from '../terminal/pty.mjs';
import { encodePtyBytes, isPtyControl } from '../terminal/protocol.mjs';

test('pty output is always a binary buffer, never a JSON text frame', () => {
  const bytes = encodePtyBytes('kagura % ');
  assert.equal(Buffer.isBuffer(bytes), true);
  assert.equal(bytes.toString('utf8'), 'kagura % ');
  assert.equal(isPtyControl({ type: 'hello', version: 1, cols: 80, rows: 24 }), true);
  assert.equal(isPtyControl({ type: 'resize', cols: 40, rows: 12 }), true);
  assert.equal(isPtyControl('kagura % '), false);
});

test('studio pty websocket accepts gespenst.v1 and replies with binary PTY bytes', { timeout: 8000 }, async () => {
  const server = createServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const stop = attachStudioSidecar(server, { cwd: process.cwd() });
  const { port } = server.address();
  const ws = new WebSocket(`ws://127.0.0.1:${port}/studio-pty`, 'gespenst.v1');
  ws.binaryType = 'arraybuffer';
  try {
    await new Promise((resolve, reject) => {
      ws.once('open', resolve);
      ws.once('error', reject);
      setTimeout(() => reject(Error('PTY websocket did not open')), 3000);
    });
    assert.equal(ws.protocol, 'gespenst.v1');
    const first = new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(Error('No PTY output')), 4000);
      ws.on('message', (data, isBinary) => {
        if (!isBinary && typeof data === 'string') {
          clearTimeout(timer);
          reject(Error('PTY sent a text frame: ' + data.slice(0, 80)));
          return;
        }
        clearTimeout(timer);
        resolve(Buffer.from(data));
      });
    });
    ws.send(JSON.stringify({ type: 'hello', version: 1, cols: 80, rows: 24 }));
    const output = await first;
    assert.ok(output.byteLength > 0, 'expected shell output');
  } finally {
    ws.close();
    stop();
    await new Promise((resolve) => server.close(resolve));
  }
});

test('a shell that ignores the hang-up is ended all the same', { timeout: 8000, skip: process.platform === 'win32' }, async (t) => {
  const directory = mkdtempSync(join(tmpdir(), 'kagura-shell-'));
  const usual = process.env.SHELL;
  t.after(() => {
    if (usual === undefined) delete process.env.SHELL;
    else process.env.SHELL = usual;
    rmSync(directory, { recursive: true, force: true });
  });
  process.env.SHELL = join(directory, 'stubborn');
  writeFileSync(process.env.SHELL, "#!/bin/sh\ntrap '' HUP\necho \"pid=$$.\"\nwhile read -r line; do :; done\n");
  chmodSync(process.env.SHELL, 0o755);
  const shell = await openShell({ cwd: directory });
  t.after(() => shell.kill());
  const pid = await new Promise((resolve) => {
    let output = '';
    shell.onData((data) => {
      const found = /pid=(\d+)\./.exec(output += data);
      if (found) resolve(Number(found[1]));
    });
  });
  shell.kill();
  const running = () => {
    try { return process.kill(pid, 0); } catch { return false; }
  };
  // Should this fail, neither the shell nor the wait may keep the tests from ending.
  t.after(() => { if (running()) process.kill(pid, 'SIGKILL'); });
  while (running() && !t.signal.aborted) await new Promise((resolve) => setTimeout(resolve, 20));
});

test('a shell that opens after its page has left is closed', { timeout: 8000 }, async (t) => {
  const server = createServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  let opening, killed;
  const asked = new Promise((resolve) => { opening = resolve; });
  const closed = new Promise((resolve) => { killed = resolve; });
  const stop = attachStudioSidecar(server, {
    open: () => new Promise((ready) => opening(() => ready({ onData() {}, write() {}, resize() {}, kill: killed }))),
  });
  const ws = new WebSocket(`ws://127.0.0.1:${server.address().port}/studio-pty`, 'gespenst.v1');
  // Also when the test runs out of time, which a `finally` would not notice.
  t.after(() => {
    ws.terminate();
    stop();
    return new Promise((resolve) => server.close(resolve));
  });
  const open = new Promise((resolve) => ws.once('open', resolve));
  const [finish] = await Promise.all([asked, open]);
  const left = new Promise((resolve) => ws.once('close', resolve));
  ws.close();
  await left;
  finish();
  await closed;
});
