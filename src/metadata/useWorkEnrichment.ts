import {useCallback, useEffect, useMemo, useRef, useState} from 'react';

import type {AnimeEpisode} from './animeModels';
import {BangumiClient} from './bangumiClient';
import type {AnimeLibraryWork} from './metadataLibrary';
import {
  defaultMetadataProviderSettings,
  hasTmdbCredentials,
  loadMetadataProviderSettings,
  subscribeMetadataProviderSettings,
  type MetadataProviderSettingsV1,
} from './metadataProviderStore';
import {fetchExternalRatings} from './ratingsClient';
import {
  loadWorkEnrichmentCache,
  saveWorkEnrichmentCache,
} from './tmdbCacheStore';
import {pickBestTvMatch, TmdbClient} from './tmdbClient';
import type {ExternalRatings, TmdbEpisodeDetail, TmdbWorkEnrichment} from './tmdbModels';

const BANGUMI_EPISODES_CACHE_LIMIT = 50;
const bangumiEpisodesMemoryCache = new Map<number, AnimeEpisode[]>();

function isMovieWork(episodeBased: boolean, subjectPlatform?: string): boolean {
  return !episodeBased || /剧场版|电影|movie/i.test(subjectPlatform ?? '');
}

function extractSubjectYear(date: string | undefined): number | undefined {
  if (!date) return undefined;
  const match = /^(\d{4})/.exec(date.trim());
  return match ? Number(match[1]) : undefined;
}

function mergeBangumiScore(
  ratings: ExternalRatings | undefined,
  work: AnimeLibraryWork,
): ExternalRatings | undefined {
  const bangumiScore = work.subject?.score;
  const hasBangumiScore = typeof bangumiScore === 'number' && Number.isFinite(bangumiScore) && bangumiScore > 0;
  if (!ratings && !hasBangumiScore) return undefined;
  return {
    ...(ratings ?? {fetchedAtMs: Date.now()}),
    ...(hasBangumiScore
      ? {
          bangumi: {
            score: Number(bangumiScore.toFixed(1)),
            ...(work.subject?.rank !== undefined ? {rank: work.subject.rank} : {}),
          },
        }
      : {}),
  };
}

export type UseWorkEnrichmentResult = {
  enrichment: TmdbWorkEnrichment | null;
  bangumiEpisodes: AnimeEpisode[];
  ratings: ExternalRatings | undefined;
  providerSettings: MetadataProviderSettingsV1;
  loading: boolean;
  error: string;
  refresh: () => void;
};

