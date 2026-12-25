#!/usr/bin/env node
// Portable command logic is generated from MoonBit; Node owns host I/O.
import {resolve} from 'node:path';
import {type ParseReply, parseCli, helpText, scaffoldFiles, factoryFiles, starterFiles, projectName} from './cli.generated.js';
import {executeRequest, type HostOptions} from './host.ts';
import {readModuleManifest} from '../../scripts/moon-mod-manifest.mjs';

try {
  const request: ParseReply = JSON.parse(parseCli(process.argv.slice(2)));
  if (request.ok && request.command === 'help') {
    console.log(helpText());
  } else {
    const checkoutRoot = resolve(import.meta.dirname, '../..');
    const options: HostOptions = {
      checkoutRoot,
      version: readModuleManifest(checkoutRoot).version,
      loadPlay: () => import('./play/play.ts'),
    };
    if (request.ok && request.command === 'new') {
      const {runtimeFiles, starterAssets} = await import('./generate.ts');
      const name = projectName(request.directory, process.cwd());
      options.files = JSON.parse('starter' in request ? starterFiles(name)
        : 'factory' in request ? factoryFiles(name, request.factory) : scaffoldFiles(name, request.template));
      options.runtime = runtimeFiles();
      if ('starter' in request) options.assets = starterAssets();
    }
    process.exitCode = await executeRequest(request, options);
  }
} catch (error) {
  const {message, exitCode} = error as {message?: string; exitCode?: number};
  console.error(`kagura: ${message ?? error}`);
  process.exitCode = exitCode ?? 1;
}
