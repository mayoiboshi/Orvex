import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Button, Host, Image, Menu, Picker, Section, Text, Toggle} from '@expo/ui/swift-ui';
import {accessibilityLabel, buttonStyle, contentShape, shapes, disabled, frame, menuIndicator, menuOrder, menuStyle, pickerStyle, tag} from '@expo/ui/swift-ui/modifiers';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import type {LibraryOptionsMenuProps} from './LibraryOptionsMenu.types';

/** Only presentation. All selection, persistence, scans and authorization stay with the caller. */
export function LibraryOptionsMenu(p: LibraryOptionsMenuProps) {
  const size = Number.isFinite(p.size) ? Math.max(44, p.size!) : 48;
  const selectionModifiers = [pickerStyle('inline'), disabled(!p.libraryReady)];
  return <View style={[s.host, {width: size, height: size}]}>
    <OrvexGlassSurface testID="library-options-glass" style={[StyleSheet.absoluteFill, s.glass, {borderRadius: size / 2}]} />
    <Host matchContents colorScheme={p.dark ? 'dark' : 'light'} ignoreSafeArea="container" style={{width: size, height: size}}>
    <Menu label={<Image systemName="ellipsis" size={20} color={p.foreground} modifiers={[frame({width: size, height: size}), contentShape(shapes.rectangle())]} />} modifiers={[
      menuStyle('button'), buttonStyle('plain'), menuIndicator('hidden'), menuOrder('fixed'), accessibilityLabel('媒体库选项'),
    ]}>
      <Section title="浏览">
        <Picker label="浏览方式" selection={p.workView ? 'works' : 'files'} modifiers={selectionModifiers}
          onSelectionChange={(value: string) => {
            if (p.libraryReady && (value === 'works' || value === 'files') && (value === 'works') !== p.workView) p.onWorkViewChange(value === 'works');
          }}>
          <Text modifiers={[tag('files')]}>文件</Text>
          <Text modifiers={[tag('works')]}>作品</Text>
        </Picker>
        <Toggle label="仅看未播放" systemImage="play.circle" isOn={p.onlyUnplayed}
          modifiers={[disabled(!p.libraryReady || (!p.hasMedia && !p.onlyUnplayed))]}
          onIsOnChange={value => { if (p.libraryReady && (p.hasMedia || p.onlyUnplayed) && value !== p.onlyUnplayed) p.onOnlyUnplayedChange(value); }} />
      </Section>
      <Section title="排序">
        <Picker label="排序方式" selection={p.sortField} modifiers={selectionModifiers}
          onSelectionChange={(value: string) => {
            if (p.libraryReady && (value === 'added' || value === 'name') && value !== p.sortField) p.onSortFieldChange(value);
          }}>
          <Text modifiers={[tag('added')]}>最近添加</Text>
          <Text modifiers={[tag('name')]}>名称</Text>
        </Picker>
        <Picker label="排列方向" selection={p.sortDescending ? 'desc' : 'asc'} modifiers={selectionModifiers}
          onSelectionChange={(value: string) => {
            if (p.libraryReady && (value === 'asc' || value === 'desc') && (value === 'desc') !== p.sortDescending) p.onSortDirectionChange();
          }}>
          <Text modifiers={[tag('asc')]}>升序</Text>
          <Text modifiers={[tag('desc')]}>降序</Text>
        </Picker>
      </Section>
      <Section title="显示">
        <Picker label="显示方式" selection={p.compactLibrary ? 'list' : 'grid'} modifiers={selectionModifiers}
          onSelectionChange={(value: string) => {
            if (p.libraryReady && (value === 'list' || value === 'grid') && (value === 'list') !== p.compactLibrary) p.onCompactLibraryChange(value === 'list');
          }}>
          <Text modifiers={[tag('grid')]}>网格</Text>
          <Text modifiers={[tag('list')]}>紧凑列表</Text>
        </Picker>
      </Section>
      <Section title="已授权文件夹">
        {p.folders.length === 0 ? <Button label="暂无已授权文件夹" systemImage="folder" modifiers={[disabled(true)]} /> : p.folders.map(folder => (
          <Menu key={folder.id} label={`${folder.name}（${folder.count} 个视频）${folder.issue ? ' · 需处理' : ''}${folder.active ? ' · 当前' : ''}`} systemImage="folder" modifiers={[menuOrder('fixed')]}>
            <Button label={`${folder.count} 个视频${folder.issue ? ` · ${folder.issue}` : ''}`} modifiers={[disabled(true)]} />
            <Button label="浏览文件夹" systemImage="folder" modifiers={[disabled(!p.libraryReady)]}
              onPress={() => { if (p.libraryReady) p.onBrowseFolder(folder.id); }} />
            <Button label="重新扫描" systemImage="arrow.clockwise" modifiers={[disabled(!p.libraryReady || p.folderBusy)]}
              onPress={() => { if (p.libraryReady && !p.folderBusy) p.onScanFolder(folder.id); }} />
            <Button label="重新授权" systemImage="key" modifiers={[disabled(!p.libraryReady || p.folderBusy)]}
              onPress={() => { if (p.libraryReady && !p.folderBusy) p.onReauthorizeFolder(folder.id); }} />
            {p.onRemoveFolder ? <Button label="移除文件夹" systemImage="trash" role="destructive" modifiers={[disabled(!p.libraryReady || p.folderBusy)]}
              onPress={() => { if (p.libraryReady && !p.folderBusy) p.onRemoveFolder?.(folder.id); }} /> : null}
          </Menu>
        ))}
      </Section>
    </Menu>
    </Host>
  </View>;
}
const s = StyleSheet.create({host: {flexShrink: 0}, glass: {overflow: 'hidden'}});
