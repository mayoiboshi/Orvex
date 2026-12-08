import React from 'react';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {HomePage, homePlaybackCaption, homeContinueTitle, homeWatchedCaption} from './HomePage';
import type {ViewStyle} from 'react-native';
import {homeStyles} from './homeStyles';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {MediaCover} from '../ui/mediaComponents';

const media = Array.from({length: 8}, (_, index) => ({
  id: `fixture-${index}`, relativePath: `Imports/fixture-${index}.mp4`,
  name: `Fixture ${index}.mp4`, importedAtMs: index,
}));
const history = media.map((item, index) => ({
  mediaId: item.id, positionMs: 50_000, durationMs: 100_000, updatedAtMs: 10 - index,
}));

test('homepage presents one hero and up to six horizontal compact resumes while preserving callbacks', async () => {
  const onResume = jest.fn();
  const onPlayMedia = jest.fn();
  const onOpenLibrary = jest.fn();
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {
    renderer = ReactTestRenderer.create(<HomePage
      dark foreground="#FFFFFF" secondary="#ADB5C0" accent="#91B5FF" wide={false}
      recentCardWidth={100} recentGridGap={12} onOpenPlayer={jest.fn()}
      onOpenLibrary={onOpenLibrary} onOpenHistory={jest.fn()} history={history}
      media={media} libraryReady showContinue onResume={onResume} onPlayMedia={onPlayMedia}
      metadataRecords={{}} onOpenAnimeWork={jest.fn()} onOpenMetadata={jest.fn()} storageIssue="保存失败，已有媒体仍可浏览"
    />);
  });
  try {
    expect(renderer.root.findAllByProps({testID: 'home-storage-issue'}).length).toBeGreaterThan(0);
    const covers = renderer.root.findAllByType(MediaCover);
    expect(covers.filter(cover => cover.props.backdrop)).toHaveLength(7);
    expect(JSON.stringify(renderer.toJSON())).not.toContain('CONTINUE WATCHING');
    expect(renderer.root.findByProps({testID: 'home-hero-title'}).props.children).toBe('Fixture 0');
    expect(renderer.root.findByProps({testID: 'home-hero-timing'}).props.children).toBe('已观看 0:50 · 剩余 0:50');
    expect(renderer.root.findByProps({testID: 'home-hero-cta'}).findAll(node => typeof node.props.children === 'string' && node.props.children.includes('已观看'))).toHaveLength(0);
    expect(renderer.root.findAllByProps({testID: 'home-hero-gradient'}).length).toBeGreaterThan(0);
    expect(covers.filter(cover => cover.props.poster)).toHaveLength(16);
    const press = async (label: string) => {
      const button = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function');
      expect(button).toBeDefined();
      await act(() => button!.props.onPress());
    };
    await press('继续播放');
    expect(onResume).toHaveBeenLastCalledWith(media[0]);
    await press(`继续播放 ${media[1].name}`);
    expect(onResume).toHaveBeenLastCalledWith(media[1]);
    await press(`继续播放 ${media[6].name}`);
    expect(onResume).toHaveBeenLastCalledWith(media[6]);
    expect(renderer.root.findAllByProps({accessibilityLabel: `继续播放 ${media[7].name}`})).toHaveLength(0);
    await press(`播放 ${media[7].name}`);
    expect(onPlayMedia).toHaveBeenLastCalledWith(media[7]);
    await press('打开本地媒体库');
    expect(onOpenLibrary).toHaveBeenCalledTimes(1);
  } finally {
    await act(() => renderer.unmount());
  }
});


