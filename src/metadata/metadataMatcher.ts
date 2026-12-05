import {normalizedAnimeTitle, parseAnimeFilename} from '../media/animeFilename';
import type {ImportedMedia} from '../media/libraryState';
import type {AnimeSubject} from './animeModels';

export const ANIME_MATCHER_VERSION = 2;

export type ExactAnimeMatch = {
  query: string;
  parsed: ReturnType<typeof parseAnimeFilename>;
  subjects: AnimeSubject[];
  eligibleSubjects: AnimeSubject[];
};

function hashStringPair(value: string): string {
  let h1 = 0x811c9dc5;
  let h2 = 0x9e3779b1;
  for (let index = 0; index < value.length; index += 1) {
    const code = value.charCodeAt(index);
    h1 = (Math.imul(h1 + code, 0x01000193) % 0x100000000 + 0x100000000) % 0x100000000;
    h2 = (Math.imul(h2 + code + index, 0x85ebca6b) % 0x100000000 + 0x100000000) % 0x100000000;
  }
  return `${h1.toString(36)}_${h2.toString(36)}`;
}

/** Stable parsed identity for automatic decisions; ignores codec/group tag churn. */
export function animeMediaFingerprint(media: ImportedMedia): string {
  const parsed = parseAnimeFilename(media.name);
  const raw = JSON.stringify([
    normalizedAnimeTitle(parsed.title.trim()),
    parsed.season ?? 1,
    parsed.year ?? null,
    parsed.episode ?? null,
  ]);
  if (raw.length <= 160) return raw;
  return JSON.stringify([
    `#h:${hashStringPair(raw)}`,
    parsed.season ?? 1,
    parsed.year ?? null,
    parsed.episode ?? null,
  ]);
}

/** Compare only explicit title/name_cn/alias equality; fuzzy results remain review-only. */
export function exactAnimeMatches(
  media: ImportedMedia,
  subjects: AnimeSubject[],
): ExactAnimeMatch {
  const parsed = parseAnimeFilename(media.name);
  const query = parsed.title.trim();
  const normalizedQuery = normalizedAnimeTitle(query);
  const exactById = new Map<number, AnimeSubject>();
  if (normalizedQuery) {
    for (const subject of subjects) {
      if (subject.type !== 2) continue;
      const names = [subject.name, subject.nameCn, ...subject.aliases];
      if (names.some(name => normalizedAnimeTitle(name) === normalizedQuery)) {
        exactById.set(subject.id, subject);
      }
    }
  }
  const exact = [...exactById.values()];
  return {
    query,
    parsed,
    subjects: exact,
    eligibleSubjects: exact.filter(subject => passesYearCheck(parsed.year, subject) && passesSeasonCheck(parsed.season, subject) && passesEpisodeCheck(parsed.episode, subject)),
  };
}

export function passesEpisodeCheck(episode: number | undefined, subject: AnimeSubject): boolean {
  return episode === undefined || (subject.totalEpisodes !== null && episode <= subject.totalEpisodes);
}

export function passesYearCheck(year: number | undefined, subject: AnimeSubject): boolean {
  if (year === undefined) return true;
  const match = /(?:19|20)\d{2}/.exec(subject.date);
  return match !== null && Number(match[0]) === year;
}

function passesSeasonCheck(season: number | undefined, subject: AnimeSubject): boolean {
  const requested = season ?? 1;
  const subjectSeasons = [subject.name, subject.nameCn, ...subject.aliases]
    .map(extractSeason)
    .filter((value): value is number => value !== null);
  if (subjectSeasons.some(value => value !== requested)) return false;
  // Later local seasons must have explicit corresponding evidence in the
  // Bangumi title/aliases; a plain same-title entry is too ambiguous to auto-link.
  return requested <= 1 || subjectSeasons.includes(requested);
}

function extractSeason(value: string): number | null {
  const chinese = /第\s*([一二三四五六七八九十\d]{1,3})\s*[季期]/.exec(value);
  if (chinese) {
    const number = parseSeasonNumber(chinese[1]);
    if (number !== null) return number;
  }
  const patterns = [
    /\bseason\s*(\d{1,2})\b/i,
    /\b(\d{1,2})(?:st|nd|rd|th)\s*season\b/i,
    /\bS(\d{1,2})(?=\b|E)/i,
  ];
  for (const pattern of patterns) {
    const match = pattern.exec(value);
    if (match) return Number(match[1]);
  }
  return null;
}

function parseSeasonNumber(value: string): number | null {
  if (/^\d+$/.test(value)) return Number(value);
  const digits: Record<string, number> = {
    一: 1, 二: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9,
  };
  if (value === '十') return 10;
  if (value.startsWith('十')) return 10 + (digits[value.slice(1)] ?? 0);
  if (value.endsWith('十')) return (digits[value.slice(0, -1)] ?? 1) * 10;
  const [tens, ones] = value.split('十');
  if (ones !== undefined) return (digits[tens] ?? 1) * 10 + (digits[ones] ?? 0);
  return digits[value] ?? null;
}
