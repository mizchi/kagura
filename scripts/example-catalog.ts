import { join } from 'node:path';
import entries from '../examples/catalog.json' with { type: 'json' };
import { EXAMPLE_ROOT } from './example-dirs.ts';

/** Text of the picture card that the Pages gallery shows. */
export interface GalleryCard {
  order: number;
  dimension: string;
  genre: string;
  description: string;
  input: string;
  thumbnailAlt: string;
  /** Path of the page below the site root, when it is not `<id>/`. */
  playPath?: string;
}

/** An entry of `examples/catalog.json`. */
export interface CatalogEntry {
  id: string;
  title: string;
  category: string;
  kind: string;
  manifest: string;
  controls: string[];
  width: number;
  height: number;
  preview: string;
  purpose: string;
  gallery?: GalleryCard;
}

export const catalog: CatalogEntry[] = entries;
/** Catalog projects may be data-only. Moon module discovery remains separate for CI. */
export function catalogProjectDir(entry: Pick<CatalogEntry, 'id' | 'category' | 'manifest'>) {
  if (
    !['games', 'demos-2d', 'demos-3d', 'assets'].includes(entry.category) ||
    !/^[a-z][a-z0-9_]*$/.test(entry.id) ||
    !/^[a-zA-Z0-9_-]+\.kgrprj$/.test(entry.manifest)
  )
    throw Error('Invalid example catalog path');
  return join(EXAMPLE_ROOT.examples, entry.category, entry.id);
}
