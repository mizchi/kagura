#!/usr/bin/env node
const {readFileSync,writeFileSync} = require('node:fs');
// Scripted CLI for reproducible tests of role isolation, rejection and one revision.
const p = JSON.parse(readFileSync(0, 'utf8'));
let reply;
switch (p.role) {
  case 'designer':
    reply = {counterBonus:p.revision ? 3 : 1, rationale:'One proposal and one corrected proposal.'};
    break;
  case 'player':
    if ('brief' in p || 'variants' in p || 'revision' in p || 'previous' in p || 'counterBonus' in p.observation) throw Error('Leaked author context');
    reply = {action:p.observation.cue.includes('aims') ? 'guard' : 'strike', prediction:p.observation.cue};
    break;
  case 'editor':
    const witness = p.decisions[0];
    reply = {verdict:'ready', id:process.env.KAGURA_TEST_BAD_CITATION ? 'missing' : witness.id, prediction:witness.prediction, reason:'The player recorded the warning before choosing.'};
    break;
  default: throw Error('Unexpected role');
}
writeFileSync('reply.json',JSON.stringify(reply));