test.each([
  {ready: false, issue: '', title: '正在读取媒体库…', importAllowed: false},
  {ready: true, issue: '', title: '从这里开始观看', importAllowed: true},
  {ready: true, issue: '读取失败，请检查空间', title: '媒体库需要注意', importAllowed: false},
])('homepage distinguishes $title without fabricating a retry action', async ({ready, issue, title, importAllowed}) => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {renderer = ReactTestRenderer.create(<HomePage
    dark foreground="#FFF" secondary="#AAA" accent="#91B5FF" wide={false}
    recentCardWidth={100} recentGridGap={12} onOpenPlayer={jest.fn()}
    onOpenLibrary={jest.fn()} onOpenHistory={jest.fn()} history={[]}
    media={[]} libraryReady={ready} showContinue onResume={jest.fn()} onPlayMedia={jest.fn()}
    metadataRecords={{}} onOpenAnimeWork={jest.fn()} onOpenMetadata={jest.fn()} storageIssue={issue}
  />);});
  try {
    expect(JSON.stringify(renderer.toJSON())).toContain(title);
    expect(renderer.root.findAllByProps({accessibilityLabel: '导入视频'}).length > 0).toBe(importAllowed);
    expect(renderer.root.findAllByProps({testID: 'home-storage-issue'}).length > 0).toBe(Boolean(issue));
  } finally {await act(() => renderer.unmount());}
});


test('playback caption only uses parsed episodes and valid real remaining duration', () => {
  expect(homePlaybackCaption('Show S01E06.mkv', 60000, 180000)).toBe('第 6 集 · 还剩 2:00');
  expect(homePlaybackCaption('Travel.mp4', 5000, 20000)).toBe('还剩 0:15');
  expect(homePlaybackCaption('Travel.mp4', 20000, 10000)).toBe('还剩 0:00');
  expect(homePlaybackCaption('Travel.mp4', 0, NaN)).toBe('');
});


test('continue work title separates episode without trusting stale matches or stripping ambiguous numbers', () => {
  const item = {...media[0], name: 'Detective Conan 0614.mkv'};
  expect(homeContinueTitle(item, {})).toBe('Detective Conan');
  const match: AnimeMetadataRecord = {mediaId: item.id, query: 'Detective Conan', status: 'matched', manual: true, updatedAtMs: 1, matcherVersion: 0, candidates: [], subject: {id: 1, type: 2, name: 'Detective Conan', nameCn: '名侦探柯南', summary: '', date: '', platform: 'TV', totalEpisodes: 1000, score: 9, rank: null, aliases: [], posterUrl: null}};
  expect(homeContinueTitle(item, {[item.id]: match})).toBe('名侦探柯南');
  expect(homeContinueTitle(item, {[item.id]: {...match, manual: false}})).toBe('Detective Conan');
  expect(homeContinueTitle({...item, name: 'The 100.mkv'}, {})).toBe('The 100');
  expect(homeContinueTitle({...item, name: 'Show 2024.mp4'}, {})).toBe('Show 2024');
  expect(homeContinueTitle({...item, name: 'Show S01E00.mkv'}, {})).toBe('Show');
  expect(homeContinueTitle({...item, name: '123.mkv'}, {})).toBeTruthy();
  expect(homeWatchedCaption(60000, 180000)).toBe('已观看 1:00 · 剩余 2:00');
  expect(homeWatchedCaption(20000, 10000)).toBe('已观看 0:10 · 剩余 0:00');
  expect(homeWatchedCaption(-1, 10000)).toBe('');
  expect(homeWatchedCaption(0, NaN)).toBe('');
});

test('continue artwork cards use horizontal 16:9 rail with hero inline progress row', () => {
  expect((homeStyles.continueRailContent as ViewStyle).flexDirection).toBe('row');
  expect((homeStyles.heroPlayRow as ViewStyle).flexDirection).toBe('row');
  expect((homeStyles.heroPlayRow as ViewStyle).alignItems).toBe('center');
  expect((homeStyles.resumeCard as ViewStyle).flexDirection).toBeUndefined();
  expect((homeStyles.resumeArtwork as ViewStyle).aspectRatio).toBeCloseTo(16 / 9);
});

