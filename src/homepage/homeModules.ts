import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from '../metadata/animeModels';
import {buildRecentWorks, getConfirmedAnimeSubject, type RecentAnimeWork} from '../metadata/metadataLibrary';
import {naturalCompare} from '../media/librarySort';

export type HomeFilters = {
  source: 'all' | 'file' | 'folder';
  type: 'all' | 'movie' | 'series' | 'unknown';
  watched: 'all' | 'unwatched' | 'watching' | 'completed';
};
export type HomeModule = {
  id: string;
  kind: 'added' | 'watched' | 'unwatched' | 'rated' | 'smart';
  name: string;
  visible: boolean;
  filters?: HomeFilters;
};
export const defaultHomeFilters = (): HomeFilters => ({source: 'all', type: 'all', watched: 'all'});
export const defaultHomeModules = (): HomeModule[] => [
  {id: 'added', kind: 'added', name: '最近添加', visible: true},
  {id: 'watched', kind: 'watched', name: '最近观看', visible: true},
  {id: 'unwatched', kind: 'unwatched', name: '最近未观看', visible: true},
  {id: 'rated', kind: 'rated', name: '最受好评', visible: true},
];

/** Only explicit confirmed platform signals classify media; episode count/name never guess a type. */
export function homeMediaType(subject: AnimeSubject | null): HomeFilters['type'] {
  const platform = subject?.platform.trim().toLowerCase();
  if (platform && ['剧场版', '劇場版', '电影', '電影', 'movie', 'film'].includes(platform)) return 'movie';
  if (platform && ['tv', '电视', '電視', 'tv动画', 'tv動畫'].includes(platform)) return 'series';
  return 'unknown';
}
export function isMeaningfulHomePlayback(record: PlaybackRecord): boolean {
  return Number.isFinite(record.updatedAtMs) && record.updatedAtMs > 0 &&
    Number.isFinite(record.durationMs) && record.durationMs > 0 &&
    (record.completed === true ||
      (Number.isFinite(record.positionMs) && record.positionMs > 0 && record.positionMs <= record.durationMs));
}
function validScore(subject: AnimeSubject | null): number | null {
  const score = subject?.score;
  return typeof score === 'number' && Number.isFinite(score) && score > 0 && score <= 10 ? score : null;
}
export type HomeModuleProjection = {module: HomeModule; items: RecentAnimeWork[]; total: number};

/** Read-only work projection. Filters select cards, not files/episode queues inside a work. */
export function projectHomeModules(
  media: ImportedMedia[], history: PlaybackRecord[], records: Record<string, AnimeMetadataRecord>,
  modules: HomeModule[], limit = 8, options: {groupLocalEpisodes?: boolean} = {},
): HomeModuleProjection[] {
  const available = media.filter(item => item.available !== false);
  const knownIds = new Set(available.map(item => item.id));
  const started = new Map<string, PlaybackRecord>();
  for (const record of history) {
    if (!knownIds.has(record.mediaId) || !isMeaningfulHomePlayback(record)) continue;
    const previous = started.get(record.mediaId);
    if (!previous || record.updatedAtMs > previous.updatedAtMs) started.set(record.mediaId, record);
  }
  const works = buildRecentWorks(available, records, available.length, options);
  const fileMatches = (file: ImportedMedia, filters: HomeFilters) => {
    const record = started.get(file.id);
    const watched = !record ? 'unwatched' : (record.completed || record.positionMs === record.durationMs) ? 'completed' : 'watching';
    return (filters.source === 'all' || filters.source === (file.sourceKind === 'folder' ? 'folder' : 'file')) &&
      (filters.type === 'all' || filters.type === homeMediaType(getConfirmedAnimeSubject(file, records))) &&
      (filters.watched === 'all' || filters.watched === watched);
  };
  const latestWatch = (work: RecentAnimeWork) => Math.max(0, ...work.files.map(file => started.get(file.id)?.updatedAtMs ?? 0));
  const imported = (work: RecentAnimeWork) => Number.isFinite(work.latestImportedAtMs) ? work.latestImportedAtMs : 0;
  const stable = (a: RecentAnimeWork, b: RecentAnimeWork) => naturalCompare(a.title, b.title) || naturalCompare(a.key, b.key);
  const cap = Number.isFinite(limit) ? Math.max(0, Math.floor(limit)) : 8;
  return modules.map(module => {
    let selected = works.filter(work => {
      switch (module.kind) {
        case 'watched': return latestWatch(work) > 0;
        case 'unwatched': return work.files.every(file => !started.has(file.id));
        case 'rated': return validScore(work.subject) !== null;
        case 'smart': return !!module.filters && work.files.some(file => fileMatches(file, module.filters!));
        default: return true;
      }
    });
    selected = selected.sort((a, b) => {
      if (module.kind === 'watched') return latestWatch(b) - latestWatch(a) || stable(a, b);
      if (module.kind === 'rated') return validScore(b.subject)! - validScore(a.subject)! || stable(a, b);
      return imported(b) - imported(a) || stable(a, b);
    });
    return {module, total: selected.length, items: selected.slice(0, cap)};
  });
}
