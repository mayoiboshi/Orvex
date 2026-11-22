import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {Button, Host, Image, Menu, Picker, Section, Toggle} from '@expo/ui/swift-ui';
import {LibraryOptionsMenu} from './LibraryOptionsMenu.ios';
import {OrvexGlassSurface, OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';
import type {LibraryOptionsMenuProps} from './LibraryOptionsMenu.types';

jest.mock('@expo/ui/swift-ui', () => {
  const R = require('react');
  const {View} = require('react-native');
  return Object.fromEntries(['Button', 'Host', 'Image', 'Menu', 'Picker', 'Section', 'Text', 'Toggle'].map(name => [name,
    (props: Record<string, unknown>) => R.createElement(View, {...props, mockComponent: name}),
  ]));
});
const props = (): LibraryOptionsMenuProps => ({
  dark: true, foreground: '#fff', secondary: '#aaa', accent: '#f00', libraryReady: true, hasMedia: true,
  workView: true, onWorkViewChange: jest.fn(), onlyUnplayed: false, onOnlyUnplayedChange: jest.fn(),
  compactLibrary: false, onCompactLibraryChange: jest.fn(), sortField: 'added', onSortFieldChange: jest.fn(),
  sortDescending: true, onSortDirectionChange: jest.fn(), folders: [{id: 'f1', name: '本地', count: 4, active: true}],
  folderBusy: false, onBrowseFolder: jest.fn(), onScanFolder: jest.fn(), onReauthorizeFolder: jest.fn(), onRemoveFolder: jest.fn(),
});

test('native ellipsis groups existing actions with selection state and exact folder callbacks', async () => {
  const p = props(); let tree!: Renderer.ReactTestRenderer;
  await act(() => {tree = Renderer.create(<LibraryOptionsMenu {...p} />);});
  try {
    const menu = tree.root.findAllByType(Menu)[0];
    expect(menu.props.label.type).toBe(Image);
    expect(menu.props.label.props.systemName).toBe('ellipsis');
    expect(menu.props.label.props.modifiers).toContainEqual({name: 'frame', value: {width: 48, height: 48}});
    expect(tree.root.findByType(Host).props.style).toEqual({width: 48, height: 48});
    expect(menu.props.onPrimaryAction).toBeUndefined();
    expect(menu.props.label.props.modifiers[1]).toEqual({name: 'contentShape', value: {type: 'rectangle'}});
    expect(menu.props.modifiers).toEqual(expect.arrayContaining([
      {name: 'menuOrder', value: 'fixed'},
      {name: 'buttonStyle', value: 'plain'}, {name: 'menuIndicator', value: 'hidden'}, {name: 'accessibilityLabel', value: '媒体库选项'},
    ]));
    expect(tree.root.findAllByType(Section).map(n => n.props.title)).toEqual(['浏览', '排序', '显示', '已授权文件夹']);
    const pickers = tree.root.findAllByType(Picker);
    expect(pickers.map(n => [n.props.label, n.props.selection])).toEqual([
      ['浏览方式', 'works'], ['排序方式', 'added'], ['排列方向', 'desc'], ['显示方式', 'grid'],
    ]);
    await act(() => {
      pickers[0].props.onSelectionChange('files'); pickers[1].props.onSelectionChange('name');
      pickers[2].props.onSelectionChange('asc'); pickers[3].props.onSelectionChange('list');
      tree.root.findByType(Toggle).props.onIsOnChange(true);
    });
    expect(p.onWorkViewChange).toHaveBeenCalledWith(false);
    expect(p.onSortFieldChange).toHaveBeenCalledWith('name');
    expect(p.onSortDirectionChange).toHaveBeenCalledTimes(1);
    expect(p.onCompactLibraryChange).toHaveBeenCalledWith(true);
    expect(p.onOnlyUnplayedChange).toHaveBeenCalledWith(true);
    for (const label of ['浏览文件夹', '重新扫描', '重新授权', '移除文件夹']) {
      await act(() => tree.root.findAllByType(Button).find(n => n.props.label === label)!.props.onPress());
    }
    expect(p.onBrowseFolder).toHaveBeenCalledWith('f1');
    expect(p.onScanFolder).toHaveBeenCalledWith('f1');
    expect(p.onReauthorizeFolder).toHaveBeenCalledWith('f1');
    expect(p.onRemoveFolder).toHaveBeenCalledWith('f1');
  } finally {await act(() => tree.unmount());}
});

test('busy actions reject callbacks, reduced transparency and unavailable folders stay explicit', async () => {
  const p = {...props(), folderBusy: true}; let tree!: Renderer.ReactTestRenderer;
  await act(() => {tree = Renderer.create(<OrvexGlassSurfaceProvider dark={false} reduceTransparency><LibraryOptionsMenu {...p} dark={false} size={58} /></OrvexGlassSurfaceProvider>);});
  try {
    expect(tree.root.findByType(Host).props.colorScheme).toBe('light');
    expect(tree.root.findByType(Host).props.style).toEqual({width: 58, height: 58});
    expect(tree.root.findByType(OrvexGlassSurface).findAll(node => node.props.reduceTransparency === true).length).toBeGreaterThan(0);
    expect(tree.root.findAllByType(Menu)[0].props.modifiers).toContainEqual({name: 'buttonStyle', value: 'plain'});
    for (const label of ['重新扫描', '重新授权']) {
      const button = tree.root.findAllByType(Button).find(n => n.props.label === label)!;
      expect(button.props.modifiers).toContainEqual({name: 'disabled', value: true});
      await act(() => button.props.onPress());
    }
    expect(p.onScanFolder).not.toHaveBeenCalled(); expect(p.onReauthorizeFolder).not.toHaveBeenCalled();
    await act(() => tree.update(<LibraryOptionsMenu {...p} libraryReady={false} folders={[]} />));
    const unavailable = tree.root.findByType(Button);
    expect(unavailable.props.label).toBe('暂无已授权文件夹');
    expect(unavailable.props.onPress).toBeUndefined();
    await act(() => tree.root.findAllByType(Picker)[0].props.onSelectionChange('files'));
    expect(p.onWorkViewChange).not.toHaveBeenCalled();
  } finally {await act(() => tree.unmount());}
});
