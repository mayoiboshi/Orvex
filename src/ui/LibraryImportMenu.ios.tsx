import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Button, Host, Image, Menu} from '@expo/ui/swift-ui';
import {accessibilityLabel, buttonStyle, contentShape, shapes, frame, menuIndicator, menuOrder, menuStyle} from '@expo/ui/swift-ui/modifiers';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexRadius} from './designTokens';
import type {LibraryImportMenuProps} from './LibraryImportMenu.types';

export function LibraryImportMenu({
  dark,
  tintColor,
  embedded = false,
  onImportVideo,
  onImportFolder,
  onManageMediaServers,
}: LibraryImportMenuProps) {
  return (
    <View style={[styles.trigger, embedded && styles.triggerEmbedded]}>
      {!embedded ? <OrvexGlassSurface testID="library-import-glass" style={styles.glass} /> : null}
      <Host matchContents colorScheme={dark ? 'dark' : 'light'} ignoreSafeArea="container" style={[styles.host, embedded && styles.hostEmbedded]}>
        <Menu label={<Image systemName="plus" size={19} color={tintColor} modifiers={[frame({width: embedded ? 40 : 44, height: embedded ? 40 : 44}), contentShape(shapes.rectangle())]} />} modifiers={[
          menuStyle('button'), buttonStyle('plain'), menuIndicator('hidden'), menuOrder('fixed'), accessibilityLabel('导入媒体'),
        ]}>
          <Button label="导入视频" systemImage="film" onPress={onImportVideo} />
          <Button label="导入文件夹" systemImage="folder.badge.plus" onPress={onImportFolder} />
          {onManageMediaServers ? (
            <Button label="添加 Emby / Jellyfin" systemImage="server.rack" onPress={onManageMediaServers} />
          ) : null}
        </Menu>
      </Host>
    </View>
  );
}
const styles = StyleSheet.create({
  trigger: {width: 44, height: 44, alignItems: 'center', justifyContent: 'center'},
  triggerEmbedded: {width: 40, height: 40},
  glass: {position: 'absolute', width: 40, height: 40, borderRadius: orvexRadius.capsule, overflow: 'hidden'},
  host: {width: 44, height: 44},
  hostEmbedded: {width: 40, height: 40},
});
