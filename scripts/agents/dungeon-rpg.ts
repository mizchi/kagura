// Types of the FATHOM agent in examples/games/dungeon_rpg/agent, which is still JavaScript.
import type { ExperienceEvent } from '../../game/experience/index.mjs';
import type { Document } from '../../game/master-data/contract.mjs';
import type { Feedback } from '../balance/experience.ts';
import type { Decision, Observation } from './contracts.ts';
import type { ChooseOptions } from './jev.ts';

export interface DungeonObservation extends Observation {
  state: { floor: number; hasSeal: boolean; party: Array<{ hp: number; maxHp: number }> };
}

/** The telemetry recorded since the previous read. */
export interface ExperienceBatch {
  version: 1; firstSequence: number; lastSequence: number;
  /** Older events were discarded before they were read. */
  dropped: boolean;
  events: ExperienceEvent[];
}

/** The rules a run is played with. */
export interface DungeonConfig { seed?: number; balance?: Record<string, number>; masterData?: Document }

export interface DungeonRunStart {
  type: 'run_start'; schemaVersion: 1; game: string; engineVersion: number;
  seed: number; masterData: Document; balance: Record<string, number>; model: string; startedAt: string;
  observation: DungeonObservation; experienceVersion?: 1; experience?: ExperienceBatch;
}
export interface DungeonDecision {
  type: 'decision'; schemaVersion: 1; index: number; source: 'automatic' | 'model'; revision: number;
  choiceId: string; decision: Decision; before: DungeonObservation; after: DungeonObservation; experience?: ExperienceBatch;
}
export interface DungeonRunEnd {
  type: 'run_end'; schemaVersion: 1; status: 'victory' | 'defeat' | 'returned' | 'limit' | 'error';
  decisions: number; modelDecisions: number; observation: DungeonObservation;
  usage: { inputTokens: number; outputTokens: number; requests: number }; elapsedMs: number;
  limitReason?: 'decisions' | 'time' | 'requests' | 'interrupted'; error?: { code: string };
}
/** One line of a JSONL trace. */
export type DungeonRecord = DungeonRunStart | DungeonDecision | DungeonRunEnd;

/** A headless game or a browser page. */
export interface DungeonSession {
  observe(): DungeonObservation | Promise<DungeonObservation>;
  masterData(): Document | Promise<Document>;
  experience?(after?: number): ExperienceBatch | Promise<ExperienceBatch>;
  step(command: { revision: number; choiceId: string }): DungeonObservation | Promise<DungeonObservation>;
}
export interface HeadlessDungeonSession extends DungeonSession {
  observe(): DungeonObservation;
  feedback(): Feedback;
}
/** What agent/headless.mjs exports. */
export interface HeadlessDungeon { createHeadlessSession(config?: DungeonConfig): HeadlessDungeonSession }

export interface DungeonRunOptions extends DungeonConfig {
  session: DungeonSession;
  choose(observation: DungeonObservation, options: ChooseOptions): Decision | Promise<Decision>;
  maxDecisions?: number; maxSeconds?: number; model?: string; signal?: AbortSignal;
  onRecord?(record: DungeonRecord): unknown;
  /** API requests sent so far, retries included. */
  requestCount?(): number;
}
/** What agent/runner.mjs exports. */
export interface DungeonRunner {
  /** An error is recorded and thrown, so a returned run never has the status "error". */
  runAgent(options: DungeonRunOptions): Promise<DungeonRunEnd & { status: Exclude<DungeonRunEnd['status'], 'error'> }>;
  replayRecords(records: DungeonRecord[], options?: { session?: DungeonSession; signal?: AbortSignal }):
    Promise<DungeonRunEnd & { replayed: true }>;
}
