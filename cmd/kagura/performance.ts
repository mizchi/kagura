// JS serialization boundary; statistical and profile analysis lives in MoonBit.
import {analyzePerformance} from '../diagnostics/performance.generated.js';

type Operation = Parameters<typeof analyzePerformance>[0];

/** Mean, percentiles and so on, as cmd/diagnostics names them. */
export type Summary = Record<string, number>;
export type Metrics = Record<string, number>;
/** One frame that the page's profiler reported. */
export type FrameSample = Record<string, number>;
export interface CdpMetric {name: string; value: number}
/** Frames over the time budget, for one clock. */
export interface BudgetReport {p95Ms: number | null; overBudget: number}
export interface FrameLoad {
  timings: Record<string, Summary>;
  frameLoad: {engineCpu: BudgetReport; interval: BudgetReport};
}

function analyze(operation: Operation, input: unknown) {
  const response = JSON.parse(analyzePerformance(operation, JSON.stringify(input)));
  if (!response.ok) throw new RangeError(response.error);
  return response.value;
}
export const summarizeNumericSamples = (values: number[]): Summary => analyze('numeric', values);
export const mapCdpPerformanceMetrics = (metrics: CdpMetric[]): Metrics => analyze('metrics', metrics);
export const summarizeBrowserMetrics = (before: Metrics = {}, after: Metrics = {}): Metrics => analyze('browser', {before, after});
export const summarizeChromeTraceEvents = (events: unknown[]): unknown => analyze('trace', events);
export const summarizeCpuProfile = (profile: unknown): unknown => analyze('cpu', profile);
export const summarizeFrameLoad = (samples: FrameSample[], targetFps: number): FrameLoad => analyze('frameLoad', {samples, targetFps});
export const cpuPerFrame = (before: Metrics, after: Metrics, frames: number): Metrics => analyze('perFrame', {before, after, frames});
