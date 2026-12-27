// MoonBit foreign library, resolved by scripts/build-fx-builder.ts at bundle time.
declare module "kagura-fx-builder" {
  export type Effect = { readonly effect: unique symbol };
  export function createCompiler(): (raw: string, accept: (effect: Effect) => void) => string;
  export function projectJSON(effect: Effect): string;
  export function recipeJSON(effect: Effect): string;
  export function presetJSON(index: number): string;
  export function variation(source: string, seed: number): string;
  export function paint(
    effect: Effect,
    frame: number,
    rect: (x: number, y: number, width: number, color: number, alpha: number) => void,
  ): void;
}
