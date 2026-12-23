/**
 * One lively moment of each playkit game, as the lines its script reads.
 *
 * The frame VRT and the Pages thumbnails both show it, so a change that stops a
 * game from being played this far fails there. `script.mbt` lists the verbs; the
 * seed is 1.
 */
export const PLAYKIT_SCENES = {
  tower_defense: [
    "click start", "at 512 168", "at 224 168", "click call", "wait 1400",
    "at 224 216", "click call", "wait 1500", "click build_cannon", "at 512 216",
    "click call", "wait 1100", "click build_frost", "at 272 216", "click call", "wait 330",
  ],
};
