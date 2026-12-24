#!/usr/bin/env node
// Open an example in a native window: node scripts/run-native.ts <name>
import { spawnSync } from "node:child_process";
import { EXAMPLE_ROOT, findExampleDir } from "./example-dirs.ts";
import { buildNativeEntry } from "./native-entry.ts";

function homebrewEnv() {
  const brew = (...args: string[]) => spawnSync("brew", ["--prefix", ...args], { encoding: "utf8" }).stdout?.trim();
  const prefix = process.platform === "darwin" && brew();
  if (!prefix) return process.env;
  return {
    ...process.env,
    CPATH: `${brew("glfw")}/include:${process.env.CPATH ?? ""}`,
    LIBRARY_PATH: `${prefix}/lib:${process.env.LIBRARY_PATH ?? ""}`,
  };
}

const name = process.argv[2];
const dir = name && findExampleDir(name, [EXAMPLE_ROOT.examples, EXAMPLE_ROOT.modeling3d, EXAMPLE_ROOT.effectStudio]);
if (!dir) {
  console.error(name ? `example not found: ${name}` : "usage: node scripts/run-native.ts <example>");
  process.exit(1);
}
try {
  const env = homebrewEnv();
  const result = spawnSync(buildNativeEntry(dir, { env }), process.argv.slice(3), { cwd: dir, env, stdio: "inherit" });
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
} catch (error) {
  console.error((error as Error).message);
  process.exitCode = 1;
}