test('home renders remote resume rail and live Emby/Jellyfin source rows when servers exist', async () => {
  const onSelectRemoteItem = jest.fn();
  const onOpenRemoteServerInLibrary = jest.fn();
  const onOpenMediaServers = jest.fn();
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {
    renderer = ReactTestRenderer.create(
      <HomePage
        dark={false}
        foreground="#111"
        secondary="#666"
        accent="#2563EB"
        wide={false}
        recentCardWidth={116}
        recentGridGap={12}
        onOpenPlayer={jest.fn()}
        onOpenLibrary={jest.fn()}
        onOpenHistory={jest.fn()}
        history={[]}
        media={[]}
        libraryReady
        showContinue
        onResume={jest.fn()}
        onPlayMedia={jest.fn()}
        metadataRecords={{}}
        onOpenAnimeWork={jest.fn()}
        onOpenMetadata={jest.fn()}
        storageIssue=""
        mediaServers={[
          {id: 'emby-1', kind: 'emby', name: '客厅 Emby', baseUrl: 'http://192.168.1.2:8096', userId: 'u1', enabled: true, accessToken: 'tok'},
          {id: 'jf-1', kind: 'jellyfin', name: '工作室 JF', baseUrl: 'https://jf.local', userId: 'u2', enabled: true, accessToken: 'tok2'},
        ]}
        mediaServerRuntimeById={{
          'emby-1': {status: 'online'},
          'jf-1': {status: 'unauthorized', error: 'Token 过期'},
        }}
        remoteResumeItems={[
          {
            compositeId: 'emby:emby-1:ep18',
            serverId: 'emby-1',
            kind: 'emby',
            serverName: '客厅 Emby',
            itemId: 'ep18',
            itemType: 'Episode',
            name: '一级魔法使',
            seriesName: '葬送的芙莉莲',
            episodeNumber: 18,
            durationMs: 1_440_000,
            positionMs: 600_000,
            played: false,
            audioStreams: [],
            subtitleStreams: [],
          },
        ]}
        onSelectRemoteItem={onSelectRemoteItem}
        onOpenRemoteServerInLibrary={onOpenRemoteServerInLibrary}
        onOpenMediaServers={onOpenMediaServers}
      />,
    );
  });

  try {
    expect(renderer.root.findByProps({testID: 'home-remote-continue-cards'})).toBeTruthy();
    await act(async () => {
      renderer.root.findByProps({accessibilityLabel: '继续播放远程作品 葬送的芙莉莲'}).props.onPress();
      renderer.root.findByProps({accessibilityLabel: '打开媒体服务器 客厅 Emby'}).props.onPress();
      renderer.root.findByProps({accessibilityLabel: '打开媒体服务器 工作室 JF'}).props.onPress();
    });
    expect(onSelectRemoteItem).toHaveBeenCalledTimes(1);
    expect(onOpenRemoteServerInLibrary).toHaveBeenCalledWith('emby-1');
    expect(onOpenMediaServers).toHaveBeenCalledTimes(1);
  } finally {
    await act(() => renderer.unmount());
  }
});

test('light-mode homepage without resume media uses solid surface background for readable contrast', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {
    renderer = ReactTestRenderer.create(
      <HomePage
        dark={false}
        foreground="#0D1220"
        secondary="rgba(40,48,66,0.68)"
        accent="#2F6BFF"
        wide={false}
        recentCardWidth={100}
        recentGridGap={12}
        onOpenPlayer={jest.fn()}
        onOpenLibrary={jest.fn()}
        onOpenHistory={jest.fn()}
        history={[]}
        media={[]}
        libraryReady
        showContinue
        onResume={jest.fn()}
        onPlayMedia={jest.fn()}
        metadataRecords={{}}
        onOpenAnimeWork={jest.fn()}
        onOpenMetadata={jest.fn()}
        storageIssue=""
      />,
    );
  });
  try {
    const hero = renderer.root.findByProps({testID: 'home-hero'});
    const flatStyle = Object.assign({}, ...(Array.isArray(hero.props.style) ? hero.props.style.filter(Boolean) : [hero.props.style]));
    expect(flatStyle.backgroundColor).toBe('#FFFFFF');
    expect(renderer.root.findAll(node => typeof node.props.testID === 'string' && node.props.testID.startsWith('home-section-empty-'))).toHaveLength(0);
  } finally {
    await act(() => renderer.unmount());
  }
});

