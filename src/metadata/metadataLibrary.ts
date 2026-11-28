import {animeDisplayTitle, parseAnimeFilename, normalizedAnimeTitle} from '../media/animeFilename';
import {naturalCompare} from '../media/librarySort';
import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from './animeModels';
import {ANIME_MATCHER_VERSION, animeMediaFingerprint} from './metadataMatcher';

export type AnimeLibraryWork = {
  key: string;
  origin: 'bangumi' | 'local';
  title: string;
  subject: AnimeSubject | null;
  episodeBased: boolean;
  files: ImportedMedia[];
  representative: ImportedMedia;
  latestImportedAtMs: number;
  seasons: number[];
};

export type RecentAnimeWork = {
  key: string;
  kind: 'bangumi' | 'local' | 'media';
  title: string;
  subject: AnimeSubject | null;
  files: ImportedMedia[];
  representative: ImportedMedia;
  latestImportedAtMs: number;
  posterUrl: string | null;
};

/** Return only a saved, type-2 match that is still valid for the current filename. */
export function getConfirmedAnimeSubject(
  media: ImportedMedia,
  records: Record<string, AnimeMetadataRecord>,
): AnimeSubject | null {
  const record = records[media.id];
  if (record?.status !== 'matched' || record.subject?.type !== 2) return null;
  if (record.manual) return record.subject;
  if (record.matcherVersion !== ANIME_MATCHER_VERSION) return null;
  if (record.mediaFingerprint !== animeMediaFingerprint(media)) return null;
  const title = parseAnimeFilename(media.name).title.trim();
  if (!title) return null;
  return normalizedAnimeTitle(record.query) === normalizedAnimeTitle(title)
    ? record.subject : null;
}

/** Subject-backed by default; optional local display groups never change media identity. */
export function buildAnimeLibraryWorks(
  media: ImportedMedia[],
  records: Record<string, AnimeMetadataRecord>,
  options: {groupLocalEpisodes?: boolean} = {},
): AnimeLibraryWork[] {
  media = uniqueMedia(media);
  const eligibleBySubject = new Map<number, {subject: AnimeSubject; files: ImportedMedia[]}>();
  const confirmedByMedia = new Map<string, AnimeSubject>();
  for (const item of media) {
    const subject = getConfirmedAnimeSubject(item, records);
    if (!subject) continue;
    confirmedByMedia.set(item.id, subject);
    if (!isSeriesSuitable(item, subject, records[item.id]?.manual === true)) continue;
    const existing = eligibleBySubject.get(subject.id);
    if (existing) existing.files.push(item);
    else eligibleBySubject.set(subject.id, {subject, files: [item]});
  }

  const consumed = new Set<string>();
  const works: AnimeLibraryWork[] = [];
  for (const [subjectId, group] of eligibleBySubject) {
    const representative = latestFile(group.files);
    const files = sortEpisodeFiles(group.files);
    files.forEach(item => consumed.add(item.id));
    works.push(createWork(`bangumi:${subjectId}`, 'bangumi', group.subject.nameCn || group.subject.name, group.subject, true, files, representative));
  }
  if (options.groupLocalEpisodes) {
    for (const group of collectLocalEpisodeGroups(media, consumed, confirmedByMedia)) {
      works.push(createWork(group.key, 'local', group.title, null, true, group.files));
    }
  }
  for (const item of media) {
    if (consumed.has(item.id)) continue;
    const subject = confirmedByMedia.get(item.id) ?? null;
    const localTitle = animeDisplayTitle(item.name);
    works.push(createWork(`file:${item.id}`, subject ? 'bangumi' : 'local', subject ? subject.nameCn || subject.name : localTitle, subject, false, [item]));
  }
  return works;
}

