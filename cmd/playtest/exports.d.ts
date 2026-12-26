/** One game being played: the script, the pointer and keys it holds, its history. */
declare const playtest: unique symbol;
export interface Playtest { readonly [playtest]: true }

/** Which protocol era the client speaks. */
declare const mcpServer: unique symbol;
export interface McpServer { readonly [mcpServer]: true }

/**
 * JSON text of `ui`, `scene`, `state`, `fields`, `tick`, `viewport`, `passing`,
 * `sounds`, `problems` or `cutscene`; "" when unpublished.
 */
export type ReadSource = (source: string) => string;
/** "" when the field was changed, else why not. */
export type EditField = (subject: string, field: string, value: number) => string;

/** "" when a picture of this moment was taken for the file, else why not. */
export type TakePicture = (file: string) => string;

export function createRandom(seed: number): () => number;
export function createPlaytest(width: number, height: number): Playtest;
export function beginScript(playtest: Playtest, lines: string[], read: ReadSource): void;
/** The input for the next tick as JSON, or "" when the script is over. */
export function nextInput(playtest: Playtest, read: ReadSource, edit: EditField, shoot: TakePicture): string;
export function recordCrash(playtest: Playtest, message: string): void;
export function stopScript(playtest: Playtest, message: string): void;
/** JSON of a `ScriptReport`. */
export function scriptReport(playtest: Playtest, read: ReadSource): string;
export function scriptHistory(playtest: Playtest): string[];
/** The same report as text. `log` and `pictures` added by the host are printed too. */
export function reportText(report: string): string;
/** What the game shows now, as JSON to give to `compareGames` later. */
export function gameFacts(read: ReadSource): string;
/** What changed between two of those as text, or "". */
export function compareGames(before: string, after: string): string;
export function describeGame(read: ReadSource, source: string, path: string): string;

export interface ScriptReport {
  ok: boolean;
  tick: number;
  problem: {line: number; text: string; message: string} | null;
  notes: string[];
  changes: string[];
  hidden_changes: number;
  /** Sounds asked for since the last report, as `Coin x3`. */
  sounds: string[];
  /** What the game itself finds wrong with its screen. */
  screen_problems: string[];
  /** Those that `storyboard` lines made. */
  storyboards: Storyboard[];
  pictures?: string[];
  log?: string[];
}

/** The scene from its beginning to its end, one panel for every shot or line. */
export interface Storyboard {
  folder: string;
  /** The folder of an earlier one to show next to it, or "". */
  beside: string;
  /** Whether the scene was played to its end. */
  complete: boolean;
  /** What waits for its finished version: `stand_ins` of the state, and of the panels. */
  stand_ins: string[];
  /** `stand_ins` of a panel is about its line: "line" for a draft, "voice name" for a voice to be recorded. */
  panels: {picture: string; scene: string; shot: number; by: string; text: string; stand_ins: string[]; ticks: number}[];
}
/**
 * What a script writes, as JSON:
 * `{"shots": ["a.png"], "storyboards": [{"folder": "b", "beside": ""}]}`.
 */
export function scriptOutputs(lines: string[]): string;
/**
 * A page of a storyboard, both given as JSON whose panels have the picture as a
 * URL in `src`. `before` may be "". The answer is "" when one cannot be read.
 */
export function storyboardPage(board: string, before: string): string;

export function createMcpServer(version: string): McpServer;
/** JSON of an `McpReaction` for one line of input. */
export function receiveMcp(server: McpServer, line: string): string;
export function mcpToolResult(server: McpServer, id: string, modern: boolean, content: string, failed: boolean): string;

export type McpReaction =
  | {do: 'reply'; message: object}
  | {do: 'ignore'}
  | {do: 'cancel'; id: string | number}
  | {do: 'call'; id: string | number; modern: boolean; tool: string; arguments: Record<string, unknown>};
