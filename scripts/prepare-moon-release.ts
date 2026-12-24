#!/usr/bin/env node

import {
  formatPreparedManifestReport,
  validateReleaseWorkspace,
  writePreparedManifests,
  type ReleaseValidation,
  type StagedRelease,
} from "./moon-release-utils.ts";

interface PrepareReleaseArgs {
  dryRun: boolean;
  json: boolean;
  moduleFilter: string[];
  outDir: string;
}

function parseArgs(argv: string[]) {
  const args: PrepareReleaseArgs = {
    dryRun: false,
    json: false,
    moduleFilter: [],
    outDir: "",
  };

  for (let i = 0; i < argv.length; i += 1) {
    const item = argv[i];
    if (item === "--dry-run") {
      args.dryRun = true;
    } else if (item === "--json") {
      args.json = true;
    } else if (item === "--out") {
      i += 1;
      args.outDir = argv[i] ?? "";
    } else if (item === "--module") {
      i += 1;
      args.moduleFilter.push(argv[i] ?? "");
    } else {
      throw new Error(`unknown argument: ${item}`);
    }
  }
  return args;
}

function toJsonResult(result: ReleaseValidation | StagedRelease, dryRun: boolean) {
  if (dryRun) {
    const validation = result as ReleaseValidation;
    return {
      errors: validation.errors,
      warnings: validation.warnings,
      modules: validation.preparedManifests.map((prepared) => ({
        name: prepared.module.name,
        sourceDir: prepared.module.dir,
        conversions: prepared.conversions,
      })),
    };
  }
  const staged = result as StagedRelease;
  return {
    errors: staged.validation.errors,
    warnings: staged.validation.warnings,
    outDir: staged.outDir,
    modules: staged.summary.modules,
  };
}

let args;
try {
  args = parseArgs(process.argv.slice(2));
} catch (error) {
  console.error((error as Error).message);
  process.exit(2);
}

if (!args.dryRun && !args.outDir) {
  console.error("prepare-moon-release requires --dry-run or --out <dir>");
  process.exit(2);
}

const result = args.dryRun
  ? validateReleaseWorkspace()
  : writePreparedManifests({
      outDir: args.outDir,
      moduleFilter: args.moduleFilter,
    });

if (args.json) {
  process.stdout.write(`${JSON.stringify(toJsonResult(result, args.dryRun), null, 2)}\n`);
} else {
  process.stdout.write(formatPreparedManifestReport(result, { dryRun: args.dryRun }));
}

const { errors } = args.dryRun ? (result as ReleaseValidation) : (result as StagedRelease).validation;
if (errors.length > 0) {
  process.exitCode = 1;
}
