import React, {useState} from 'react';
import {Pressable, StyleSheet, Text, View, useWindowDimensions} from 'react-native';
import {SafeAreaProvider, useSafeAreaInsets} from 'react-native-safe-area-context';
import {HomePage} from '../home/HomePage';
import {homeRecentGridLayout} from '../media/homeRecentGrid';
import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import {OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';
import {ThumbnailVisibilityProvider, ThumbnailVisibilityViewport} from '../native/thumbnailVisibility';

// Empty paths are intentional: the native thumbnail guard returns before any media/cache request.
// These rows never reach storage, a picker, a player, or the network.
const media: ImportedMedia[] = [
  '群星之间 第六集.mp4',
  '夏末的来信.mp4',
  '蓝色边界 第三集.mp4',
  '这是一段用于验证首页排版的特别长特别长的影片名称与副标题.mp4',
  '没有封面的旅途.mkv',
  '夜行列车.mp4',
].map((name, index) => ({id: `home-p2-memory-${index}`, relativePath: '', name, importedAtMs: 1000 - index}));
const history: PlaybackRecord[] = media.slice(0, 3).map((item, index) => ({
  mediaId: item.id, positionMs: 600000 + index * 120000, durationMs: 2400000, updatedAtMs: 1000 - index,
}));

export default function HomeP2Probe() {
  return <SafeAreaProvider><Probe /></SafeAreaProvider>;
}

export function VisibilityProbe() {
  return <SafeAreaProvider><Probe ensureScroll /></SafeAreaProvider>;
}

function Probe({ensureScroll = false}: {ensureScroll?: boolean}) {
  const {width, height, fontScale} = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const [dark, setDark] = useState(true);
  const [event, setEvent] = useState('尚未操作');
  const layoutWidth = width;
  const layout = homeRecentGridLayout(layoutWidth, fontScale);
  const foreground = dark ? '#F5F6FA' : '#172238';
  const secondary = dark ? '#AAB7CA' : '#46566D';
  const accent = dark ? '#A8CBFF' : '#3564A1';
  const backgroundColor = dark ? '#10141B' : '#EEF2F7';
  return (
    <OrvexGlassSurfaceProvider dark={dark} reduceTransparency={false}>
      <ThumbnailVisibilityProvider>
        <View style={[styles.root, {backgroundColor, paddingTop: insets.top}]}>
          <View style={styles.controls}>
            <Text style={{color: foreground}}>P2 内存演示 · 不播放、不导入</Text>
            <View style={styles.buttons}>
              <Pressable accessibilityRole="button" accessibilityLabel="切换演示明暗" onPress={() => setDark(value => !value)} style={styles.button}>
                <Text style={{color: foreground}}>{dark ? '切换浅色' : '切换深色'}</Text>
              </Pressable>
            </View>
            <Text accessibilityLabel={`P2 event ${event}`} style={{color: foreground}}>{event}</Text>
            <Text accessibilityLabel={`P2 font scale ${fontScale}`} style={{color: secondary}}>
              系统字号比例 {fontScale.toFixed(2)} · 本地占位封面
            </Text>
          </View>
          <View style={styles.viewport}>
            <View style={styles.root}>
              <ThumbnailVisibilityViewport root style={styles.root} contentContainerStyle={{paddingHorizontal: (layoutWidth - layout.availableWidth) / 2, paddingBottom: 40 + insets.bottom}}>
                <HomePage dark={dark} foreground={foreground} secondary={secondary} accent={accent}
                  wide={layoutWidth >= 760} recentCardWidth={layout.cardWidth} recentGridGap={layout.gap}
                  onOpenPlayer={() => setEvent('导入回调（未打开选择器）')}
                  onOpenLibrary={() => setEvent('媒体库回调')}
                  onOpenHistory={() => setEvent('历史回调')}
                  history={history} media={media} libraryReady showContinue
                  onResume={item => setEvent(`续播回调 ${item.id}（未播放）`)}
                  onPlayMedia={item => setEvent(`播放回调 ${item.id}（未播放）`)}
                  metadataRecords={{}}
                  onOpenAnimeWork={key => setEvent(`作品回调 ${key}`)}
                  onOpenMetadata={items => setEvent(`资料回调 ${items.length}`)}
                  storageIssue="" />
                {ensureScroll ? <View accessibilityElementsHidden style={{height}} /> : null}
              </ThumbnailVisibilityViewport>
            </View>
          </View>
        </View>
      </ThumbnailVisibilityProvider>
    </OrvexGlassSurfaceProvider>
  );
}
const styles = StyleSheet.create({
  root: {flex: 1},
  controls: {paddingHorizontal: 16, paddingVertical: 6, gap: 4},
  buttons: {flexDirection: 'row', gap: 8},
  button: {minHeight: 44, paddingHorizontal: 10, justifyContent: 'center', borderRadius: 12, borderWidth: 1, borderColor: '#76859A'},
  viewport: {flex: 1, overflow: 'hidden'},
});
