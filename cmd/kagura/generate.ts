import {gzipSync} from 'node:zlib';
import {existsSync, readFileSync, readdirSync, writeFileSync} from 'node:fs';
import {resolve, join} from 'node:path';
import {type BuildOptions, buildSync} from 'esbuild';
import {readModuleManifest} from '../../scripts/moon-mod-manifest.ts';
import {WEB_RUNTIME_FILES} from '../../scripts/web-runtime-assets.ts';

const directory = import.meta.dirname;
/** The 3D starter is an example of this repository; its files become the template. */
const starter = resolve(directory, '../../examples/demos-3d/character_starter');
const STARTER_SOURCES = ['main.mbt', 'game.mbt', 'game_wbtest.mbt', 'lesson.mbt', 'lesson_wbtest.mbt', 'view.mbt', 'load.mbt', 'moon.mod', 'moon.pkg',
  'playtests/knock-down.json', 'playtests/lesson.json'];

/** Models and motions of the 3D starter, by their path in the new project. */
export function starterAssets(): Record<string, Buffer> {
  return Object.fromEntries(['characters', 'sounds'].flatMap(folder => readdirSync(join(starter, 'assets', folder)).sort()
    .map(name => [`public/assets/${folder}/${name}`, readFileSync(join(starter, 'assets', folder, name))])));
}

function compress(source: string | Buffer) {
  const compressed = gzipSync(source, {level: 9});
  // RFC 1952: OS = 255 (unknown) keeps generated sources identical on macOS and Linux.
  compressed[9] = 255;
  return compressed.toString('base64');
}

function templateEntry([path, content]: [path: string, content: string]) {
  const pair = `${JSON.stringify(path)}, ${JSON.stringify(content)}`;
  const line = `  (${pair}),`;
  return line.length <= 80 ? line : `  (\n    ${pair},\n  ),`;
}

function stringBinding(name: string, value: string) {
  const chunks = [];
  for (let offset = 0; offset < value.length; offset += 4096) chunks.push(JSON.stringify(value.slice(offset, offset + 4096)));
  return `let ${name} : String = ${chunks.join(' +\n  ')}\n`;
}

export function runtimeFiles(): Record<string, string> {
  return Object.fromEntries([
    ...WEB_RUNTIME_FILES.map(name => [`runtime/${name}`, readFileSync(resolve(directory, '../../assets/web', name), 'utf8')]),
    ['runtime/NOTICE', 'Kagura browser runtime\nhttps://github.com/mizchi/kagura\nSPDX-License-Identifier: Apache-2.0\nhttps://www.apache.org/licenses/LICENSE-2.0\n'],
  ]);
}
/** One self-contained module. Playwright is optional and resolved by the caller. */
function bundle(input: Pick<BuildOptions, 'stdin' | 'entryPoints'>): string {
  return buildSync({...input, absWorkingDir: resolve(directory, '../..'), bundle: true, platform: 'node', target: 'node24',
    format: 'esm', write: false, minify: true, legalComments: 'none', charset: 'utf8'}).outputFiles![0].text;
}

export function generatedSources(): Record<string, string> {
  function table(kit: string) {
    const templates = resolve(directory, 'templates', kit);
    const names = readdirSync(templates, {recursive: true, encoding: 'utf8'}).map(name => name.replaceAll('\\', '/'));
    const entries = names.filter(name => name.endsWith('.template')).sort()
      .map((name): [string, string] => [name.slice(0, -9), readFileSync(join(templates, name), 'utf8')]);
    if (kit === 'starter') entries.push(...STARTER_SOURCES.map((name): [string, string] => [name, readFileSync(join(starter, name), 'utf8')
      .replaceAll('mizchi/character_starter', 'username/__PROJECT_NAME__')
      .replaceAll('Character Starter', '__PROJECT_NAME__')]));
    if (kit === 'guard') entries.push(['factory/prepare-moon-deps.ts', readFileSync(resolve(directory, '../../scripts/prepare-moon-deps.ts'), 'utf8')]);
    return '///|\nlet ' + kit + '_template_files : Array[(String, String)] = [\n' +
      entries.map(templateEntry).join('\n') + '\n]\n';
  }
  const entry = `
import {executeRequest} from './host.ts';
import {resolve, dirname} from 'node:path';
import {gunzipSync} from 'node:zlib';
const unpack = text => gunzipSync(Buffer.from(text, 'base64'));
const payload = JSON.parse(process.argv[1]);
try {
  process.exitCode = await executeRequest(payload.request, {
    files: payload.files,
    runtime: payload.request.command === 'new' ? JSON.parse(unpack(payload.extra)) : {},
    assets: Object.fromEntries(Object.entries(JSON.parse(process.argv.slice(3).join('') || '{}')).map(([name, text]) => [name, unpack(text)])),
    checkoutRoot: resolve(dirname(process.argv[2]), '../..'),
    version: ${JSON.stringify(readModuleManifest(resolve(directory, '../..')).version)},
    loadPlay: () => import('data:text/javascript;base64,' + unpack(payload.extra).toString('base64')),
  });
} catch (error) { console.error('kagura: ' + error.message); process.exitCode = error.exitCode ?? 1; }
`;
  // Each of these is one process argument, which Linux limits to 128 KiB. So they
  // are compressed, and a command brings only the part it needs as `extra`.
  const installed = bundle({stdin: {contents: entry, resolveDir: directory, sourcefile: 'installed-host.ts'}});
  const host = `import {gunzipSync} from 'node:zlib';\nawait import('data:text/javascript;base64,' + gunzipSync(Buffer.from(${JSON.stringify(compress(installed))}, 'base64')).toString('base64'));\n`;
  const parts: Record<string, string> = {
    node_host: host,
    runtime_payload: compress(JSON.stringify(runtimeFiles())),
    play_payload: compress(bundle({entryPoints: [resolve(directory, 'play/play.ts')]})),
  };
  for (const [name, value] of Object.entries(parts)) {
    if (value.length > 128 * 1024 - 8192) throw new Error(`${name} is too long for one process argument: ${value.length}`);
  }
  // The launcher cuts this one into several arguments.
  parts.starter_payload = JSON.stringify(Object.fromEntries(Object.entries(starterAssets()).map(([name, bytes]) => [name, compress(bytes)])));
  return {
    'commands/templates_generated.mbt': '// Generated by just cli-build. DO NOT EDIT.\n\n' + ['web', 'kit', 'game2d', 'game3d', 'starter', 'bare', 'factory', 'guard'].map(table).join('\n'),
    'embedded_host_native.mbt': '// Generated by just cli-build. DO NOT EDIT.\n' +
      Object.entries(parts).map(([name, value]) => '\n///|\n' + stringBinding(name, value)).join(''),
  };
}
export function generateSources({check = false} = {}) {
  for (const [name, text] of Object.entries(generatedSources())) {
    const file = join(directory, name);
    if (existsSync(file) && readFileSync(file, 'utf8') === text) continue;
    if (check) throw new Error('CLI embedded sources are stale. Run just cli-build.');
    writeFileSync(file, text);
  }
}
if (import.meta.main) generateSources({check: process.argv.includes('--check')});
