import type { JsonValue } from "./contract.d.ts";
/** Independent from authoring document revisions. A new Play owns a new session. */
export interface RuntimeToken {
  session: string;
  revision: number;
}
export interface RuntimeSnapshot extends RuntimeToken {
  apiVersion: 1;
  game: string;
  schema: { id: string; version: number };
  paused: boolean;
  state: JsonValue;
}
/** All methods are synchronous. The game must validate before mutating and increment
 * revision on every simulation tick or successful debugger mutation. */
export interface RuntimeDebugAdapter {
  apiVersion: 1;
  game: string;
  schema: { id: string; version: number };
  inspector?: RuntimeInspectorAdapter;
  read(): Pick<RuntimeSnapshot, "revision" | "paused" | "state">;
  pause(paused: boolean): void;
  /** One tick with neutral input. Renderer/resources must not be rebuilt. */
  step(): void;
  /** Validate the entire JSON state and copy it before mutation; throw on rejection. */
  replace(state: JsonValue): void;
}
/** Edits affect only the current game's logical state. They do not save source,
 * initial scene documents or project files. Checkpoint export is a separate action.
 * Guarded calls throw on a stale session/revision or when the game is running.
 * Use this host API for UI/WebMCP edits, not the raw RuntimeDebugAdapter. */
export interface RuntimeDebugAPI {
  /** Bounded log of successful operations in this session. */
  history?(): RuntimeHistoryEntry[];
  canUndo?(): boolean;
  /** Undo only the latest edit, before simulation advances, with the current token. */
  undo?(token: RuntimeToken): RuntimeSnapshot;
  /** Read current observations and a token; allowed while running or paused. */
  inspect(): RuntimeInspection;
  /** Requires Pause and a current token. Pure reduce -> game validation/commit.
   * Returns the committed snapshot synchronously; rendering occurs separately.
   * Rejected edits must leave game state and revision unchanged. */
  edit(edit: RuntimeFieldEdit, token: RuntimeToken): RuntimeSnapshot;
  snapshot(): RuntimeSnapshot;
  pause(): RuntimeSnapshot;
  /** Requires Pause and a current token. */
  resume(token: RuntimeToken): RuntimeSnapshot;
  /** Requires Pause and a current token; advances one tick with neutral input. */
  step(token: RuntimeToken): RuntimeSnapshot;
  /** Requires Pause and a current token; the game validates and commits atomically. */
  replace(state: JsonValue, token: RuntimeToken): RuntimeSnapshot;
}
export interface RuntimeHistoryEntry {
  operation: "pause" | "resume" | "step" | "edit" | "replace" | "undo";
  revision: number;
  label?: string;
  before?: number | string | boolean;
  after?: number | string | boolean;
}
export interface RuntimeObservation {
  game: string;
  source: "scene" | "game" | "ui" | "renderer";
  readonly: true;
  state: JsonValue;
  inspection?: RuntimeObservedInspection;
}
/** One synchronous game-owned read, keeping state and field descriptors consistent. */
export interface RuntimeObservedPayload {
  state: JsonValue;
  inspection?: RuntimeObservedInspection;
}
export interface RuntimeObservedInspection {
  /** Game-owned context identity; changing it clears the selected object. */
  scope: string;
  subjects: (Omit<InspectionSubject, "fields"> & {
    fields: (InspectionField & { access: "readonly" })[];
  })[];
}
/** Optional observe() on a version 1 kaguraSceneRuntime, alongside legacy snapshot(). */
export interface RuntimeObservationAdapter {
  apiVersion: 1;
  game: string;
  observe(): RuntimeObservedPayload;
}
/** Optional methods on a game-owned kaguraSceneRuntime. No state restore required. */
export interface RuntimePauseAdapter {
  apiVersion: 1;
  game: string;
  pause(paused: boolean): void;
  paused(): boolean;
}
export interface RuntimeSession extends RuntimeDebugAPI {
  dispose(): void;
}
export interface RuntimeFieldToken extends RuntimeToken {
  scope: string;
}
export interface RuntimeFieldInspection extends RuntimeFieldToken {
  paused: boolean;
  subjects: InspectionSubject[];
}
/** Game validates and commits one field. Snapshot replacement and Step are separate capabilities. */
export interface RuntimeFieldEditorAdapter {
  apiVersion: 1;
  game: string;
  read(): Omit<RuntimeFieldInspection, "session">;
  pause(paused: boolean): void;
  edit(
    edit: RuntimeFieldEdit,
    token: Pick<RuntimeFieldToken, "revision" | "scope">,
  ): void;
}
export interface RuntimeFieldAPI {
  inspect(): RuntimeFieldInspection;
  pause(): RuntimeFieldInspection;
  resume(token: RuntimeFieldToken): RuntimeFieldInspection;
  edit(
    edit: RuntimeFieldEdit,
    token: RuntimeFieldToken,
  ): RuntimeFieldInspection;
  history(): RuntimeHistoryEntry[];
}
export interface RuntimeFieldSession extends RuntimeFieldAPI {
  dispose(): void;
}
export interface RuntimeCheckpoint {
  format: "kagura.checkpoint";
  version: 1;
  game: string;
  schema: RuntimeSnapshot["schema"];
  state: JsonValue;
}
declare global {
  var kaguraDebugAdapter: RuntimeDebugAdapter | undefined;
}