/** Build recent cards from the whole library before sorting and applying the eight-card cap. */
export function buildRecentWorks(
  media: ImportedMedia[],
  records: Record<string, AnimeMetadataRecord>,
  limit = 8,
  options: {groupLocalEpisodes?: boolean} = {},
): RecentAnimeWork[] {
  media = uniqueMedia(media);
  const grouped = new Map<number, {subject: AnimeSubject; files: ImportedMedia[]}>();
  const confirmedByMedia = new Map<string, AnimeSubject>();
  const usedIds = new Set<string>();
  for (const item of media) {
    const subject = getConfirmedAnimeSubject(item, records);
    if (!subject) continue;
    confirmedByMedia.set(item.id, subject);
    if (!isSeriesSuitable(item, subject, records[item.id]?.manual === true)) continue;
    const group = grouped.get(subject.id);
    if (group) group.files.push(item);
    else grouped.set(subject.id, {subject, files: [item]});
    usedIds.add(item.id);
  }

  const rows: RecentAnimeWork[] = [];
  for (const [subjectId, group] of grouped) {
    const representative = latestFile(group.files);
    const files = sortEpisodeFiles(group.files);
    rows.push({
      key: `bangumi:${subjectId}`,
      kind: 'bangumi',
      title: group.subject.nameCn || group.subject.name,
      subject: group.subject,
      files,
      representative,
      latestImportedAtMs: representative.importedAtMs,
      posterUrl: allowedBangumiPosterUrl(group.subject.posterUrl),
    });
  }
  if (options.groupLocalEpisodes) {
    for (const group of collectLocalEpisodeGroups(media, usedIds, confirmedByMedia)) {
      const representative = latestFile(group.files);
      rows.push({
        key: group.key,
        kind: 'local',
        title: group.title,
        subject: null,
        files: group.files,
        representative,
        latestImportedAtMs: representative.importedAtMs,
        posterUrl: null,
      });
    }
  }
  for (const item of media) {
    if (usedIds.has(item.id)) continue;
    const subject = confirmedByMedia.get(item.id) ?? null;
    rows.push({
      key: `media:${item.id}`,
      kind: 'media',
      title: subject ? subject.nameCn || subject.name : animeDisplayTitle(item.name),
      subject,
      files: [item],
      representative: item,
      latestImportedAtMs: item.importedAtMs,
      posterUrl: allowedBangumiPosterUrl(subject?.posterUrl ?? null),
    });
  }
  return rows
    .map((row, index) => ({row, index}))
    .sort((left, right) => right.row.latestImportedAtMs - left.row.latestImportedAtMs || left.index - right.index)
    .slice(0, Math.max(0, limit))
    .map(({row}) => row);
}

/** Filename/local title search plus confirmed Bangumi names and aliases. */
export function filterAnimeLibraryMedia(
  media: ImportedMedia[],
  history: PlaybackRecord[],
  query: string,
  onlyUnplayed: boolean,
  records: Record<string, AnimeMetadataRecord>,
): ImportedMedia[] {
  const needle = query.trim().toLocaleLowerCase();
  const played = onlyUnplayed ? new Set(history.map(item => item.mediaId)) : null;
  return uniqueMedia(media).filter(item => {
    if (played?.has(item.id)) return false;
    if (!needle) return true;
    const subject = getConfirmedAnimeSubject(item, records);
    const searchText = [item.name, animeDisplayTitle(item.name), ...(subject ? [subject.name, subject.nameCn, ...subject.aliases] : [])]
      .join(' ').toLocaleLowerCase();
    return searchText.includes(needle);
  });
}

export function sortAnimeLibraryWorks(
  works: AnimeLibraryWork[],
  field: 'added' | 'name',
  descending: boolean,
): AnimeLibraryWork[] {
  return works.map((work, index) => ({work, index})).sort((left, right) => {
    const primary = field === 'added'
      ? compare(left.work.latestImportedAtMs, right.work.latestImportedAtMs)
      : naturalCompare(left.work.title, right.work.title);
    return (descending ? -primary : primary) || left.index - right.index;
  }).map(entry => entry.work);
}

export function allowedBangumiPosterUrl(value: string | null): string | null {
  if (!value) return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && url.hostname === 'lain.bgm.tv' ? url.toString() : null;
  } catch {
    return null;
  }
}

export function allowedMetadataImageUrl(
  value: string | null,
  customImageBaseUrl?: string | null,
): string | null {
  if (!value) return null;
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:') return null;
    if (
      url.hostname === 'lain.bgm.tv' ||
      url.hostname === 'image.tmdb.org' ||
      url.hostname === 'media.themoviedb.org'
    ) {
      return url.toString();
    }
    if (customImageBaseUrl) {
      try {
        const customUrl = new URL(customImageBaseUrl);
        if (customUrl.protocol === 'https:' && customUrl.hostname && url.hostname === customUrl.hostname) {
          return url.toString();
        }
      } catch {
        return null;
      }
    }
    return null;
  } catch {
    return null;
  }
}

function isSeriesSuitable(media: ImportedMedia, subject: AnimeSubject, manual: boolean): boolean {
  const parsed = parseAnimeFilename(media.name);
  if (!parsed.title.trim()) return false;
  if (/电影|剧场版|movie|film/i.test(subject.platform)) return false;
  if (!hasExplicitEpisodeSyntax(media.name)) return false;
  if (subject.totalEpisodes !== null) return subject.totalEpisodes > 1;
  return manual && /\btv\b|电视/i.test(subject.platform);
}

