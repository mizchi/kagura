/** Serialized ParseReply. Keeps MoonBit enums private to the implementation. */
export function parseCli(argv: string[]): string;
export function helpText(): string;
export function scaffoldFiles(name: string, template: '2d' | '3d'): string;
export function starterFiles(name: string): string;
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
  | {ok: true; command: 'new'; directory: string; template: '2d' | '3d'; link: string | null}
  | {ok: true; command: 'new'; directory: string; starter: true; link: string | null}
  | {ok: true; command: 'new'; directory: string; factory: string}
  | {ok: true; command: 'play'; project: string | null; lines: string[]; seed: number; start: string | null;
     store: string | null; browser: boolean; url: string | null; build: boolean}
  | {ok: true; command: 'help'; topic: string | null}
  | {ok: true; command: 'dev'; project: string | null; port: number | null; host: string}
  | {ok: true; command: 'build'; project: string | null; outDir: string | null}
  | {ok: true; command: 'studio'; port: number | null; host: string}
  | ({ok: true; command: 'capture'} & BrowserOptions)
  | ({ok: true; command: 'profile'} & BrowserOptions)
  | {ok: true; command: 'scene3d'; operation: 'check' | 'distance' | 'overlaps' | 'raycast';
     snapshot: string; paths: string[]; from: [number, number, number] | null;
     direction: [number, number, number] | null; allow: string[]; tolerance: number | null; json: boolean};
