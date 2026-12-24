/** Serialized ParseReply. Keeps MoonBit enums private to the implementation. */
export function parseCli(argv: string[]): string;
export function helpText(): string;
export function scaffoldFiles(name: string): string;
export function factoryFiles(name: string, kit: string): string;
export function projectName(directory: string, currentDirectory: string): string;

export interface BrowserOptions {
  url: string;
  output: string | null;
  viewport: {width: number; height: number};
  headed: boolean;
  timeout: number;
  samples: number;
  targetFps: number;
  profileMs: number;
  warmupMs: number;
}

export type ParseReply =
  | {ok: false; error: string}
  | {ok: true; command: 'new'; directory: string; factory?: string; starter?: true}
  | {ok: true; command: 'help'; topic: string | null}
  | {ok: true; command: 'dev'; project: string | null; port: number | null; host: string}
  | {ok: true; command: 'build'; project: string | null; outDir: string | null}
  | {ok: true; command: 'studio'; port: number | null; host: string}
  | ({ok: true; command: 'capture' | 'profile'} & BrowserOptions)
  | {ok: true; command: 'scene3d'; operation: 'check' | 'distance' | 'overlaps' | 'raycast';
     snapshot: string; paths: string[]; from: [number, number, number] | null;
     direction: [number, number, number] | null; allow: string[]; tolerance: number | null; json: boolean}
  | {ok: true; command: 'play'; project: string | null; script: string[]; file: string | null; exact: boolean;
     seed: number | null; width: number | null; height: number | null; initialState: string | null;
     screenshot: string | null; observe: {source: 'ui' | 'state' | 'scene' | 'fields'; path: string} | null;
     save: string | null; build: boolean; json: boolean}
  | {ok: true; command: 'mcp'};
