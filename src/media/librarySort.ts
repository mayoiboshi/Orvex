import type { ImportedMedia } from './libraryState';

export type LibrarySortField = 'added' | 'name';

/** Compare digit runs as unbounded decimal strings, matching Flutter naturalCompare. */
export function naturalCompare(a: string, b: string): number {
  const left = a.toLowerCase().match(/\d+|\D+/g) ?? [];
  const right = b.toLowerCase().match(/\d+|\D+/g) ?? [];
  const sharedLength = Math.min(left.length, right.length);

  for (let index = 0; index < sharedLength; index += 1) {
    const x = left[index];
    const y = right[index];
    let result: number;
    if (/^\d/.test(x) && /^\d/.test(y)) {
      const normalizedX = x.replace(/^0+(?=\d)/, '');
      const normalizedY = y.replace(/^0+(?=\d)/, '');
      result = compareNumbers(normalizedX.length, normalizedY.length);
      if (result === 0) result = compareText(normalizedX, normalizedY);
    } else {
      result = compareText(x, y);
    }
    if (result !== 0) return result;
  }

  const lengthResult = compareNumbers(left.length, right.length);
  return lengthResult === 0 ? compareText(a, b) : lengthResult;
}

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

function compareText(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}
