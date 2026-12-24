import {test, expect} from '@playwright/test';
import {spawn, spawnSync, type ChildProcess} from 'node:child_process';
import {mkdtempSync, mkdirSync, readFileSync, writeFileSync, existsSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve, extname} from 'node:path';
import {createServer, type Server} from 'node:http';
import type {AddressInfo} from 'node:net';
import {PNG} from 'pngjs';

const root = resolve(import.meta.dirname, '../../..');

test('moon-installed CLI creates, develops, reloads and builds a standalone Web project', async ({page}) => {
  const temporary = mkdtempSync(join(tmpdir(), 'kagura-installed-'));
  const bin = join(temporary, 'bin');
  const project = join(temporary, 'my-game');
  const executable = join(bin, process.platform === 'win32' ? 'kagura.exe' : 'kagura');
  const env = {...process.env, KAGURA_ROOT: join(temporary, 'no-checkout')};
  let dev: ChildProcess | undefined, devDone: Promise<number | null> | undefined, staticServer: Server | undefined;
  const run = (command: string, args: string[], cwd: string) => {
    const result = spawnSync(command, args, {cwd, env, encoding: 'utf8'});
    expect(result.status, result.stdout + result.stderr).toBe(0);
    return result;
  };
  try {
    const releaseVersion = process.env.KAGURA_CLI_RELEASE_VERSION;
    const installSource = releaseVersion ? `mizchi/kagura/cmd/kagura@${releaseVersion}`
      : process.env.KAGURA_CLI_INSTALL_SOURCE ?? './cmd/kagura';
    run('moon', ['install', installSource, '--bin', bin], root);
    expect(run(executable, ['--help'], temporary).stdout).toContain('kagura new');
    mkdirSync(project);
    // Development CI uses current sources. Release verification resolves only
    // published dependencies, with no workspace or local path overrides.
    run(executable, ['new', '--web', ...(releaseVersion ? [] : ['--link', root])], project);
    expect(existsSync(join(project, 'moon.work'))).toBe(!releaseVersion);
    expect(readFileSync(join(project, 'moon.mod'), 'utf8')).not.toContain(root);
    expect(spawnSync(executable, ['new', '--web'], {cwd: project, env}).status).not.toBe(0);

    // The 3D starter carries its models through the installed executable.
    const starter = join(temporary, 'my-3d-game');
    run(executable, ['new', starter, '--3d', ...(releaseVersion ? [] : ['--link', root])], temporary);
    expect(readFileSync(join(starter, 'public/assets/characters/motions.glb'))
      .equals(readFileSync(join(root, 'examples/demos-3d/character_starter/assets/characters/motions.glb')))).toBe(true);
    run(process.execPath, [join(root, 'scripts/prepare-moon-deps.mjs'), starter], starter);
    run('moon', ['check', '.', '--target', 'js', '--deny-warn'], starter);
    run('moon', ['test', '.', '--target', 'js'], starter);

    run('pnpm', ['install'], project);
    run(process.execPath, [join(root, 'scripts/prepare-moon-deps.mjs'), project], project);
    run(process.execPath, [join(root, 'node_modules/typescript/bin/tsc'), '-p', project], project);
    run('moon', ['check', '.', '--target', 'js', '--deny-warn'], project);
    run('moon', ['test', '.', '--target', 'js'], project);
    const script = ['shot title.png', 'click start', 'hold right 30', 'shot play.png',
      'until screen contains もう一度 within 3000', 'expect ui retry exists', 'shot result.png'];
    const played = run(executable, ['play', ...script], project).stdout;
    expect(played).toMatch(/^ok, now at tick \d+\n[^]*retry: new[^]*sounds: +Start[^]*title\.png, tick 1\n[^]*play\.png[^]*result\.png/);
    expect(played).not.toContain('problems on the screen');
    expect(run(executable, ['play', '--initial-state', 'last'], project).stdout).toContain('"taken":7');
    const inBrowser = run(executable, ['play', '--browser', ...script], project).stdout;
    expect(inBrowser).toBe(played); // The same steps give the same game with and without a GPU.

    const reserve = createServer();
    await new Promise<void>(resolve => reserve.listen(0, '127.0.0.1', resolve));
    const {port} = reserve.address() as AddressInfo;
    await new Promise(resolve => reserve.close(resolve));
    let log = '';
    const watching = spawn(executable, ['dev', '--port', String(port)], {cwd: project, env, stdio: ['ignore', 'pipe', 'pipe']});
    dev = watching;
    watching.stdout.on('data', chunk => { log += chunk; });
    watching.stderr.on('data', chunk => { log += chunk; });
    devDone = new Promise(resolve => watching.on('close', code => resolve(code)));
    const url = `http://127.0.0.1:${port}/`;
    await expect.poll(async () => {
      if (watching.exitCode != null) throw new Error(log);
      try { return (await fetch(url)).status; } catch { return 0; }
    }, {timeout: 90_000}).toBe(200);
    const errors: string[] = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(url);
    await expect.poll(() => page.evaluate(() => typeof globalThis.__kaguraWebRuntime?.frameProfile?.renderCommandsMs), {timeout: 30_000}).toBe('number');
    expect(errors).toEqual([]);
    await page.keyboard.press('Enter', {delay: 100});
    await expect.poll(() => page.evaluate(() => globalThis.playkit!.spots().length)).toBe(0);
    const before = await page.locator('#app').screenshot();
    await page.keyboard.down('ArrowRight');
    await expect.poll(async () => (await page.locator('#app').screenshot()).equals(before)).toBe(false);
    await page.keyboard.up('ArrowRight');
    const source = join(project, 'main.mbt');
    const original = readFileSync(source, 'utf8');
    writeFileSync(source, original + '\nfn broken { unknown_function() }\n');
    await expect(page.locator('vite-error-overlay')).toBeVisible({timeout: 30_000});
    const reloaded = page.waitForEvent('load', {timeout: 30_000});
    writeFileSync(source, original.replace('0x1b2433', '0x332433'));
    await reloaded.catch(error => { throw new Error(`${error.message}\n${log}`); });
    await expect.poll(() => page.evaluate(() => typeof globalThis.__kaguraWebRuntime?.frameProfile?.renderCommandsMs)).toBe('number');
    await page.screenshot({path: test.info().outputPath('scaffold-dev.png')});
    watching.kill('SIGTERM');
    await expect.poll(() => watching.exitCode).not.toBeNull();
    expect(await devDone).toBe(143);
    dev = undefined;

    run(executable, ['build'], project);
    const dist = join(project, 'dist');
    expect(existsSync(join(dist, 'index.html'))).toBe(true);
    const files = staticServer = createServer((req, res) => {
      try {
        const pathname = req.url!.split('?')[0].replace(/^\/game\//, '/').replace(/\/$/, '/index.html');
        const file = join(dist, pathname);
        const types: Record<string, string> = {'.html': 'text/html', '.js': 'text/javascript'};
        res.setHeader('Content-Type', types[extname(file)] ?? 'application/octet-stream');
        res.end(readFileSync(file));
      } catch { res.writeHead(404).end(); }
    });
    await new Promise<void>(resolve => files.listen(0, '127.0.0.1', resolve));
    const {port: filesPort} = files.address() as AddressInfo;
    await page.goto(`http://127.0.0.1:${filesPort}/game/`);
    await expect.poll(() => page.evaluate(() => typeof globalThis.__kaguraWebRuntime?.frameProfile?.renderCommandsMs)).toBe('number');
    expect(errors).toEqual([]);
    await page.screenshot({path: test.info().outputPath('scaffold-build.png')});

    // The installed executable must use only its bundled host and the caller's
    // optional Playwright dependency; KAGURA_ROOT deliberately points nowhere.
    const playwrightVersion = JSON.parse(readFileSync(join(root, 'node_modules/@playwright/test/package.json'), 'utf8')).version;
    run('pnpm', ['add', '-D', `@playwright/test@${playwrightVersion}`], project);
    const runBrowserTool = (command: string, args: string[]) => new Promise<string>((resolve, reject) => {
      const child = spawn(command, args, {cwd:project,env,stdio:['ignore','pipe','pipe']});
      let output = '';
      child.stdout.on('data', chunk => { output += chunk; });
      child.stderr.on('data', chunk => { output += chunk; });
      const timer = setTimeout(() => { child.kill('SIGTERM'); reject(new Error(output || 'Browser tool timed out')); }, 60000);
      child.on('error', error => { clearTimeout(timer); reject(error); });
      child.on('close', code => { clearTimeout(timer); code === 0 ? resolve(output) : reject(new Error(output)); });
    });
    const gameUrl = `http://127.0.0.1:${filesPort}/game/`;
    await page.setViewportSize({width:390,height:844});
    await page.goto(gameUrl);
    await page.waitForFunction(() => (globalThis.__kaguraPresentation?.captureTarget().renderedFrames ?? 0) > 0);
    const selector = await page.evaluate(() => globalThis.__kaguraPresentation!.captureTarget().selector);
    // An element with a fractional origin can cover an extra physical pixel.
    const surface = PNG.sync.read(await page.locator(selector).screenshot());
    for (const {label, command, prefix} of [
      {label: 'installed', command: executable, prefix: []},
      {label: 'node', command: process.execPath, prefix: [join(root,'cmd/kagura/main.ts')]},
    ]) {
      const png = join(project, `${label}.png`);
      await runBrowserTool(command, [...prefix, 'capture', gameUrl, '--output', png, '--width', '390', '--height', '844']);
      const captured = PNG.sync.read(readFileSync(png));
      expect([captured.width, captured.height]).toEqual([surface.width,surface.height]);
      expect(captured.height).toBeLessThan(300); // The page around the game is excluded.
      const colors = new Set();
      for (let i = 0; i < captured.data.length; i += 4) colors.add(captured.data.readUInt32BE(i));
      expect(colors.size).toBeGreaterThan(2);
      const reportDir = join(project, `${label}-profile`);
      await runBrowserTool(command, [...prefix, 'profile', gameUrl, '--out-dir', reportDir, '--samples', '6', '--target-fps', '120', '--profile-ms', '100', '--warmup-ms', '0']);
      const summary = JSON.parse(readFileSync(join(reportDir, 'summary.json'), 'utf8'));
      expect(summary.frameLoad.targetFps).toBe(120);
      expect(summary.frameLoad.skippedSubmissions).toBe(summary.renderedFrames - 6);
      expect(summary.sampleCount).toBe(6);
      expect(summary.renderedFrames).toBeGreaterThanOrEqual(6);
      expect(summary.cpuMsPerFrame.TaskDuration).toBeGreaterThanOrEqual(0);
      expect(summary.timings.rafMs.mean).toBeGreaterThan(0);
      expect(summary.errors).toEqual([]);
      expect(JSON.parse(readFileSync(join(reportDir,'samples.json'),'utf8'))).toHaveLength(6);
      expect(JSON.parse(readFileSync(join(reportDir,'profile.cpuprofile'),'utf8')).nodes.length).toBeGreaterThan(0);
    }
  } finally {
    if (dev) {
      dev.kill('SIGTERM');
      await Promise.race([devDone, new Promise(resolve => setTimeout(resolve, 10_000))]);
    }
    staticServer?.closeAllConnections();
    staticServer?.close();
    rmSync(temporary, {recursive: true, force: true});
  }
});
