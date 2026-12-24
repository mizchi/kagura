/** One game being played: the script, the pointer and keys it holds, its history. */
declare const playtest: unique symbol;
export interface Playtest { readonly [playtest]: true }

/** Which protocol era the client speaks. */
declare const mcpServer: unique symbol;
export interface McpServer { readonly [mcpServer]: true }

/** JSON text of `ui`, `scene`, `state`, `fields`, `tick` or `viewport`; "" when unpublished. */
export type ReadSource = (source: string) => string;
/** "" when the field was changed, else why not. */
export type EditField = (subject: string, field: string, value: number) => string;

export function createRandom(seed: number): () => number;
export function createPlaytest(width: number, height: number): Playtest;
export function beginScript(playtest: Playtest, lines: string[], read: ReadSource): void;
/** The input for the next tick as JSON, or "" when the script is over. */
export function nextInput(playtest: Playtest, read: ReadSource, edit: EditField): string;
export function recordCrash(playtest: Playtest, message: string): void;
export function stopScript(playtest: Playtest, message: string): void;
/** JSON of a `ScriptReport`. */
export function scriptReport(playtest: Playtest, read: ReadSource): string;
export function scriptHistory(playtest: Playtest): string[];
/** The same report as text. A `log` array added by the host is printed too. */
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
  log?: string[];
}

export function createMcpServer(version: string): McpServer;
/** JSON of an `McpReaction` for one line of input. */
export function receiveMcp(server: McpServer, line: string): string;
export function mcpToolResult(server: McpServer, id: string, modern: boolean, content: string, failed: boolean): string;

export type McpReaction =
  | {do: 'reply'; message: object}
  | {do: 'ignore'}
  | {do: 'cancel'; id: string | number}
  | {do: 'call'; id: string | number; modern: boolean; tool: string; arguments: Record<string, unknown>};
