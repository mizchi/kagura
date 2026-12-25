import { createHeadlessRequest } from '../assets/web/kagura-headless-frame.js';
import type { CreateHeadlessRequest, HeadlessInputStep } from './render-frame-utils.ts';
import type { TransitionSpec } from './ui-flipbook-utils.ts';
import type { PartialUiSnapshot, UiSnapshot } from './ui-snapshot-utils.ts';

export interface MatrixViewport { name: string; width: number; height: number }

/** One entry of `states` in `editor/verification.json`. */
export interface VerificationState {
  frames: number;
  initialState?: string;
  inputs?: HeadlessInputStep[];
  /** `null` asks for no focused control. */
  expectedFocus?: string | null;
  expectedState?: string;
}

/** `editor/verification.json`. */
export interface VerificationManifest {
  version: number;
  states: Record<string, VerificationState>;
  viewports?: MatrixViewport[];
  transitions?: Record<string, TransitionSpec>;
}

/** What a capture has to show to count as the cell it was made for. */
export interface FrameExpectation {
  width: number;
  height: number;
  frames: number;
  initialState?: string | null;
  expectedFocus?: string | null;
  expectedState?: string;
}

/** A capture to run: the expectation plus the input that reaches it. */
export interface CaptureCell extends FrameExpectation {
  initialState?: string;
  inputs?: HeadlessInputStep[];
}

export interface MatrixCell extends CaptureCell {
  state: string;
  /** `<state>.<viewport>`; also the artifact directory. */
  name: string;
  inputs: HeadlessInputStep[];
}

/** The part of a JS or native capture that `validateMatrixFrame` reads. */
export interface CapturedFrame {
  width: number;
  height: number;
  frames: number;
  skippedCommands: number;
  initialState?: string | null;
  uiSnapshot: (PartialUiSnapshot & Pick<UiSnapshot, 'screen'>) | null;
}

export const MATRIX_VIEWPORTS: MatrixViewport[] = [
  { name: 'wide', width: 640, height: 360 },
  { name: 'standard', width: 640, height: 480 },
  { name: 'portrait', width: 360, height: 640 },
  { name: 'ultrawide', width: 840, height: 360 },
];
const name = (value: string): boolean => typeof value === 'string' && /^[a-zA-Z0-9_-]+$/.test(value);
export function matrixCells(manifest: VerificationManifest): MatrixCell[] {
  if (manifest?.version !== 1 || !manifest.states || Array.isArray(manifest.states) || typeof manifest.states !== 'object') throw Error('Expected version 1 verification states');
  const states = Object.entries(manifest.states);
  const viewports = manifest.viewports ?? MATRIX_VIEWPORTS;
  if (!states.length || states.length > 64 || !Array.isArray(viewports) || !viewports.length || viewports.length > 16) throw Error('Empty or excessive matrix');
  const seen = new Set<string>();
  for (const vp of viewports) {
    if (!name(vp.name) || seen.has(vp.name) || !Number.isInteger(vp.width) || !Number.isInteger(vp.height) ||
      vp.width < 1 || vp.height < 1 || vp.width > 4096 || vp.height > 4096 || vp.width * vp.height > 4194304) throw Error('Invalid matrix viewport');
    seen.add(vp.name);
  }
  return states.flatMap(([state, recipe]) => {
    if (!name(state) || !Number.isInteger(recipe?.frames) || recipe.frames < 1 || recipe.frames > 600 ||
      (recipe.expectedFocus !== undefined && recipe.expectedFocus !== null && typeof recipe.expectedFocus !== 'string') ||
      (recipe.expectedState !== undefined && typeof recipe.expectedState !== 'string') ||
      (recipe.initialState !== undefined && (!name(recipe.initialState) || recipe.initialState.length > 128))) throw Error('Invalid matrix state');
    (createHeadlessRequest as CreateHeadlessRequest)({ inputs: recipe.inputs });
    if (recipe.inputs && recipe.inputs.length > recipe.frames) throw Error('Matrix inputs extend beyond capture');
    return viewports.map(vp => ({ state, name: `${state}.${vp.name}`, width: vp.width, height: vp.height,
      frames: recipe.frames, initialState: recipe.initialState, inputs: recipe.inputs ?? [], expectedFocus: recipe.expectedFocus, expectedState: recipe.expectedState }));
  });
}
export function validateMatrixFrame(cell: FrameExpectation, frame: CapturedFrame) {
  if (frame.skippedCommands || !frame.uiSnapshot) throw Error('Matrix requires complete rendering and UI snapshots');
  if ((cell.initialState ?? null) !== (frame.initialState ?? null)) throw Error('Requested initial state was not applied');
  const screen = frame.uiSnapshot.screen;
  if (frame.width !== cell.width || frame.height !== cell.height || frame.frames !== cell.frames ||
    screen.width !== cell.width || screen.height !== cell.height || screen.dpr !== 1) throw Error('Matrix capture and snapshot coordinates do not match the requested viewport');
  if (cell.expectedState !== undefined && frame.uiSnapshot.state !== cell.expectedState) throw Error('Matrix did not reach the expected game state');
  if (cell.expectedFocus !== undefined) {
    const selected = frame.uiSnapshot.nodes.filter(n => n.focused).map(n => n.id);
    const expected = cell.expectedFocus === null ? [] : [cell.expectedFocus];
    if (JSON.stringify(selected) !== JSON.stringify(expected)) throw Error('Matrix did not reach the expected focus');
  }
}
