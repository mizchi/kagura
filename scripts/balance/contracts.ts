export interface Parameter {name:string; min:number; max:number; step:number; initial:number}
export interface Selector {cohort:string; metric:string}
export interface Goal extends Selector {axis?:'challenge'|'pacing'|'agency'|'feedback'|'guardrail'; subtract?:Selector; min:number; max:number; scale:number; weight:number}
export interface Guard extends Selector {min?:number; max?:number}
export interface ReviewQuestion {id:string; question:string; evidence:'trace'|'rendered'|'human'}
export interface Experiment {
  schemaVersion:1; game:string; gameVersion?:number; parameters:Parameter[]; policies:string[]; seats:string[];
  trainSeeds:number[]; validationSeeds:number[]; goals:Goal[];
  guards?:Guard[];
  review?:ReviewQuestion[];
}
export type Params=Record<string,number>;
export interface TrialInput {
  params:Readonly<Params>; seed:number; policy:string; seat:string; signal?:AbortSignal;
}
export interface Trial {
  status:'victory'|'defeat'|'draw'|'returned'|'limit'; metrics:Record<string,number>;
}
export interface GameAdapter {
  experiment:Experiment;
  runTrial(input:TrialInput):Promise<Trial>|Trial;
}

/** A trial and the cohort it counts for. */
export interface CohortTrial extends Trial {policy:string; seat:string}
/** One policy, or one policy at one seat ("policy@seat"), averaged over its trials. */
export interface Cohort {
  count:number; winRate:number; winInterval:[number,number]; completionRate:number; drawRate:number;
  /** Every metric the game reports. */
  [metric:string]:number|[number,number];
}
export interface CohortReport {valid:boolean; cohorts:Record<string,Cohort>}
export interface CheckedReport extends CohortReport {violations:Array<Guard & {value:number}>}
