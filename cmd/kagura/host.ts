// Filesystem/process boundary shared by the Node entry and installed executable.
import {constants as fsConstants, copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, rmdirSync, writeFileSync} from 'node:fs';
import {basename, dirname, isAbsolute, join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {readFactoryKit} from './factory-kit.ts';
import {runProcess} from './process.ts';
import {captureWeb, profileWeb} from './browser.ts';
import {playGame} from './play.ts';
import type {ParseReply} from './cli.generated.js';
import {analyzeScene3d} from '../inspect3d/inspect3d.generated.js';

/** File contents by their path in the project. */
export type ProjectFiles = Record<string, string | Buffer>;

export interface HostOptions {
  /** What `kagura new` writes. */
  files?: ProjectFiles;
  runtime?: ProjectFiles;
  /** Models and motions of `--3d`. */
  assets?: ProjectFiles;
  /** The Kagura checkout that this CLI was started from, if any. */
  checkoutRoot?: string;
}

export function createWebProject(destination: string, files: ProjectFiles, runtime: ProjectFiles): string {
  const output = resolve(destination);
  const entries = Object.entries({...files, ...runtime});
  for (const [name, content] of entries) {
    if ((typeof content !== 'string' && !Buffer.isBuffer(content)) || isAbsolute(name) || name.includes('\\') ||
        name.split('/').some(part => !part || part === '..' || part === '.')) {
      throw new Error(`Invalid template path: ${name}`);
    }
  }
  if (existsSync(output) && readdirSync(output).length) throw new Error(`Directory is not empty: ${output}`);
  mkdirSync(dirname(output), {recursive: true});
  const staging = mkdtempSync(join(dirname(output), '.kagura-new-'));
  try {
    for (const [name, content] of entries) {
      const file = join(staging, name);
      mkdirSync(dirname(file), {recursive: true});
      writeFileSync(file, content, {flag: 'wx'});
    }
    if (existsSync(output)) {
      // Keep the directory inode: replacing it breaks a caller whose cwd is here.
      if (readdirSync(output).length) throw new Error(`Directory is not empty: ${output}`);
      const written: string[] = [], createdDirectories: string[] = [];
      function prepareDirectory(directory: string) {
        if (existsSync(directory)) return;
        prepareDirectory(dirname(directory));
        mkdirSync(directory);
        createdDirectories.push(directory);
      }
      try {
        for (const [name] of entries) {
          const file = join(output, name);
          prepareDirectory(dirname(file));
          copyFileSync(join(staging, name), file, fsConstants.COPYFILE_EXCL);
          written.push(file);
        }
      } catch (error) {
        for (const file of written.reverse()) rmSync(file, {force: true});
        for (const directory of createdDirectories.reverse()) {
          try { rmdirSync(directory); } catch { /* Preserve concurrently added files. */ }
        }
        throw error;
      }
    } else {
      renameSync(staging, output);
    }
  } finally { rmSync(staging, {recursive: true, force: true}); }
  return output;
}

/** A module of a checkout, which an installed CLI does not carry. */
function importFrom<Module>(root: string, path: string): Promise<Module> {
  return import(pathToFileURL(join(root, path)).href);
}

function scaffoldProject(selector: string | null): string | null {
  let directory = resolve(selector ?? process.cwd());
  do {
    const marker = join(directory, 'kagura.json');
    if (existsSync(marker)) {
      const config = JSON.parse(readFileSync(marker, 'utf8'));
      if (config.schemaVersion !== 1 || config.template !== 'web') throw new Error(`Unsupported kagura.json: ${marker}`);
      return directory;
    }
    if (selector) return null;
    const parent = dirname(directory);
    if (parent === directory) return null;
    directory = parent;
  } while (true);
}

/** Do what the command line asked for. Returns the exit code. */
export async function executeRequest(request: ParseReply, {files = {}, runtime = {}, assets = {}, checkoutRoot}: HostOptions = {}): Promise<number> {
  if (Number(process.versions.node.split('.')[0]) < 24) throw new Error('Node.js 24 or later is required.');
  if (!request.ok) {
    console.error(`kagura: ${request.error}\nRun kagura --help for usage.`);
    return 2;
  }
  if (request.command === 'new') {
    const factory = 'factory' in request ? request.factory : null;
    const link = 'link' in request ? request.link : null;
    if (factory) {
      const pkg = JSON.parse(String(files['package.json']));
      if (factory !== 'guard') {
        files = {...files, ...readFactoryKit(factory, pkg.name)};
      }
      const projectPackage = JSON.parse(String(files['package.json']));
      projectPackage.scripts = {...projectPackage.scripts, factory: 'node factory/run.mjs'};
      files['package.json'] = JSON.stringify(projectPackage, null, 2) + '\n';
      files['.gitignore'] = (files['.gitignore'] ?? '') + '\n.factory-runs/\n';
    }
    if (link) {
      const {linkedWorkspace} = await importFrom<typeof import('../../scripts/link-project.ts')>(resolve(link), 'scripts/link-project.ts');
      files = {...files, 'moon.work': linkedWorkspace(String(files['moon.mod']))};
    }
    const output = createWebProject(request.directory, files, {...runtime, ...assets});
    const next = factory ? ['pnpm install', 'pnpm factory', 'kagura dev']
      : 'starter' in request ? ['pnpm install', 'kagura dev']
      : ['pnpm install', 'cat AGENTS.md', 'kagura play', 'kagura dev'];
    console.log(`Created ${output}\n\nNext: cd ${JSON.stringify(output)}\n${next.map(step => `      ${step}`).join('\n')}`);
    return 0;
  }
  if (request.command === 'scene3d') {
    // The analysis is MoonBit (cmd/inspect3d); the host only reads the file.
    const reply = JSON.parse(analyzeScene3d(JSON.stringify(request), readFileSync(resolve(request.snapshot), 'utf8')));
    if (!reply.ok) throw new Error(`${request.snapshot}: ${reply.error}`);
    console.log(request.json ? JSON.stringify(reply.value, null, 2) : reply.text);
    return reply.exitCode;
  }
  if (request.command === 'capture') {
    await captureWeb(request);
    return 0;
  }
  if (request.command === 'profile') {
    await profileWeb({...request, outDir: request.output ?? undefined});
    return 0;
  }
  if (request.command === 'play') {
    let project = scaffoldProject(request.project);
    if (!project && request.project && existsSync(join(resolve(request.project), 'moon.mod'))) project = resolve(request.project);
    const root = process.env.KAGURA_ROOT ?? checkoutRoot;
    if (!project && request.project && root && existsSync(join(root, 'scripts/web-project.mjs'))) {
      const {resolveWebProject} = await importFrom<typeof import('../../scripts/web-project.mjs')>(root, 'scripts/web-project.mjs');
      project = resolveWebProject(request.project).directory;
    }
    if (!project && !request.url) throw new Error('No Kagura project found. Run it in a project made by kagura new --web, or name one.');
    return playGame(project, request);
  }
  if (request.command === 'help') throw new Error('Help is printed by the command itself');
  const outDir = request.command === 'build' && request.outDir != null ? resolve(request.outDir) : undefined;
  const isServer = request.command === 'dev' || request.command === 'studio';
  const port = (isServer ? request.port : null) ?? (process.env.PORT == null ? (request.command === 'studio' ? 5190 : 8080) : Number(process.env.PORT));
  if (isServer && (!Number.isInteger(port) || port < 1 || port > 65535)) throw new Error('PORT must be an integer from 1 to 65535');
  const project = request.command === 'studio' ? null : scaffoldProject(request.project);
  if (project) {
    if (!existsSync(join(project, 'node_modules/vite/bin/vite.js'))) throw new Error(`Run pnpm install in ${project} first.`);
    const args = request.command === 'dev'
      ? ['run', 'dev', '--port', String(port), '--host', request.host]
      : ['run', 'build', ...(outDir ? ['--outDir', outDir] : [])];
    return runProcess(process.platform === 'win32' ? 'pnpm.cmd' : 'pnpm', args, {cwd: project});
  }
  const root = process.env.KAGURA_ROOT ?? checkoutRoot;
  if (!root || !existsSync(join(root, 'scripts/dev-server.mjs'))) {
    throw new Error('No Kagura project found. Use kagura new --web or --3d. For checkout examples or Studio, set KAGURA_ROOT to the Kagura checkout.');
  }
  if (request.command === 'studio') {
    return runProcess(process.execPath, [join(root, 'editor/studio/scripts/dev.mjs')], {
      cwd: join(root, 'editor/studio'), env: {...process.env, PORT: String(port), HOST: request.host},
    });
  }
  const {resolveWebProject} = await importFrom<typeof import('../../scripts/web-project.mjs')>(root, 'scripts/web-project.mjs');
  const example = resolveWebProject(request.project);
  if (request.command === 'dev') {
    return runProcess(process.execPath, [join(root, 'scripts/dev-server.mjs'), example.directory], {
      cwd: root, env: {...process.env, PORT: String(port), HOST: request.host},
    });
  }
  const {buildGame} = await importFrom<typeof import('../../scripts/build-game.mjs')>(root, 'scripts/build-game.mjs');
  const output = buildGame({project: example, ...(outDir ? {outDir} : {})});
  console.log(`Built ${example.name}: ${output}`);
  return 0;
}
