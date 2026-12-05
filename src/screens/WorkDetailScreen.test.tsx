import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {Image, Text} from 'react-native';

import {emptyAnimeMetadataState} from '../metadata/animeModels';
import type {AnimeLibraryWork} from '../metadata/metadataLibrary';
import {saveMetadataProviderSettings} from '../metadata/metadataProviderStore';
import {saveWorkEnrichmentCache} from '../metadata/tmdbCacheStore';
import {clearFallbackSecretStoreForTests} from '../settings/secureStore';
import {WorkDetailPage} from './WorkDetailScreen';

jest.mock('react-native-safe-area-context', () => ({
  useSafeAreaInsets: () => ({top: 0, bottom: 0, left: 0, right: 0}),
}));
jest.mock('../native/OrvexGlassSurface', () => ({OrvexGlassSurface: () => null}));
jest.mock('../native/OrvexSymbol', () => ({OrvexSymbol: () => null}));
jest.mock('../native/OrvexThumbnail', () => ({OrvexThumbnail: () => null}));
jest.mock('../native/thumbnailVisibility', () => ({
  ThumbnailVisibilityItem: ({children}: {children: (visible: boolean) => React.ReactNode}) =>
    <>{children(true)}</>,
}));
jest.mock('../metadata/bangumiClient', () => ({
  BangumiClient: jest.fn().mockImplementation(() => ({
    getEpisodes: jest.fn(async () => ({total: 0, limit: 200, offset: 0, data: []})),
  })),
}));

function buildFrierenWork(): AnimeLibraryWork {
  const ep1 = {
    id: '11111111-1111-4111-8111-111111111111',
    relativePath: 'Anime/Frieren/S01E01.mkv',
    name: '[VCB-Studio] Frieren S01E01 [1080p].mkv',
    importedAtMs: 1000,
  };
  const ep2 = {
    id: '22222222-2222-4222-8222-222222222222',
    relativePath: 'Anime/Frieren/S01E02.mkv',
    name: '[VCB-Studio] Frieren S01E02 [1080p].mkv',
    importedAtMs: 2000,
  };
  return {
    key: 'bangumi:400602',
    origin: 'bangumi',
    title: '葬送的芙莉莲',
    subject: {
      id: 400602,
      type: 2,
      name: '葬送のフリーレン',
      nameCn: '葬送的芙莉莲',
      summary: '魔王被打倒之后的故事。',
      date: '2023-09-29',
      platform: 'TV',
      totalEpisodes: 28,
      score: 8.6,
      rank: 15,
      aliases: [],
      posterUrl: 'https://lain.bgm.tv/pic/cover/l/frieren.jpg',
    },
    episodeBased: true,
    files: [ep1, ep2],
    representative: ep2,
    latestImportedAtMs: 2000,
    seasons: [1],
  };
}

function allTextContent(tree: TestRenderer.ReactTestRenderer): string {
  return tree.root
    .findAllByType(Text)
    .map(node =>
      Array.isArray(node.props.children)
        ? node.props.children.join('')
        : String(node.props.children ?? ''),
    )
    .join('\n');
}

