import React from 'react';
import {Alert, Platform, Pressable, StyleSheet} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {orvexRadius} from './designTokens';
import type {LibraryOptionsMenuProps} from './LibraryOptionsMenu.types';

/** Non-iOS/Jest fallback: platform alert actions, not a claimed native iOS Menu. */
export function LibraryOptionsMenu(p: LibraryOptionsMenuProps) {
  const size = Number.isFinite(p.size) ? Math.max(44, p.size!) : 48;
  const choose = (title: string, items: {text: string; onPress?: () => void}[]): void => {
    // Android Alert has a three-button limit; never drop the remaining actions.
    const visible = Platform.OS === 'android' && items.length > 2
      ? [items[0], {text: '更多…', onPress: () => choose(title, items.slice(1))}]
      : items;
    Alert.alert(title, undefined, [...visible, {text: '取消', style: 'cancel'}]);
  };
  const selected = (yes: boolean, label: string) => `${yes ? '✓ ' : ''}${label}`;
  const open = () => choose('媒体库选项', [
    ...(p.libraryReady ? [
      {text: '浏览方式', onPress: () => choose('浏览方式', [
        {text: selected(!p.workView, '文件'), onPress: () => p.onWorkViewChange(false)},
        {text: selected(p.workView, '作品'), onPress: () => p.onWorkViewChange(true)},
      ])},
      ...(p.hasMedia || p.onlyUnplayed ? [{text: selected(p.onlyUnplayed, '仅看未播放'), onPress: () => p.onOnlyUnplayedChange(!p.onlyUnplayed)}] : []),
      {text: '排序', onPress: () => choose('排序', [
        {text: selected(p.sortField === 'added', '最近添加'), onPress: () => p.onSortFieldChange('added')},
        {text: selected(p.sortField === 'name', '名称'), onPress: () => p.onSortFieldChange('name')},
        {text: selected(!p.sortDescending, '升序'), onPress: () => { if (p.sortDescending) p.onSortDirectionChange(); }},
        {text: selected(p.sortDescending, '降序'), onPress: () => { if (!p.sortDescending) p.onSortDirectionChange(); }},
      ])},
      {text: '显示方式', onPress: () => choose('显示方式', [
        {text: selected(!p.compactLibrary, '网格'), onPress: () => p.onCompactLibraryChange(false)},
        {text: selected(p.compactLibrary, '紧凑列表'), onPress: () => p.onCompactLibraryChange(true)},
      ])},
    ] : [{text: '媒体库正在加载'}]),
    {text: '已授权文件夹', onPress: () => choose('已授权文件夹', p.folders.length ? p.folders.map(folder => ({
      text: `${folder.name} · ${folder.count} 个视频${folder.active ? ' · 当前' : ''}${folder.issue ? ' · 需要检查授权' : ''}`,
      onPress: () => choose(folder.name, p.libraryReady ? [
        {text: '浏览文件夹', onPress: () => p.onBrowseFolder(folder.id)},
        ...(!p.folderBusy ? [
          {text: '重新扫描', onPress: () => p.onScanFolder(folder.id)},
          {text: '重新授权', onPress: () => p.onReauthorizeFolder(folder.id)},
          ...(p.onRemoveFolder ? [{text: '移除文件夹', onPress: () => p.onRemoveFolder?.(folder.id)}] : []),
        ] : [{text: '文件夹操作进行中'}]),
      ] : [{text: '媒体库正在加载'}]),
    })) : [{text: '暂无已授权文件夹'}])},
  ]);
  return <Pressable testID="library-options-trigger" accessibilityRole="button" accessibilityLabel="媒体库选项" style={[s.trigger, {width: size, height: size, borderRadius: size / 2}]} onPress={open}>
    <OrvexGlassSurface testID="library-options-glass" style={StyleSheet.absoluteFill} />
    <OrvexSymbol symbolName="ellipsis" pointSize={20} weight={2} tintHex={p.foreground} style={s.icon}
      accessibilityElementsHidden importantForAccessibility="no" />
  </Pressable>;
}
const s = StyleSheet.create({trigger: {width: 44, height: 44, borderRadius: orvexRadius.capsule, overflow: 'hidden', alignItems: 'center', justifyContent: 'center'}, icon: {width: 22, height: 22}});
