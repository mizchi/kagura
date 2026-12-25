// What a running game and the browser runtime put on `globalThis` for tools.
import type {ScriptReport} from '../playtest/playtest.generated.js';
import type {GameCaptureTarget} from './browser.ts';

/** A place on the screen that takes a click. */
export interface Spot {id: string; button: boolean; enabled: boolean}

/** The pictures to take now, and the report once the script is over. */
export interface PlayedPart {shots: string[]; report: ScriptReport | null}

declare global {
  /** Published by a game started with `@kit.run`; see playkit/host_js.mbt. */
  var playkit: {
    width: number;
    height: number;
    state(): unknown;
    spots(): Spot[];
    tick(): number;
    /** Whether the game's pictures have arrived, or will not. */
    ready(): boolean;
    /** JSON text of what a playtest reads, such as `ui`, `sounds` or `problems`. */
    read(source: string): string;
    /** Stop the clock for good and play these lines, up to the first pictures. */
    play(lines: string[]): PlayedPart;
    /** Go on after the pictures were taken. */
    resume(): PlayedPart;
  } | undefined;
  var __kaguraPresentation: {version: number; captureTarget(): GameCaptureTarget} | undefined;
  var __kaguraProfiler: {version: number; snapshot(): {frame: number} | undefined} | undefined;
  var __kaguraWebRuntime: {
    frameProfile?: {renderCommandsMs?: number};
    webgpu: {device: {queue: {onSubmittedWorkDone(): Promise<void>}}};
  } | undefined;
  /** Kagura Studio's page API. */
  var kagura: {workspace?: unknown} | undefined;
}
