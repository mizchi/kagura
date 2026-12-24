#!/usr/bin/env node
// Read the transcript of a coding agent (JSON lines) and print how long each
// step of making a game took. Every message from outside starts a new part, so a
// change asked for after the first version is measured on its own.
import {readFileSync} from 'node:fs';

const text = content => typeof content === 'string' ? content
  : (content ?? []).map(part => part.text ?? '').join(' ');

const isPicture = call => call.name === 'Read' && /\.(png|jpe?g)$/.test(call.input.file_path ?? '');
const command = call => call.name === 'Bash' ? call.input.command ?? '' : '';
const isCheck = call => /\bmoon (check|test|build)\b/.test(command(call));
const failed = call => /^Error|error:|failed: [1-9]/m.test(call.result);

/** Whether the call put MoonBit source into a file. */
const writesGame = call => /\.mbt/.test(JSON.stringify(call.input)) &&
  (call.name === 'Write' || call.name === 'Edit' || /<<|sed -i/.test(command(call)));

function split(events) {
  const parts = [];
  const calls = new Map();
  for (const {type, timestamp, message} of events) {
    const at = Date.parse(timestamp) / 1000;
    const results = Array.isArray(message?.content)
      ? message.content.filter(part => part.type === 'tool_result') : [];
    if (type === 'user' && results.length === 0) {
      parts.push({start: at, end: at, calls: [], tokens: new Map()});
    }
    const part = parts.at(-1);
    if (!part) continue;
    if (type === 'assistant') {
      part.end = at;
      // One reply is logged once for each of its blocks, with a growing count.
      part.tokens.set(message.id, message.usage?.output_tokens ?? 0);
      for (const block of message.content.filter(block => block.type === 'tool_use')) {
        const call = {name: block.name, input: block.input, asked: at, done: at, result: ''};
        calls.set(block.id, call);
        part.calls.push(call);
      }
    }
    for (const result of results) {
      const call = calls.get(result.tool_use_id);
      if (call) Object.assign(call, {done: at, result: text(result.content)});
    }
  }
  return parts;
}

/** Seconds from the request until each step first succeeded. */
export function measure(events) {
  return split(events).filter(part => part.calls.length > 0).map(part => {
    const since = call => call && Math.round(call.done - part.start);
    const written = part.calls.find(writesGame);
    return {
      total: Math.round(part.end - part.start),
      firstCode: since(written),
      firstPass: since(part.calls.find(call =>
        isCheck(call) && !failed(call) && written && call.done >= written.done)),
      firstPicture: since(part.calls.find(isPicture)),
      lastPicture: since(part.calls.filter(isPicture).at(-1)),
      waiting: Math.round(part.calls.reduce((sum, call) => sum + call.done - call.asked, 0)),
      calls: part.calls.length,
      outputTokens: [...part.tokens.values()].reduce((sum, count) => sum + count, 0),
      compileErrors: part.calls.reduce((sum, call) =>
        sum + (call.result.match(/^Error: \[\d+\]/gm)?.length ?? 0), 0),
    };
  });
}

if (import.meta.main) {
  const files = process.argv.slice(2);
  if (files.length === 0) {
    console.error('Usage: node measure.mjs <transcript.jsonl>...');
    process.exit(2);
  }
  for (const file of files) {
    const events = readFileSync(file, 'utf8').split('\n').filter(Boolean).map(line => JSON.parse(line));
    console.log(file);
    console.table(measure(events));
  }
}
