#!/usr/bin/env node
// Portable command logic is generated from MoonBit; Node owns host I/O.
import {resolve} from 'node:path';
import {type ParseReply, parseCli, helpText, scaffoldFiles, factoryFiles, projectName} from './cli.generated.js';
import {executeRequest, type HostOptions} from './host.ts';

try {
  const request: ParseReply = JSON.parse(parseCli(process.argv.slice(2)));
  if (request.ok && request.command === 'help') {
    console.log(helpText());
  } else {
    const options: HostOptions = {checkoutRoot: resolve(import.meta.dirname, '../..')};
    if (request.ok && request.command === 'new') {
      const {runtimeFiles} = await import('./generate.ts');
      const name = projectName(request.directory, process.cwd());
      options.files = JSON.parse('factory' in request ? factoryFiles(name, request.factory) : scaffoldFiles(name, request.template));
      options.runtime = runtimeFiles();
    }
    process.exitCode = await executeRequest(request, options);
  }
} catch (error) {
  const {message, exitCode} = error as {message?: string; exitCode?: number};
  console.error(`kagura: ${message ?? error}`);
  process.exitCode = exitCode ?? 1;
}
