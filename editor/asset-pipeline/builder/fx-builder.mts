// Portable ESM entry point. Only MoonBit decodes projects and bakes masks.
import {createCompiler, recipeJSON} from 'kagura-fx-builder';

export type FxLayer = {
  kind: 'Slash' | 'Rays' | 'Ring' | 'Cloud' | 'Bolt' | 'Star' | 'Seal';
  color: number;
  start: number;
  frames: number;
  x: number;
  y: number;
  angle: number;
  scale: number;
  weight: number;
};

export type FxProject = {
  format: 'kagura.fx2d.builder/1';
  fps: number;
  seed: number;
  layers: FxLayer[];
};

// The subset of fx2d.Recipe emitted by FX Builder.
export type FxRecipe = {
  layers: {
    brush: ['Flipbook', {frames: number[][][]; pixel: 1}];
    clock: 'Presentation';
    color: number;
    pulse: {onset_ms: number; duration_ms: number; sampled_ms: number; samples: number[]};
  }[];
};

function compileJSON(project: FxProject): string {
  let json = '';
  const error = createCompiler()(JSON.stringify(project), effect => {
    json = recipeJSON(effect);
  });
  if (error) throw new Error(`fx2d-builder: ${error}`);
  return json;
}

export function compileFx(project: FxProject): FxRecipe {
  return JSON.parse(compileJSON(project));
}

type Request = {
  version: 1;
  previous: FxProject | null;
  inputs: {project?: FxProject};
} & (
  | {contract: 'kagura.fx2d.recipe/1'}
  | {contract: 'kagura.fx2d.recipe-file/1'; assetDir: string; assetBase: string}
);

// A game can read a project in this pipeline or receive it via needs: ["project"].
export default function build(request: Request): {value: FxRecipe | {url: string}} {
  const {version, contract, previous, inputs} = request;
  if (version !== 1 || (contract !== 'kagura.fx2d.recipe/1' && contract !== 'kagura.fx2d.recipe-file/1')) {
    throw new Error('Unsupported FX Builder worker version or contract');
  }
  const project = previous ?? inputs.project;
  if (project == null || (previous != null && inputs.project != null)) {
    throw new Error('FX Builder expects exactly one of previous or inputs.project');
  }
  if (contract === 'kagura.fx2d.recipe/1') return {value: compileFx(project)};

  // Let the factory publish the file only after all workers have succeeded.
  const {assetDir, assetBase} = request;
  if (!assetDir || !assetBase) throw new Error('Missing factory assetDir or assetBase');
  const file = process.getBuiltinModule('node:path').join(assetDir, 'recipe.json');
  process.getBuiltinModule('node:fs').writeFileSync(file, compileJSON(project));
  return {value: {url: assetBase + 'recipe.json'}};
}
