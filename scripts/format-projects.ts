#!/usr/bin/env node
// Run `moon fmt` on the modules outside the root workspace: every example, the
// editor tools and the other standalone modules. The root `moon fmt` does not
// reach them because each has its own moon.work.
//
// Usage:
//   node scripts/format-projects.ts           rewrite files
//   node scripts/format-projects.ts --check   report unformatted files and exit 1

import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { join, resolve } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { REPO_ROOT } from "./example-dirs.ts";
import { discoverProjects } from "./example-projects.ts";
import { EXTRA_CHECK_MODULES, type CheckEntry } from "./moon-check-catalog.ts";

/**
 * Third-party sources keep their upstream formatting. Modules that need an
 * outside checkout cannot be resolved without it, so they are skipped then.
 */
export function selectFormatProjects(
  exampleDirs: string[],
  modules: readonly Pick<CheckEntry, "dir" | "externalCheckout">[],
  hasCheckout: (path: string) => boolean,
) {
  const missing = new Set(
    modules
      .filter((m) => m.externalCheckout && !hasCheckout(m.externalCheckout))
      .map((m) => m.dir),
  );
  const all = new Set([...exampleDirs, ...modules.map((m) => m.dir)]);
  return {
    skipped: [...missing],
    selected: [...all]
      .filter((dir) => !dir.startsWith("assets/vendor/") && !missing.has(dir))
      .sort(),
  };
}

function main(args: string[]) {
  const check = args[0] === "--check";
  if (args.length > (check ? 1 : 0)) {
    console.error("Usage: format-projects.ts [--check]");
    return 2;
  }
  const { selected, skipped } = selectFormatProjects(
    discoverProjects().map((project) => project.dir),
    EXTRA_CHECK_MODULES,
    (path) => existsSync(join(REPO_ROOT, path)),
  );
  for (const dir of skipped) {
    console.error(`skip ${dir} (needs an out-of-repo checkout)`);
  }
  const failed: string[] = [];
  for (const dir of selected) {
    const result = spawnSync("moon", ["fmt", ...(check ? ["--check"] : [])], {
      cwd: join(REPO_ROOT, dir),
      encoding: "utf8",
      maxBuffer: 1 << 28,
    });
    if (result.error) throw result.error;
    if (result.status !== 0) {
      failed.push(dir);
      console.error(`\n== ${dir}\n${result.stdout}${result.stderr}`);
    }
  }
  if (failed.length > 0) {
    console.error(`moon fmt failed in: ${failed.join(", ")}`);
    if (check) console.error("Run `just fmt` and commit the result.");
    return 1;
  }
  console.log(`${selected.length} module(s) formatted`);
  return 0;
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(resolve(process.argv[1])).href
)
  process.exitCode = main(process.argv.slice(2));
