import { createHeadlessRequest } from '../assets/web/kagura-headless-frame.js';
import type { CreateHeadlessRequest, HeadlessInputStep } from './render-frame-utils.ts';

/** One entry of `transitions` in `editor/verification.json`. */
export interface TransitionSpec {
  frames: number;
  /** No pixel may change after this frame. */
  settleFrame: number;
  inputs: HeadlessInputStep[];
}

export interface TransitionFinding {
  kind: 'no-motion' | 'not-settled';
  detail: string;
  frame?: number;
}

export function validateTransition(spec: TransitionSpec | undefined): TransitionSpec {
  if (!spec || !Number.isInteger(spec.frames) || spec.frames < 3 || spec.frames > 600 ||
      !Number.isInteger(spec.settleFrame) || spec.settleFrame < 2 || spec.settleFrame >= spec.frames ||
      !Array.isArray(spec.inputs) || spec.inputs.length > spec.frames) {
    throw Error('Transition needs 3..600 frames, a settleFrame before the final frame and an input sequence');
  }
  (createHeadlessRequest as CreateHeadlessRequest)({ inputs: spec.inputs });
  return spec;
}

/** Each entry compares frame i+1 with i+2. Capture every tick, not just endpoints. */
export function analyzeTransition(spec: TransitionSpec, changedPixels: number[]): TransitionFinding[] {
  validateTransition(spec);
  if (changedPixels.length !== spec.frames - 1 || changedPixels.some(n => !Number.isInteger(n) || n < 0)) {
    throw Error('Missing transition pixel measurement');
  }
  const findings: TransitionFinding[] = [];
  if (!changedPixels.slice(0, spec.settleFrame - 1).some(n => n > 0)) {
    findings.push({ kind: 'no-motion', detail: 'No pixel changed before the settling deadline' });
  }
  changedPixels.forEach((pixels, i) => {
    if (i + 1 >= spec.settleFrame && pixels > 0) findings.push({
      kind: 'not-settled', frame: i + 2, detail: `${pixels} pixels changed after frame ${spec.settleFrame}`,
    });
  });
  return findings;
}
