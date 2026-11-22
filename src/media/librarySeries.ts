import { normalizedAnimeTitle, parseAnimeFilename } from './animeFilename';
import { naturalCompare } from './librarySort';
import type { ImportedMedia } from './libraryState';

export type LibraryWork = {
  key: string;
  title: string;
  episodeBased: boolean;
  season?: number;
  year?: number;
  files: ImportedMedia[];
  representative: ImportedMedia;
  latestImportedAtMs: number;
};

/**
 * Build display-only works from filenames. Media UUIDs remain the identity for
 * playback and history; ambiguous or non-episodic rows always remain files.
 */
export function groupLibraryWorks(media: ImportedMedia[]): LibraryWork[] {
  const works = new Map<string, LibraryWork>();

  for (const item of media) {
    const parsed = parseAnimeFilename(item.name);
    const title = parsed.title.trim();
    const season =
      parsed.season !== undefined && parsed.season > 1
        ? parsed.season
        : undefined;
    const episodeBased =
      parsed.episode !== undefined &&
      title.length > 0 &&
      hasExplicitEpisodeSyntax(item.name);
    const key = episodeBased
      ? `series:${normalizedAnimeTitle(title)}:season=${season ?? ''}:year=${
          parsed.year ?? ''
        }`
      : `file:${item.id}`;
    const existing = works.get(key);
    if (existing) {
      existing.files.push(item);
      if (item.importedAtMs > existing.latestImportedAtMs) {
        existing.representative = item;
        existing.latestImportedAtMs = item.importedAtMs;
      }
      continue;
    }

    works.set(key, {
      key,
      title: episodeBased ? title : item.name.replace(/\.[a-z0-9]{2,5}$/i, ''),
      episodeBased,
      season,
      year: parsed.year,
      files: [item],
      representative: item,
      latestImportedAtMs: item.importedAtMs,
    });
  }

  return [...works.values()].map(work => ({
    ...work,
    files: work.files.slice().sort((a, b) => {
      const first = parseAnimeFilename(a.name);
      const second = parseAnimeFilename(b.name);
      if (
        first.episode !== undefined &&
        second.episode !== undefined &&
        first.episode !== second.episode
      ) {
        return first.episode - second.episode;
      }
      const byName = naturalCompare(a.name, b.name);
      return byName || a.id.localeCompare(b.id);
    }),
  }));
}

function hasExplicitEpisodeSyntax(filename: string): boolean {
  const basename = (filename.split(/[\\/]/).pop() ?? filename)
    .replace(/\.[a-z0-9]{2,5}$/i, '')
    .replaceAll('【', '[')
    .replaceAll('】', ']');
  return (
    /\bS\d{1,2}\s*E\d{1,4}(?:v\d)?\b/i.test(basename) ||
    /\[(?:\d{1,4}(?:v\d+)?|S\d{1,2}E\d{1,4})\]/i.test(basename) ||
    /\bEP?\s*\d{1,4}(?:v\d)?\b/i.test(basename) ||
    /第\s*\d{1,4}\s*[集话話]/.test(basename) ||
    /\s+-\s*\d{1,4}(?:v\d)?(?=\s|$|[-[(])/i.test(basename)
  );
}

export function sortLibraryWorks(
  works: LibraryWork[],
  field: 'added' | 'name',
  descending: boolean,
): LibraryWork[] {
  return works
    .map((work, index) => ({ work, index }))
    .sort(
      (
        { work: left, index: leftIndex },
        { work: right, index: rightIndex },
      ) => {
        const primary =
          field === 'added'
            ? compare(left.latestImportedAtMs, right.latestImportedAtMs)
            : naturalCompare(left.title, right.title);
        const ordered = descending ? -primary : primary;
        return ordered || leftIndex - rightIndex;
      },
    )
    .map(entry => entry.work);
}

function compare(left: number, right: number): number {
  return left < right ? -1 : left > right ? 1 : 0;
}
