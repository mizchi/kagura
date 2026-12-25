// The MoonBit builds that scripts import. `_build` is not checked in, so type
// checking may run without it. When a build is present, its own .d.ts is used.

declare module "*/game/balance/_build/js/release/build/host/host.js" {
  /** Arguments and results are JSON; `search` is an opaque MoonBit value. */
  export function create(initial: string, sigma: number, seed: number): unknown;
  export function ask(search: unknown): string;
  export function tell(search: unknown, fitness: string): string;
}

declare module "*/examples/games/card_game/_build/js/release/build/mizchi/card_game/agent_host/agent_host.js" {
  /** The trial as JSON. */
  export function balance_trial(seed: number, policy: string, hp_scale: number, player_hp: number): string;
}
