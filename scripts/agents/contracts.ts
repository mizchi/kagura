import { AgentError } from './errors.ts';

export interface Choice {id:string;label:string;action:{kind:string;[key:string]:unknown}}
export interface Observation {schemaVersion:2;revision:number;phase:string;terminal:boolean;choices:Choice[];[key:string]:unknown}
export interface Decision {choiceId:string;confidence:number;probabilities:Record<string,number>;model:string;usage:{inputTokens:number;outputTokens:number};elapsedMs:number;attempts:number}

export const validProbability = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 1;
export const validCount = (value: number): boolean => Number.isSafeInteger(value) && value >= 0;

/** Validate before state mutation and retain only the public decision contract.
 * Provider-specific extras never cross into the game or its evidence logs. */
export function validateDecision(decision: Decision, observation: Observation): Decision {
  const ids = observation.choices.map(c => c.id);
  const p = decision?.probabilities;
  if (!ids.includes(decision?.choiceId) || !validProbability(decision.confidence) ||
      !p || typeof p !== 'object' || Array.isArray(p) || Object.keys(p).length !== ids.length ||
      ids.some(id => !validProbability(p[id])) || Math.abs(Object.values(p).reduce((sum, n) => sum + n, 0) - 1) > 0.05 ||
      typeof decision.model !== 'string' || !decision.model ||
      !validCount(decision.usage?.inputTokens) || !validCount(decision.usage?.outputTokens) ||
      !validCount(decision.elapsedMs) || !validCount(decision.attempts) || decision.attempts > 6) {
    throw new AgentError('invalid_response');
  }
  return { choiceId: decision.choiceId, confidence: decision.confidence,
    probabilities: Object.fromEntries(ids.map(id => [id, p[id]])), model: decision.model,
    usage: { inputTokens: decision.usage.inputTokens, outputTokens: decision.usage.outputTokens },
    elapsedMs: decision.elapsedMs, attempts: decision.attempts };
}
