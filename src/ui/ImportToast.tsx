import React, {useEffect} from 'react';
import {AccessibilityInfo, Platform, StyleSheet, Text, View} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexRadius, orvexType} from './designTokens';

export type ImportCounts = {added: number; alreadyImported: number};
export const IMPORT_TOAST_MS = 4000;

export function ImportToast({counts, bottom, foreground, secondary, onExpire}: {
  counts: ImportCounts;
  bottom: number;
  foreground: string;
  secondary: string;
  onExpire: (counts: ImportCounts) => void;
}) {
  const {added, alreadyImported} = counts;
  const title = `已添加 ${added} 个视频`;
  const detail = alreadyImported > 0 ? `${alreadyImported} 个已导入，不会重复导入` : '';
  const announcement = detail ? `${title}。${detail}` : title;
  useEffect(() => {
    if (Platform.OS === 'ios') AccessibilityInfo.announceForAccessibility(announcement);
    const timer = setTimeout(() => onExpire(counts), IMPORT_TOAST_MS);
    return () => clearTimeout(timer);
  }, [announcement, counts, onExpire]);

  return (
    <View testID="media-import-toast-position" pointerEvents="none" style={[styles.position, {bottom}]}>
      <View testID="media-import-toast" accessible accessibilityLabel={announcement}
        accessibilityLiveRegion="polite" style={styles.toast}>
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <Text style={[styles.title, {color: foreground}]}>{title}</Text>
        {detail ? <Text style={[styles.detail, {color: secondary}]}>{detail}</Text> : null}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  position: {position: 'absolute', left: 20, right: 20, zIndex: 10, alignItems: 'center'},
  toast: {maxWidth: 360, flexShrink: 1, overflow: 'hidden', borderRadius: orvexRadius.l, paddingHorizontal: 18, paddingVertical: 11, gap: 3},
  title: {...orvexType.subhead, fontWeight: '700', textAlign: 'center'},
  detail: {...orvexType.footnote, textAlign: 'center'},
});
