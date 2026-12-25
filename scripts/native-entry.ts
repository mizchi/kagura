// `mizchi/native_runtime_hooks` builds for native only, and `moon.pkg` has no
// imports per target. A game for js and native therefore cannot import it, and
// its native build has no window. This makes a copy of the sources that does.
import { execFileSync } from "node:child_process";
import {
  copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, utimesSync, writeFileSync,
} from "node:fs";
import { basename, dirname, join, relative, resolve } from "node:path";
import { REPO_ROOT } from "./example-dirs.ts";
import { prepareMoonDeps } from "./prepare-moon-deps.ts";
import { parseModuleName } from "./render-frame-utils.ts";

const HOOKS = "mizchi/native_runtime_hooks";
const SKIPPED_DIRS = new Set(["_build", ".mooncakes", "node_modules", "output", "dist"]);
const SOURCE = /(\.mbt|\.mbt\.md|\.[ch]|^moon\.(mod|pkg|work))$/;

const posix = (path: string) => path.replaceAll("\\", "/");

/** Add an import to the first `import { ... }` block of a moon.mod or moon.pkg. */
export function addImport(source: string, entry: string) {
  const result = source.replace(/^import \{(\r?\n)/m, (open, eol) => `${open}  "${entry}",${eol}`);
  if (result === source) throw new Error(`no import block to add ${entry} to`);
  return result;
}

/** Point the workspace members at the same directories from another place. */
export function relocateWorkspace(source: string, from: string, to: string) {
  return source.replace(/"([^"]+)"/g, (_, member: string) =>
    member === "." ? '"."' : `"${posix(relative(to, resolve(from, member)))}"`);
}

function sourceFiles(root: string, dir = ""): string[] {
  return readdirSync(join(root, dir), { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (!entry.isDirectory()) return SOURCE.test(entry.name) ? [path] : [];
    // A nested module is a workspace member of its own.
    if (SKIPPED_DIRS.has(entry.name) || existsSync(join(root, path, "moon.mod"))) return [];
    return sourceFiles(root, path);
  });
}

function writeIfChanged(path: string, text: string) {
  if (!existsSync(path) || readFileSync(path, "utf8") !== text) writeFileSync(path, text);
}

/** Copy the sources of `exampleDir` to `stageDir` with the native hooks imported. */
export function stageNativeEntry(exampleDir: string, stageDir: string, hooksVersion: string) {
  const files = sourceFiles(exampleDir);
  mkdirSync(stageDir, { recursive: true });
  // Keep unchanged files and _build, so that a second build is quick.
  for (const old of sourceFiles(stageDir)) {
    if (!files.includes(old)) rmSync(join(stageDir, old));
  }
  for (const file of files) {
    const from = join(exampleDir, file);
    const to = join(stageDir, file);
    mkdirSync(dirname(to), { recursive: true });
    if (file === "moon.work") {
      writeIfChanged(to, relocateWorkspace(readFileSync(from, "utf8"), exampleDir, stageDir));
    } else if (file === "moon.mod") {
      const source = readFileSync(from, "utf8");
      writeIfChanged(to, source.includes(`"${HOOKS}@`) ? source : addImport(source, `${HOOKS}@${hooksVersion}`));
    } else if (file === "moon.pkg") {
      writeIfChanged(to, addImport(readFileSync(from, "utf8"), HOOKS));
    } else {
      copyFileSync(from, to);
      const { atime, mtime } = statSync(from);
      utimesSync(to, atime, mtime);
    }
  }
}

/** The package that opens a window, or null when a copy is needed for that. */
export function windowedPackage(exampleDir: string) {
  for (const entry of ["native", ".", "src"]) {
    const path = join(exampleDir, entry, "moon.pkg");
    if (existsSync(path) && readFileSync(path, "utf8").includes(`"${HOOKS}"`)) return entry;
  }
  return null;
}

export interface NativeEntry {
  /** The package to build, relative to `buildDir`. */
  entry: string;
  buildDir: string;
  binary: string;
  /** Whether `buildDir` is a copy that `stageNativeEntry` has to write. */
  staged: boolean;
}

/** Where the windowed build of an example happens, and the executable it makes. */
export function nativeEntry(exampleDir: string): NativeEntry {
  const own = windowedPackage(exampleDir);
  const entry = own ?? ".";
  const buildDir = own === null ? join(REPO_ROOT, "output", "native-entry", basename(exampleDir)) : exampleDir;
  const moduleName = parseModuleName(readFileSync(join(exampleDir, "moon.mod"), "utf8"));
  const name = entry === "." ? basename(moduleName) : entry;
  const binary = join(buildDir, "_build/native/debug/build", moduleName, entry, `${name}.exe`);
  return { entry, buildDir, binary, staged: own === null };
}

/** Build an example with the native hooks and return its executable. */
export function buildNativeEntry(exampleDir: string, { env = process.env }: { env?: NodeJS.ProcessEnv } = {}) {
  const { entry, buildDir, binary, staged } = nativeEntry(exampleDir);
  if (staged) {
    const hooks = readFileSync(join(REPO_ROOT, "platform_native", "moon.mod"), "utf8");
    stageNativeEntry(exampleDir, buildDir, hooks.match(/^version = "([^"]+)"/m)![1]);
  }
  prepareMoonDeps(buildDir, { target: "native" });
  execFileSync("moon", ["build", entry, "--target", "native", "--debug"], { cwd: buildDir, env, stdio: "inherit" });
  if (!existsSync(binary)) throw new Error(`native executable missing: ${binary}`);
  return binary;
}