function collectLocalEpisodeGroups(
  media: ImportedMedia[],
  consumed: Set<string>,
  confirmedByMedia: Map<string, AnimeSubject>,
): Array<{key: string; title: string; files: ImportedMedia[]}> {
  const localBuckets = new Map<string, {title: string; files: ImportedMedia[]; episodes: Set<number>; ambiguous: boolean}>();
  for (const item of media) {
    if (consumed.has(item.id) || confirmedByMedia.has(item.id)) continue;
    const parsed = parseAnimeFilename(item.name);
    if (!parsed.title || !hasExplicitEpisodeSyntax(item.name) || parsed.episode === undefined ||
        !Number.isInteger(parsed.episode) || parsed.episode <= 0 || parsed.season === 0 ||
        /剧场版|劇場版|电影|電影|特别篇|特別篇|特典|总集篇|總集篇|(?:^|[^a-z])(?:movie|film|special|ova|oad|sp|extra|extras)(?=$|[^a-z])/i.test(item.name)) continue;
    // Keep punctuation and language intact. This is display grouping, not metadata matching.
    const title = parsed.title.trim().replace(/\s+/g, ' ');
    const years = [...new Set(item.name.match(/\b(?:19|20)\d{2}\b/g) ?? [])];
    if (years.length > 1) continue;
    const year = parsed.year ?? (years.length === 1 ? Number(years[0]) : null);
    // Reference rows may carry transient folder access; it must not change a work's key.
    const root = item.sourceKind === 'folder' ? item.folderRootId ?? item.relativePath.split('/')[1] : undefined;
    const scope = root && item.folderPath
      ? ['folder', root, item.folderPath.split('/').slice(0, -1).join('/')]
      : ['unscoped'];
    const key = `local-episodes:${encodeURIComponent(JSON.stringify([scope, title.toLowerCase(), parsed.season ?? null, year]))}`;
    const bucket = localBuckets.get(key) ?? {title, files: [], episodes: new Set<number>(), ambiguous: false};
    bucket.ambiguous ||= bucket.episodes.has(parsed.episode);
    bucket.episodes.add(parsed.episode);
    bucket.files.push(item);
    localBuckets.set(key, bucket);
  }
  const groups: Array<{key: string; title: string; files: ImportedMedia[]}> = [];
  for (const [key, bucket] of localBuckets) {
    if (bucket.ambiguous || bucket.episodes.size < 2) continue;
    const files = sortEpisodeFiles(bucket.files);
    files.forEach(item => consumed.add(item.id));
    groups.push({key, title: bucket.title, files});
  }
  return groups;
}

function hasExplicitEpisodeSyntax(filename: string): boolean {
  const basename = (filename.split(/[\\/]/).pop() ?? filename)
    .replace(/\.[a-z0-9]{2,5}$/i, '')
    .replaceAll('【', '[')
    .replaceAll('】', ']')
    .replaceAll('_', ' ');
  return (
    /\bS\d{1,2}\s*E\d{1,4}(?:v\d)?\b/i.test(basename) ||
    /\[(?:\d{1,4}(?:v\d+)?|S\d{1,2}E\d{1,4})\]/i.test(basename) ||
    /\bEP?\s*\d{1,4}(?:v\d)?\b/i.test(basename) ||
    /第\s*\d{1,4}\s*[集话話]/.test(basename) ||
    /\s+0\d{2,3}(?:v\d)?(?=\s|$|[-[(])/i.test(basename) ||
    /\s+-\s*\d{1,4}(?:v\d)?(?=\s|$|[-[(])/i.test(basename)
  );
}

function sortEpisodeFiles(files: ImportedMedia[]): ImportedMedia[] {
  return files.map((media, index) => ({media, index, parsed: parseAnimeFilename(media.name)})).sort((left, right) => {
    const leftSeason = left.parsed.season ?? 1;
    const rightSeason = right.parsed.season ?? 1;
    if (leftSeason !== rightSeason) return leftSeason - rightSeason;
    if (left.parsed.episode === undefined && right.parsed.episode !== undefined) return 1;
    if (left.parsed.episode !== undefined && right.parsed.episode === undefined) return -1;
    if (left.parsed.episode !== undefined && right.parsed.episode !== undefined && left.parsed.episode !== right.parsed.episode) {
      return left.parsed.episode - right.parsed.episode;
    }
    return left.index - right.index;
  }).map(entry => entry.media);
}

function createWork(
  key: string,
  origin: AnimeLibraryWork['origin'],
  title: string,
  subject: AnimeSubject | null,
  episodeBased: boolean,
  files: ImportedMedia[],
  representative = latestFile(files),
): AnimeLibraryWork {
  const seasons = [...new Set(files.map(item => parseAnimeFilename(item.name).season ?? 1))].sort((a, b) => a - b);
  return {
    key, origin, title, subject, episodeBased, files,
    representative, latestImportedAtMs: representative.importedAtMs, seasons,
  };
}

function latestFile(files: ImportedMedia[]): ImportedMedia {
  return files.reduce((latest, current) => current.importedAtMs > latest.importedAtMs ? current : latest, files[0]);
}

function uniqueMedia(media: ImportedMedia[]): ImportedMedia[] {
  const byId = new Map<string, ImportedMedia>();
  for (const item of media) if (!byId.has(item.id)) byId.set(item.id, item);
  return [...byId.values()];
}

function compare(left: number, right: number): number {
  return left < right ? -1 : left > right ? 1 : 0;
}
