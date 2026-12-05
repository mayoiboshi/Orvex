import React from 'react';
import {Alert, Pressable, StyleSheet} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {orvexRadius} from './designTokens';
import type {LibraryImportMenuProps} from './LibraryImportMenu.types';

export function LibraryImportMenu({
  tintColor,
  embedded = false,
  onImportVideo,
  onImportFolder,
  onManageMediaServers,
}: LibraryImportMenuProps) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel="导入媒体" style={[styles.trigger, embedded && styles.triggerEmbedded]}
      onPress={() => Alert.alert('导入媒体', undefined, [
        {text: '导入视频', onPress: onImportVideo},
        {text: '导入文件夹', onPress: onImportFolder},
        ...(onManageMediaServers
          ? [{text: '添加 Emby / Jellyfin', onPress: onManageMediaServers}]
          : []),
        {text: '取消', style: 'cancel'},
      ])}>
      {!embedded ? <OrvexGlassSurface testID="library-import-glass" style={styles.glass} /> : null}
      <OrvexSymbol symbolName="plus" pointSize={19} weight={2} tintHex={tintColor}
        style={styles.symbol} accessibilityElementsHidden importantForAccessibility="no" />
    </Pressable>
  );
}
const styles = StyleSheet.create({
  trigger: {width: 44, height: 44, borderRadius: orvexRadius.capsule, overflow: 'hidden', alignItems: 'center', justifyContent: 'center'},
  triggerEmbedded: {width: 40, height: 40, borderRadius: orvexRadius.capsule},
  glass: {position: 'absolute', width: 40, height: 40, borderRadius: orvexRadius.capsule, overflow: 'hidden'},
  symbol: {width: 22, height: 22},
});
