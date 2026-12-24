// What a running game and the browser runtime put on `globalThis` for tools.
import type {GameCaptureTarget} from './browser.ts';

/** A place on the screen that takes a click. */
export interface Spot {id: string; button: boolean; enabled: boolean}

/** What the screen says, and problems found by looking at it. */
export interface Look {texts: string[]; spots: Spot[]; problems: string[]}

/** One picture and what the game said at that moment. */
export interface Shot {state: unknown; tick: number; look: Look; heard: string[]}

/** A picture taken without a browser. `ui` is a UI snapshot document. */
export interface HeadlessShot extends Shot {file: string; png: Uint8Array; ui: string}

declare global {
  /** Published by a game started with `@kit.run`; see playkit/host_js.mbt. */
  var playkit: {
    state(): unknown;
    spots(): Spot[];
    tick(): number;
    look(): Look;
    /** Play one script line now. Returns what went wrong, or "". */
    play(line: string): string;
    heard(): string[];
  } | undefined;
  var __playkitScript: string[];
  var __playkitSeed: number;
  var __playkitStart: string;
  var __playkitErrors: string[];
  var __playkitShots: HeadlessShot[];
  var __playkitStore: Record<string, string>;
  var __kaguraPresentation: {version: number; captureTarget(): GameCaptureTarget} | undefined;
  var __kaguraProfiler: {version: number; snapshot(): {frame: number} | undefined} | undefined;
  var __kaguraWebRuntime: {
    frameProfile?: {renderCommandsMs?: number};
    webgpu: {device: {queue: {onSubmittedWorkDone(): Promise<void>}}};
  } | undefined;
  /** Kagura Studio's page API. */
  var kagura: {workspace?: unknown} | undefined;
}
