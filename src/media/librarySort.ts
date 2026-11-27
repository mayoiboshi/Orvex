import type { ImportedMedia } from './libraryState';
import { naturalCompare } from './naturalCompare';

export type LibrarySortField = 'added' | 'name';
export { naturalCompare };

/** Return a stable sorted copy; equal names preserve the incoming catalog order. */
export function sortLibraryMedia(
  media: ImportedMedia[],
  field: LibrarySortField = 'added',
  descending: boolean = field === 'added',
): ImportedMedia[] {
  return media
    .map((item, index) => ({ item, index }))
    .sort((left, right) => {
      const primary =
        field === 'added'
          ? compareNumbers(left.item.importedAtMs, right.item.importedAtMs)
          : naturalCompare(left.item.name, right.item.name);
      const ordered = descending ? -primary : primary;
      return ordered || left.index - right.index;
    })
    .map(entry => entry.item);
}

function compareNumbers(a: number, b: number): number {
  return a < b ? -1 : a > b ? 1 : 0;
}
