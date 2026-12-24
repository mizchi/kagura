#!/usr/bin/env node
// Portable command logic is generated from MoonBit; Node owns host I/O.
import {resolve} from 'node:path';
import {parseCli, helpText, scaffoldFiles, factoryFiles, starterFiles, projectName} from './cli.generated.js';
import {executeRequest} from './host.mjs';
import {readModuleManifest} from '../../scripts/moon-mod-manifest.mjs';

try {
  const request = JSON.parse(parseCli(process.argv.slice(2)));
  if (request.ok && request.command === 'help') {
    console.log(helpText());
  } else {
    const checkoutRoot = resolve(import.meta.dirname, '../..');
    const options = {
      checkoutRoot,
      version: readModuleManifest(checkoutRoot).version,
      loadPlay: () => import('./play/play.mjs'),
    };
    if (request.ok && request.command === 'new') {
      const {runtimeFiles, starterAssets} = await import('./generate.mjs');
      const name = projectName(request.directory, process.cwd());
      options.files = JSON.parse(request.starter ? starterFiles(name) : request.factory ? factoryFiles(name, request.factory) : scaffoldFiles(name));
      options.runtime = runtimeFiles();
      if (request.starter) options.assets = starterAssets();
    }
    process.exitCode = await executeRequest(request, options);
  }
} catch (error) {
  console.error(`kagura: ${error.message ?? error}`);
  process.exitCode = error.exitCode ?? 1;
}