/** Paths derive from sibling keys. Unkeyed 2D nodes use positional @N segments. */
export interface SceneHierarchyNode {
  id: string;
  name: string;
  kind: string;
  generated: boolean;
  /** Game-owned identity matching InspectionSubject.id, independent of the render path.
   * Several visuals may share it; children do not inherit it. Absent or unmatched
   * subjects expose no fields when selected; the editor never infers one from id/name. */
  subject?: string | null;
  children: SceneHierarchyNode[];
}
/** Origin is declared, never inferred from a path or display name. */
export type SceneGraphOrigin = "definition" | "state" | "derived";
export interface SceneGraphViewNode extends SceneHierarchyNode {
  origin: SceneGraphOrigin;
  selected?: boolean;
  children: SceneGraphViewNode[];
}
export interface SceneGraphSubject {
  id: string;
  name: string;
  origin: "state" | "derived";
  fields: InspectionField[];
  visuals: string[];
  selected: boolean;
}
export interface SceneGraph {
  activeScene: string;
  scenes: { id: string; path: string; entry: boolean }[];
  subjects: SceneGraphSubject[];
  view: SceneGraphViewNode[];
  selection: { kind: "node" | "subject" | "scene"; id: string } | null;
}

/** Version 1 inspector extension: primitive values, runtime edits and read-only observations. */
export type InspectionField = {
  id: string;
  label: string;
  access: "runtime" | "readonly";
  unit: string;
} & (
  | { kind: "number"; value: number }
  | { kind: "boolean"; value: boolean }
  | { kind: "string"; value: string }
);
export interface InspectionSubject {
  id: string;
  name: string;
  fields: InspectionField[];
}
export interface RuntimeInspection extends RuntimeToken {
  paused: boolean;
  subjects: InspectionSubject[];
}
export interface RuntimeFieldEdit {
  /** Logical game identity, not SceneHierarchyNode.id or a render key. */
  subject: string;
  /** Declared field ID within the subject, not a JSON path or display label. */
  field: string;
  value: number | boolean | string;
}
export interface RuntimeInspectorAdapter {
  /** Pure projection of the provided snapshot; no live reads or GPU allocations. */
  describe(state: JsonValue): InspectionSubject[];
  /** Pure reducer; return a candidate logical state. replace() validates and commits it. */
  reduce(state: JsonValue, edit: RuntimeFieldEdit): JsonValue;
}

export type Vector3 = [number, number, number];
/** `globalThis.kaguraDevtools`, published by the engine for every running game. */
export interface EngineRunControl {
  apiVersion: 1;
  state(): { paused: boolean; pendingSteps: number; updates: number };
  /** Stops calling the game's update. Drawing continues. */
  pause(paused: boolean): void;
  /** Runs updates one per frame while paused. */
  step(count?: number): void;
}
export interface CameraPose {
  position: Vector3;
  target: Vector3;
}
export interface ViewCameraState {
  detached: boolean;
  /** The game's own camera at the last draw; null before it. */
  player: CameraPose | null;
  view: CameraPose | null;
}
/** `globalThis.kaguraDevtoolsCamera`, present once a game draws through
 * `devtools3d.view_camera`. */
export interface EngineViewCamera {
  apiVersion: 1;
  state(): ViewCameraState;
  detach(): void;
  attach(): void;
  orbit(yaw: number, pitch: number): void;
  fly(right: number, up: number, forward: number): void;
  pan(right: number, up: number): void;
  dolly(factor: number): void;
  focus(center: Vector3, radius?: number): void;
}
/** `globalThis.kaguraDevtoolsScene`, present once a game publishes a scene3d
 * snapshot. Positions are fractions of the image from its top left. */
export interface EngineSceneQueries {
  apiVersion: 1;
  pick(x: number, y: number): { path: string; distance: number }[];
  /** Projected box edges of the node and everything below it. */
  outline(path: string): [x1: number, y1: number, x2: number, y2: number][];
}
export interface RuntimeDevtools {
  run: EngineRunControl;
  camera: EngineViewCamera | null;
  scene: EngineSceneQueries | null;
}
/** One node of the engine's scene3d snapshot, in world space. Non-finite values are null. */
export interface RuntimeSceneNode {
  path: string;
  name: string;
  kind: "mesh" | "group";
  subject: string | null;
  position: Vector3;
  rotation: [number, number, number, number];
  scale: Vector3;
  box: {
    center: Vector3;
    half_extents: Vector3;
    rotation: [number, number, number, number];
  } | null;
  sphere: { center: Vector3; radius: number } | null;
}
export type FocusTarget =
  | { node: string }
  | { subject: string }
  | { center: Vector3; radius?: number };
/** `kagura.runtime.devtools`: works for any running game, with no session token. */
export interface RuntimeDevtoolsAPI {
  control: {
    state(): {
      playing: boolean;
      paused: boolean;
      canPause: boolean;
      canStep: boolean;
    };
    pause(): Promise<void>;
    resume(): Promise<void>;
    step(): Promise<void>;
  };
  camera: {
    state(): ViewCameraState;
    detach(): ViewCameraState;
    attach(): ViewCameraState;
    orbit(yaw: number, pitch: number): ViewCameraState;
    fly(right: number, up: number, forward: number): ViewCameraState;
    pan(right: number, up: number): ViewCameraState;
    dolly(factor: number): ViewCameraState;
    focus(target: FocusTarget): ViewCameraState;
  };
  pick(
    x: number,
    y: number,
  ): { node: string; subject: string | null; distance: number }[];
  node(id: string): RuntimeSceneNode | null;
}