export function useWorkEnrichment(
  work: AnimeLibraryWork,
  activeSeason: number,
): UseWorkEnrichmentResult {
  const [providerSettings, setProviderSettings] = useState<MetadataProviderSettingsV1>(
    defaultMetadataProviderSettings,
  );
  const [settingsLoaded, setSettingsLoaded] = useState(false);
  const [enrichment, setEnrichment] = useState<TmdbWorkEnrichment | null>(null);
  const [bangumiEpisodes, setBangumiEpisodes] = useState<AnimeEpisode[]>(() =>
    work.subject?.id ? (bangumiEpisodesMemoryCache.get(work.subject.id) ?? []) : [],
  );
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [refreshNonce, setRefreshNonce] = useState(0);
  const forceRefreshRef = useRef(false);

  const refresh = useCallback(() => {
    forceRefreshRef.current = true;
    setRefreshNonce(value => value + 1);
  }, []);

  useEffect(() => {
    let active = true;
    loadMetadataProviderSettings()
      .then(loaded => {
        if (!active) return;
        setProviderSettings(loaded);
        setSettingsLoaded(true);
      })
      .catch(() => {
        if (active) setSettingsLoaded(true);
      });
    const unsubscribe = subscribeMetadataProviderSettings(next => {
      if (!active) return;
      forceRefreshRef.current = true;
      setProviderSettings(next);
      setSettingsLoaded(true);
    });
    return () => {
      active = false;
      unsubscribe();
    };
  }, []);

  // Load cached TMDB enrichment or fetch from TMDB + external ratings when configured.
  useEffect(() => {
    if (!settingsLoaded) return;
    let active = true;
    const controller = new AbortController();
    const forceRefresh = forceRefreshRef.current;
    forceRefreshRef.current = false;

    const workSubjectId = work.subject?.id ?? null;

    async function run() {
      const rawCached = await loadWorkEnrichmentCache(work.key);
      if (!active) return;
      const cached =
        rawCached &&
        (rawCached.bangumiSubjectId === undefined || rawCached.bangumiSubjectId === workSubjectId)
          ? rawCached
          : null;
      if (cached) {
        setEnrichment(cached);
      } else {
        setEnrichment(null);
      }

      if (!hasTmdbCredentials(providerSettings)) {
        setLoading(false);
        setError('');
        return;
      }

      // Skip network if fresh cache exists and already has the requested season (unless refreshing).
      if (cached && !forceRefresh) {
        if (cached.mediaType === 'movie' || cached.episodesBySeason[activeSeason]) {
          setLoading(false);
          setError('');
          return;
        }
        // Lazily fetch just the newly selected season.
        setLoading(true);
        setError('');
        try {
          const client = new TmdbClient({
            apiKey: providerSettings.tmdbApiKey,
            baseUrl: providerSettings.tmdbApiBaseUrl,
            imageBaseUrl: providerSettings.tmdbImageBaseUrl,
          });
          const episodes = await client.getTvSeason(cached.tmdbId, activeSeason, {
            signal: controller.signal,
          });
          if (!active) return;
          const updated: TmdbWorkEnrichment = {
            ...cached,
            bangumiSubjectId: workSubjectId,
            episodesBySeason: {
              ...cached.episodesBySeason,
              [activeSeason]: episodes,
            },
          };
          setEnrichment(updated);
          await saveWorkEnrichmentCache(work.key, updated);
        } catch (err) {
          if (active && !controller.signal.aborted) {
            setError(err instanceof Error ? err.message : 'TMDB 分季信息获取失败。');
          }
        } finally {
          if (active) setLoading(false);
        }
        return;
      }

      setLoading(true);
      setError('');
      try {
        const client = new TmdbClient({
          apiKey: providerSettings.tmdbApiKey,
          baseUrl: providerSettings.tmdbApiBaseUrl,
          imageBaseUrl: providerSettings.tmdbImageBaseUrl,
        });
        const searchTitle = (work.subject?.nameCn || work.subject?.name || work.title).trim();
        const year = extractSubjectYear(work.subject?.date);
        const preferMovie = isMovieWork(work.episodeBased, work.subject?.platform);

        const searchByKind = async (kind: 'tv' | 'movie') => {
          const runSearch = kind === 'movie'
            ? client.searchMovie.bind(client)
            : client.searchTv.bind(client);
          let rows = await runSearch(searchTitle, {year, signal: controller.signal});
          if (rows.length === 0 && year !== undefined) {
            rows = await runSearch(searchTitle, {signal: controller.signal});
          }
          if (rows.length === 0 && work.subject?.name && work.subject.name !== searchTitle) {
            rows = await runSearch(work.subject.name, {signal: controller.signal});
          }
          return rows;
        };

        let resolvedType: 'tv' | 'movie' = preferMovie ? 'movie' : 'tv';
        let candidates = await searchByKind(resolvedType);
        if (candidates.length === 0) {
          resolvedType = preferMovie ? 'tv' : 'movie';
          candidates = await searchByKind(resolvedType);
        }
        const match = pickBestTvMatch(searchTitle, candidates, year);
        if (!match) {
          if (active) setError(preferMovie ? 'TMDB 未找到匹配电影。' : 'TMDB 未找到匹配剧集。');
          return;
        }
        const detail = resolvedType === 'movie'
          ? await client.getMovieDetail(match.id, {signal: controller.signal})
          : await client.getTvDetail(match.id, {signal: controller.signal});
        let seasonEpisodes: TmdbEpisodeDetail[] | null = null;
        if (resolvedType === 'tv') {
          try {
            seasonEpisodes = await client.getTvSeason(match.id, activeSeason, {signal: controller.signal});
          } catch {
            if (controller.signal.aborted || !active) return;
            // Do not cache transient season fetch errors as an empty season for 7 days.
            seasonEpisodes = null;
          }
        }
        const ratings = await fetchExternalRatings({
          tmdbId: detail.tmdbId,
          imdbId: detail.imdbId,
          mediaType: resolvedType,
          tmdbScore: detail.ratings.tmdb?.score,
          tmdbVoteCount: detail.ratings.tmdb?.voteCount,
          bangumiScore: work.subject?.score,
          bangumiRank: work.subject?.rank,
          mdblistApiKey: providerSettings.mdblistApiKey,
          omdbApiKey: providerSettings.omdbApiKey,
          signal: controller.signal,
        });
        if (!active) return;
        const episodesBySeason = seasonEpisodes !== null
          ? {...detail.episodesBySeason, [activeSeason]: seasonEpisodes}
          : detail.episodesBySeason;
        const enriched: TmdbWorkEnrichment = resolvedType === 'movie'
          ? {
              ...detail,
              bangumiSubjectId: workSubjectId,
              ratings,
            }
          : {
              ...detail,
              bangumiSubjectId: workSubjectId,
              episodesBySeason,
              ratings,
            };
        setEnrichment(enriched);
        await saveWorkEnrichmentCache(work.key, enriched);
      } catch (err) {
        if (active && !controller.signal.aborted) {
          setError(err instanceof Error ? err.message : 'TMDB 数据获取失败。');
        }
      } finally {
        if (active) setLoading(false);
      }
    }

    run().catch(() => undefined);
    return () => {
      active = false;
      controller.abort();
    };
  }, [
    activeSeason,
    providerSettings,
    refreshNonce,
    settingsLoaded,
    work.episodeBased,
    work.key,
    work.subject?.id,
    work.subject?.date,
    work.subject?.name,
    work.subject?.nameCn,
    work.subject?.platform,
    work.subject?.rank,
    work.subject?.score,
    work.title,
  ]);

  // Zero-key fallback: load Bangumi episode metadata for confirmed Bangumi subjects.
  useEffect(() => {
    const subjectId = work.subject?.id;
    if (!subjectId) {
      setBangumiEpisodes([]);
      return;
    }
    if (enrichment && (enrichment.episodesBySeason[activeSeason]?.length ?? 0) > 0) {
      return;
    }
    const cached = bangumiEpisodesMemoryCache.get(subjectId);
    if (cached) {
      setBangumiEpisodes(cached);
      return;
    }
    let active = true;
    const controller = new AbortController();
    const client = new BangumiClient({});
    const loadAllEpisodes = async () => {
      const pageSize = 200;
      const maxPages = 20;
      const allEpisodes: AnimeEpisode[] = [];
      let offset = 0;
      for (let pageIndex = 0; pageIndex < maxPages; pageIndex += 1) {
        const page = await client.getEpisodes(subjectId, {limit: pageSize, offset}, {signal: controller.signal});
        if (!active) return;
        allEpisodes.push(...page.data);
        const nextOffset = offset + pageSize;
        const reachedEnd = page.total !== null
          ? nextOffset >= page.total
          : page.data.length < pageSize;
        if (reachedEnd || page.data.length === 0) break;
        offset = nextOffset;
      }
      if (!active) return;
      if (bangumiEpisodesMemoryCache.size >= BANGUMI_EPISODES_CACHE_LIMIT && !bangumiEpisodesMemoryCache.has(subjectId)) {
        const oldestKey = bangumiEpisodesMemoryCache.keys().next().value;
        if (oldestKey !== undefined) bangumiEpisodesMemoryCache.delete(oldestKey);
      }
      bangumiEpisodesMemoryCache.set(subjectId, allEpisodes);
      setBangumiEpisodes(allEpisodes);
    };
    loadAllEpisodes().catch(() => undefined);
    return () => {
      active = false;
      controller.abort();
    };
  }, [activeSeason, enrichment, work.subject?.id]);

  const ratings = useMemo(
    () => mergeBangumiScore(enrichment?.ratings, work),
    [enrichment?.ratings, work],
  );

  return {
    enrichment,
    bangumiEpisodes,
    ratings,
    providerSettings,
    loading,
    error,
    refresh,
  };
}
