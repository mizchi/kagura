// What a running game and the browser runtime put on `globalThis` for tools.
import type {ScriptReport} from '../playtest/playtest.generated.js';
import type {ModelingAPI} from '../../editor/studio/public/modeling.d.ts';
import type {GameCaptureTarget} from './browser.ts';

/** A place on the screen that takes a click, in the game's logical pixels. */
export interface Spot {id: string; x: number; y: number; w: number; h: number; button: boolean; enabled: boolean}

/** The pictures to take now, and the report once the script is over. */
export interface PlayedPart {shots: string[]; report: ScriptReport | null}

/** Summary of the pixels the renderer read back from the GPU. */
export interface ReadbackSummary {
  id: number; width: number; height: number; format: string; maxChannel: number;
  nonTransparentPixelRatio: number; nonDarkPixelRatio: number;
}

/** What a game publishes about its running scene. The snapshot is the game's own. */
export interface SceneRuntime {apiVersion: number; game: string; snapshot(): unknown; pause(value: boolean): void}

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
  /** Script lines a playkit game plays before a tool draws one frame of it. */
  var __playkitScript: string[];
  /** What stopped that script. */
  var __playkitErrors: string[];
  /** The saves it starts from. */
  var __playkitStore: Record<string, string>;
  var __kaguraPresentation: {version: number; captureTarget(): GameCaptureTarget} | undefined;
  var __kaguraProfiler: {version: number; snapshot(): {frame: number} | undefined} | undefined;
  var __kaguraWebRuntime: {
    frameProfile?: {renderCommandsMs?: number};
    webgpu: {device: {queue: {onSubmittedWorkDone(): Promise<void>}}; lastError?: string};
  } | undefined;
  /** Asks the renderer to read every frame back. */
  var __kaguraVrtReadbackEnabled: boolean;
  /** Installed by platform_web/host/kagura-gfx.js. */
  var __kaguraGfx: {lastRenderCpuMs(): number; lastReadbackSummary(): ReadbackSummary | null} | undefined;
  /** Published by `@ui.publish_ui_snapshot`. `parsed` is the document in `json`. */
  var __kaguraUISnapshot: {json: string; parsed: unknown} | undefined;
  /** The scene Studio hands to a game before it starts. */
  var __kaguraScene: {game: string; data: unknown} | null | undefined;
  var kaguraSceneRuntime: SceneRuntime | undefined;
  /** Registered by the debug build of a game; see engine/inspection/register_js.mbt. */
  var kaguraDebugAdapter: unknown;
  /** Kagura Studio's page API. */
  var kagura: {
    workspace?: unknown;
    snapshot(): {document: unknown};
    modeling: Pick<ModelingAPI, 'snapshot' | 'stats'>;
  } | undefined;

  // Published by one example each; only the parts that tools read.
  /** examples/games/hacknslash_3d */
  var __ashenHud: {
    mode: string; paused: boolean; preset_name: string; weapon_locked: boolean;
    summons: {zombies: unknown[]; skulls: unknown[]};
    terrain: unknown; resting_enemies: number; waking_enemies: number;
    atlas?: {batches_built: number; prepare_max_ms: number; chunk_max_ms: number; batch_max_ms: number};
  } | undefined;
  /** examples/games/dungeon_rpg */
  var fathom: {read(): {mode: string}; command(action: string): void} | undefined;
  /** examples/games/belt_action */
  var aftershift: {snapshot(): {enemies: Array<{action: string}>}} | undefined;
  /** examples/games/emberwing */
  var emberwing: {snapshot(): {mode: string; targets: unknown[]}} | undefined;
  /** examples/games/vesper; there is no state before the first frame. */
  var vesper: {state?: {tick: number}} | undefined;

  /** WebGPU constants the DOM library does not declare. */
  var GPUBufferUsage: {readonly MAP_READ: number};
}