describe('WorkDetailPage', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
    clearFallbackSecretStoreForTests();
  });

  it('renders Clearlogo, meta details, multi-source ratings bar, localized episode titles, and cast from TMDB cache', async () => {
    const work = buildFrierenWork();
    await saveWorkEnrichmentCache(work.key, {
      tmdbId: 209867,
      mediaType: 'tv',
      title: '葬送的芙莉莲',
      originalTitle: '葬送のフリーレン',
      overview: '魔王被打倒后，精灵芙莉莲踏上了解人类的旅程。',
      firstAirDate: '2023-09-29',
      originCountries: ['JP'],
      genres: ['动画', '动作冒险', '剧情'],
      contentRating: 'TV-14',
      totalEpisodes: 38,
      episodeRuntimeMinutes: 25,
      posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg',
      backdropUrl: 'https://image.tmdb.org/t/p/w1280/backdrop.jpg',
      clearlogoUrl: 'https://image.tmdb.org/t/p/w500/logo.png',
      imdbId: 'tt22248376',
      seasons: [{seasonNumber: 1, name: '第 1 季', episodeCount: 38, airDate: '2023-09-29', posterUrl: null}],
      episodesBySeason: {
        1: [
          {
            seasonNumber: 1,
            episodeNumber: 1,
            name: '冒险的结束',
            overview: '英雄辛美尔一行人击败了魔王，凯旋王都。',
            airDate: '2023-09-29',
            runtimeMinutes: 25,
            stillUrl: 'https://image.tmdb.org/t/p/w500/still1.jpg',
            voteAverage: 8.4,
          },
          {
            seasonNumber: 1,
            episodeNumber: 2,
            name: '也不一定要是魔法…',
            overview: '芙莉莲开始新的旅程。',
            airDate: '2023-09-29',
            runtimeMinutes: 24,
            stillUrl: 'https://image.tmdb.org/t/p/w500/still2.jpg',
            voteAverage: 8.2,
          },
        ],
      },
      cast: [
        {id: 101, name: '种崎敦美', character: '芙莉莲', profileUrl: 'https://image.tmdb.org/t/p/w300/va1.jpg'},
      ],
      ratings: {
        tmdb: {score: 8.5, voteCount: 1400},
        bangumi: {score: 8.6, rank: 15},
        imdb: {score: 8.4},
        trakt: {score: 8.2},
        rottenTomatoes: {criticsScore: 100, audienceScore: 92},
        fetchedAtMs: Date.now(),
      },
      fetchedAtMs: Date.now(),
    });

    const onOpenProviders = jest.fn();
    let tree!: TestRenderer.ReactTestRenderer;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <WorkDetailPage
            work={work}
            metadataRecords={emptyAnimeMetadataState().records}
            dark
            foreground="#F3F5FA"
            secondary="#9AA4B8"
            accent="#6E9BFF"
            history={[
              {
                mediaId: work.files[0].id,
                positionMs: 10_000,
                durationMs: 1_500_000,
                updatedAtMs: 5000,
              },
            ]}
            onPlayMedia={jest.fn()}
            onOpenMetadata={jest.fn()}
            onOpenProviderSettings={onOpenProviders}
          />,
        );
        await new Promise<void>(resolve => setImmediate(resolve));
      });

      const text = allTextContent(tree);
      expect(text).toContain('8.5');
      expect(text).toContain('2023/9/29');
      expect(text).toContain('日本');
      expect(text).toContain('TV-14');
      expect(text).toContain('共 38 集（找到 2 集）');
      expect(text).toContain('25 分钟');
      expect(text).toContain('上次播放到：0:10');
      expect(text).toContain('「葬送的芙莉莲 · 第 1 季 · 第 1 集」英雄辛美尔一行人击败了魔王，凯旋王都。');
      expect(text).toContain('IMDb');
      expect(text).toContain('8.4');
      expect(text).toContain('Trakt');
      expect(text).toContain('8.2');
      expect(text).toContain('100%');
      expect(text).toContain('92%');
      expect(text).toContain('1. 冒险的结束');
      expect(text).toContain('2. 也不一定要是魔法…');
      expect(text).toContain('演职人员');
      expect(text).toContain('种崎敦美');

      const images = tree.root.findAllByType(Image).map(node => node.props.source?.uri);
      expect(images).toContain('https://image.tmdb.org/t/p/w500/logo.png');
      expect(images).toContain('https://image.tmdb.org/t/p/w500/still1.jpg');

      act(() => {
        tree.root.findByProps({accessibilityLabel: '配置 TMDB 与多平台评分数据源'}).props.onPress();
      });
      expect(onOpenProviders).toHaveBeenCalledTimes(1);
    } finally {
      if (tree) act(() => tree.unmount());
    }
  });

  it('degrades gracefully to Bangumi + local metadata when TMDB API keys are not configured', async () => {
    const work = buildFrierenWork();
    await saveMetadataProviderSettings({tmdbApiKey: ''});
    let tree!: TestRenderer.ReactTestRenderer;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <WorkDetailPage
            work={work}
            metadataRecords={emptyAnimeMetadataState().records}
            dark={false}
            foreground="#0D1220"
            secondary="#454E60"
            accent="#2F6BFF"
            onPlayMedia={jest.fn()}
            onOpenMetadata={jest.fn()}
          />,
        );
        await new Promise<void>(resolve => setImmediate(resolve));
      });

      const text = allTextContent(tree);
      expect(text).toContain('葬送的芙莉莲');
      expect(text).toContain('BGM');
      expect(text).toContain('8.6');
      expect(text).toContain('共 28 集（找到 2 集）');
      expect(text).toContain('第 1 集');
      expect(text).toContain('未配置');
      expect(tree.root.findAllByProps({accessibilityLabel: '匹配或更正番剧资料'})).toHaveLength(0);
      expect(tree.root.findAllByProps({accessibilityLabel: '刷新 TMDB 与评分'})).toHaveLength(0);
    } finally {
      if (tree) act(() => tree.unmount());
    }
  });

  it('shows TMDB refresh button alongside play CTA when TMDB credentials are configured, without duplicate metadata match button', async () => {
    const work = buildFrierenWork();
    await saveMetadataProviderSettings({tmdbApiKey: 'test_tmdb_key'});
    await saveWorkEnrichmentCache(work.key, {
      tmdbId: 209867,
      mediaType: 'tv',
      title: '葬送的芙莉莲',
      originalTitle: '葬送のフリーレン',
      overview: '概览',
      firstAirDate: '2023-09-29',
      originCountries: ['JP'],
      genres: ['动画'],
      contentRating: 'TV-14',
      totalEpisodes: 28,
      episodeRuntimeMinutes: 25,
      posterUrl: null,
      backdropUrl: null,
      clearlogoUrl: null,
      imdbId: null,
      seasons: [],
      episodesBySeason: {1: []},
      cast: [],
      ratings: {fetchedAtMs: Date.now()},
      fetchedAtMs: Date.now(),
    });
    let tree!: TestRenderer.ReactTestRenderer;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <WorkDetailPage
            work={work}
            metadataRecords={emptyAnimeMetadataState().records}
            dark
            foreground="#F3F5FA"
            secondary="#9AA4B8"
            accent="#6E9BFF"
            onPlayMedia={jest.fn()}
            onOpenMetadata={jest.fn()}
          />,
        );
        await new Promise<void>(resolve => setImmediate(resolve));
      });
      expect(tree.root.findAllByProps({accessibilityLabel: '匹配或更正番剧资料'})).toHaveLength(0);
      expect(
        tree.root.findAllByProps({accessibilityLabel: '刷新 TMDB 与评分'}).length,
      ).toBeGreaterThan(0);
    } finally {
      if (tree) act(() => tree.unmount());
    }
  });

  it('renders dedicated movie detail layout for single-file theatrical releases without episode section', async () => {
    const movieFile = {
      id: '33333333-3333-4333-8333-333333333333',
      relativePath: 'Anime/MyGO/MyGO_Movie.mkv',
      name: '剧场版 BanG Dream! It’s MyGO!!!!! 前篇.mkv',
      importedAtMs: 3000,
    };
    const movieWork: AnimeLibraryWork = {
      key: 'bangumi:480000',
      origin: 'bangumi',
      title: '剧场版 BanG Dream! It’s MyGO!!!!! 前篇',
      subject: {
        id: 480000,
        type: 2,
        name: '劇場版 BanG Dream! It\'s MyGO!!!!! 前編',
        nameCn: '剧场版 BanG Dream! It’s MyGO!!!!! 前篇',
        summary: '迷茫也要前行的乐队物语剧场版。',
        date: '2024-09-27',
        platform: '剧场版',
        totalEpisodes: 1,
        score: 8.1,
        rank: 120,
        aliases: [],
        posterUrl: 'https://lain.bgm.tv/pic/cover/l/mygo_movie.jpg',
      },
      episodeBased: false,
      files: [movieFile],
      representative: movieFile,
      latestImportedAtMs: 3000,
      seasons: [1],
    };

    await saveWorkEnrichmentCache(movieWork.key, {
      tmdbId: 123456,
      mediaType: 'movie',
      title: '剧场版 BanG Dream! It’s MyGO!!!!! 前篇',
      originalTitle: '劇場版 BanG Dream! It\'s MyGO!!!!! 前編',
      overview: '重制TV版并加入新画面的剧场版前篇。',
      firstAirDate: '2024-09-27',
      originCountries: ['JP'],
      genres: ['动画', '音乐'],
      contentRating: 'PG',
      totalEpisodes: null,
      episodeRuntimeMinutes: 118,
      posterUrl: 'https://image.tmdb.org/t/p/w500/mygo.jpg',
      backdropUrl: 'https://image.tmdb.org/t/p/w1280/mygo_bg.jpg',
      clearlogoUrl: null,
      imdbId: null,
      seasons: [],
      episodesBySeason: {},
      cast: [{id: 501, name: '羊宫妃那', character: '高松灯', profileUrl: null}],
      ratings: {tmdb: {score: 8.2, voteCount: 95}, fetchedAtMs: Date.now()},
      fetchedAtMs: Date.now(),
    });

    let tree!: TestRenderer.ReactTestRenderer;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <WorkDetailPage
            work={movieWork}
            metadataRecords={emptyAnimeMetadataState().records}
            dark
            foreground="#F3F5FA"
            secondary="#9AA4B8"
            accent="#6E9BFF"
            onPlayMedia={jest.fn()}
            onOpenMetadata={jest.fn()}
          />,
        );
        await new Promise<void>(resolve => setImmediate(resolve));
      });
      const text = allTextContent(tree);
      expect(text).toContain('立即播放');
      expect(text).not.toContain('播放第一集');
      expect(text).toContain('118 分钟');
      expect(text).not.toContain('共 1 集');
      expect(text).toContain('演职人员');
      expect(text).toContain('羊宫妃那');
      expect(tree.root.findAllByProps({testID: 'work-episode-list'})).toHaveLength(0);
    } finally {
      if (tree) act(() => tree.unmount());
    }
  });

  it('renders single clean placeholder cover without duplicate play triangles when artwork is missing on wide layout', async () => {
    const work = buildFrierenWork();
    const unposterWork: AnimeLibraryWork = {
      ...work,
      key: 'file:no-poster',
      origin: 'local',
      subject: null,
    };
    let tree: TestRenderer.ReactTestRenderer | undefined;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <WorkDetailPage
            work={unposterWork}
            history={[]}
            metadataRecords={{}}
            dark={false}
            foreground="#0D1220"
            secondary="#4B5563"
            accent="#2563EB"
            wide
            onPlayMedia={jest.fn()}
            onOpenMetadata={jest.fn()}
          />,
        );
      });
      const currentTree = tree!;
      const {MediaCover} = require('../ui/mediaComponents');
      const heroCovers = currentTree.root.findAllByType(MediaCover).slice(0, 2);
      expect(heroCovers).toHaveLength(2);
      expect(heroCovers.every(node => node.props.hideFallbackGlyph === true)).toBe(true);
      expect(heroCovers.find(node => node.props.poster)?.props.defaultWorkCover).toBe(true);
    } finally {
      const currentTree = tree;
      if (currentTree) act(() => currentTree.unmount());
    }
  });
});
