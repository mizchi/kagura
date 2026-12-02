import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const project = process.argv[2];
if (!project) throw new Error('Usage: node cue-test.mjs <generated guard project>');
const read = file => JSON.parse(readFileSync(resolve(project, file), 'utf8'));
const {blindReview} = await import(pathToFileURL(resolve(project, 'factory/ai.mjs')));
const {brief} = read('factory/recipe.json');
const {feedback} = read('factory-output.json').artifacts;
const situations = [true, false].map((threat, i) => ({name:'pair-' + (i+1), ally:3, foe:4, threat}));
// The first mechanically accepted design in the study had bonus 3.
const previous = {situations, variants:{X:3}};
for (const condition of ['visible', 'masked']) {
  const cues = condition === 'visible' ? feedback : {...feedback, danger:'The enemy is poised.', opening:'The enemy is poised.'};
  const review = await blindReview({brief, previous, inputs:{feedback:cues}});
  console.log(JSON.stringify({condition, ...review}));
}