test('homepage passes unwatched filter and folder context when opening library', async () => {
  const onOpenLibrary = jest.fn();
  const root = {id: 'root-anime', name: '番剧盘', grant: 'grant-1'};
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {
    renderer = ReactTestRenderer.create(
      <HomePage
        dark={false}
        foreground="#111"
        secondary="#666"
        accent="#2563EB"
        wide={false}
        recentCardWidth={100}
        recentGridGap={12}
        onOpenPlayer={jest.fn()}
        onOpenLibrary={onOpenLibrary}
        onOpenHistory={jest.fn()}
        history={[]}
        media={media}
        libraryReady
        showContinue
        onResume={jest.fn()}
        onPlayMedia={jest.fn()}
        metadataRecords={{}}
        onOpenAnimeWork={jest.fn()}
        onOpenMetadata={jest.fn()}
        storageIssue=""
        folderRoots={[root]}
        folderEntries={[]}
      />,
    );
  });
  try {
    const unwatchedSection = renderer.root.findByProps({testID: 'home-section-unwatched'});
    const actionBtn = unwatchedSection.findAll(node => typeof node.props.onPress === 'function' && node.props.accessibilityRole === 'button')[0];
    await act(() => actionBtn.props.onPress());
    expect(onOpenLibrary).toHaveBeenCalledWith({onlyUnplayed: true});

    const folderBtn = renderer.root.findByProps({accessibilityLabel: '打开文件夹 番剧盘'});
    await act(() => folderBtn.props.onPress());
    expect(onOpenLibrary).toHaveBeenCalledWith({folderRootId: 'root-anime'});
  } finally {
    await act(() => renderer.unmount());
  }
});

test('home dispatches tree resume items via onResumeRemoteItem and shows OpenList/WebDAV badges', async () => {
  const onResumeRemoteItem = jest.fn();
  const onSelectRemoteItem = jest.fn();
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(async () => {
    renderer = ReactTestRenderer.create(
      <HomePage
        dark={false}
        foreground="#111"
        secondary="#666"
        accent="#2563EB"
        wide={false}
        recentCardWidth={116}
        recentGridGap={12}
        onOpenPlayer={jest.fn()}
        onOpenLibrary={jest.fn()}
        onOpenHistory={jest.fn()}
        history={[]}
        media={[]}
        libraryReady
        showContinue
        onResume={jest.fn()}
        onPlayMedia={jest.fn()}
        metadataRecords={{}}
        onOpenAnimeWork={jest.fn()}
        onOpenMetadata={jest.fn()}
        storageIssue=""
        mediaServers={[
          {id: 'ol-1', kind: 'openlist', name: '家庭网盘', baseUrl: 'https://alist.local', enabled: true, transportMode: 'proxy'},
          {id: 'wd-1', kind: 'webdav', name: '极空间', baseUrl: 'https://nas.local/dav', enabled: true},
        ]}
        mediaServerRuntimeById={{
          'ol-1': {status: 'online'},
          'wd-1': {status: 'online'},
        }}
        remoteResumeItems={[
          {
            compositeId: 'openlist:ol-1:/Anime/ep01.mkv',
            serverId: 'ol-1',
            kind: 'openlist',
            serverName: '家庭网盘',
            itemId: '/Anime/ep01.mkv',
            itemType: 'Video',
            name: 'ep01.mkv',
            durationMs: 1_200_000,
            positionMs: 300_000,
            played: false,
            audioStreams: [],
            subtitleStreams: [],
          },
        ]}
        onSelectRemoteItem={onSelectRemoteItem}
        onResumeRemoteItem={onResumeRemoteItem}
        onOpenMediaServers={jest.fn()}
      />,
    );
  });

  try {
    expect(JSON.stringify(renderer.toJSON())).toContain('OpenList');
    expect(JSON.stringify(renderer.toJSON())).toContain('WebDAV');
    await act(async () => {
      renderer.root.findByProps({accessibilityLabel: '继续播放远程作品 ep01.mkv'}).props.onPress();
    });
    expect(onResumeRemoteItem).toHaveBeenCalledTimes(1);
    expect(onSelectRemoteItem).not.toHaveBeenCalled();
  } finally {
    await act(() => renderer.unmount());
  }
});
