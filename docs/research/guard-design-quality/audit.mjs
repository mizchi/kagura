import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const project = process.argv[2];
if (!project) throw new Error('Usage: node audit.mjs <generated guard project>');
const {loadTurn, playtest, reducedMotion, validate} = await import(pathToFileURL(resolve(project, 'factory/guard.mjs')));
const turn = await loadTurn();
const strategies = {
  readCue: ({threat}) => threat,
  strikeOnly: () => false,
  alternateGuardFirst: ({round}) => round % 2 === 1,
  alternateStrikeFirst: ({round}) => round % 2 === 0,
};

function play(start, bonus, defend, limit) {
  let state = {ally:3, foe:start.foe, charged:false};
  let threat = start.threat;
  const actions = [];
  for (let round = 1; round <= limit; round++) {
    const guard = defend({round, threat});
    actions.push(guard ? 'guard' : 'strike');
    state = turn(state.ally, state.foe, state.charged, threat, guard, bonus);
    if (state.foe === 0 || state.ally === 0) break;
    threat = !threat;
  }
  const outcome = state.foe === 0 ? 'win' : state.ally === 0 ? 'loss' : 'unfinished';
  return {outcome, turns:actions.length, actions, ally:state.ally, foe:state.foe};
}

const starts = [];
for (let foe = 3; foe <= 10; foe++) {
  for (const threat of [false, true]) {
    if ((foe === 5 && threat) || (foe === 4 && !threat)) continue;
    starts.push({foe, threat});
  }
}
assert.equal(starts.length, 14);

const sweep = [];
for (let bonus = 0; bonus <= 8; bonus++) {
  const byStrategy = {};
  for (const [name, defend] of Object.entries(strategies)) {
    const trials = starts.map(start => play(start, bonus, defend, 4));
    const wins = trials.filter(trial => trial.outcome === 'win');
    const losses = trials.filter(trial => trial.outcome === 'loss');
    const winTurns = wins.reduce((sum, trial) => sum + trial.turns, 0);
    byStrategy[name] = {
      wins:wins.length, losses:losses.length, unfinished:trials.length - wins.length - losses.length,
      winTurns, meanWinningTurns:wins.length ? Number((winTurns / wins.length).toFixed(2)) : null,
    };
  }
  for (const start of starts) {
    const alternate = start.threat ? strategies.alternateGuardFirst : strategies.alternateStrikeFirst;
    assert.deepEqual(play(start, bonus, strategies.readCue, 4), play(start, bonus, alternate, 4));
  }
  // Zero is the kit's baseline. Only 1..8 can be proposed by the designer.
  const gate = bonus ? await playtest({previous:{counterBonus:bonus}}) : null;
  sweep.push({bonus, passedFactoryPlaytest:gate ? !gate.needsEdit : null, byStrategy});
}

const ambush = {foe:5, threat:true};
const opening = {foe:4, threat:false};
const stock = sweep.map(({bonus}) => ({
  bonus,
  ambushReadCue:play(ambush, bonus, strategies.readCue, 6),
  ambushStrike:play(ambush, bonus, strategies.strikeOnly, 6),
  openingGuardThenStrike:play(opening, bonus, strategies.alternateGuardFirst, 6),
  openingStrikeOnly:play(opening, bonus, strategies.strikeOnly, 6),
}));

// A proposed follow-up fixture. Only the second intent varies after the common opening.
const firstGuard = turn(3, 7, false, true, true, 3);
const secondDecisions = [];
for (const threat of [true, false]) {
  for (const guard of [true, false]) {
    const result = turn(firstGuard.ally, firstGuard.foe, firstGuard.charged, threat, guard, 3);
    secondDecisions.push({threat, action:guard ? 'guard' : 'strike', result});
  }
}
const followUp = {start:{ally:3, foe:7, threat:true, bonus:3}, firstGuard, secondDecisions};

// Probe the existing asset contracts in memory without changing the kit.
const asset = name => JSON.parse(readFileSync(resolve(project, 'factory', name + '.json'), 'utf8'));
const modeling = asset('modeling');
const motion = asset('motion');
const contractInputs = {
  'pixel-model/v1':{...modeling, foe:modeling.guard, foeColor:modeling.guardColor},
  'impact/v1':{...asset('effects'), color:modeling.guardColor},
  'lunge/v1':reducedMotion({previous:motion}).value,
};
const contractProbes = Object.entries(contractInputs).map(([contract, value]) => {
  validate(contract, value);
  return {contract, accepted:true, value};
});
console.log(JSON.stringify({starts, sweep, stock, followUp, contractProbes}, null, 2));
