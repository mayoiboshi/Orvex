import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {Button, Host, Image, Menu} from '@expo/ui/swift-ui';
import {LibraryImportMenu} from './LibraryImportMenu.ios';
import {OrvexGlassSurface, OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';
import {orvexRadius} from './designTokens';


jest.mock('@expo/ui/swift-ui', () => {
  const R = require('react');
  const {View} = require('react-native');
  return Object.fromEntries(['Button', 'Host', 'Image', 'Menu'].map(name => [name,
    (props: Record<string, unknown>) => R.createElement(View, {...props, mockComponent: name}),
  ]));
});

test('single-tap plus shows two native choices in fixed order, each calling only its own handler', async () => {
  const video = jest.fn();
  const folder = jest.fn();
  let renderer!: Renderer.ReactTestRenderer;
  await act(() => {renderer = Renderer.create(<LibraryImportMenu dark tintColor="#ABC" onImportVideo={video} onImportFolder={folder} />);});
  try {
    expect(renderer.root.findByType(Host).props.colorScheme).toBe('dark');
    const menu = renderer.root.findByType(Menu);
    expect(menu.props.label.type).toBe(Image);
    expect(menu.props.label.props.systemName).toBe('plus');
    expect(menu.props.label.props.modifiers).toContainEqual({name: 'frame', value: {width: 44, height: 44}});
    expect(renderer.root.findByType(OrvexGlassSurface).props.style).toEqual(expect.objectContaining({width: 40, height: 40, borderRadius: orvexRadius.capsule}));
    expect(menu.props.onPrimaryAction).toBeUndefined();
    expect(menu.props.label.props.modifiers[1]).toEqual({name: 'contentShape', value: {type: 'rectangle'}});
    expect(menu.props.modifiers).toEqual(expect.arrayContaining([
      {name: 'menuOrder', value: 'fixed'},
      {name: 'accessibilityLabel', value: '导入媒体'},
      {name: 'buttonStyle', value: 'plain'}, {name: 'menuIndicator', value: 'hidden'},
    ]));
    const items = menu.findAllByType(Button);
    expect(items.map(node => node.props.label)).toEqual(['导入视频', '导入文件夹']);
    expect(video).not.toHaveBeenCalled();
    expect(folder).not.toHaveBeenCalled();
    await act(() => items[0].props.onPress());
    expect(video).toHaveBeenCalledTimes(1);
    expect(folder).not.toHaveBeenCalled();
    await act(() => items[1].props.onPress());
    expect(folder).toHaveBeenCalledTimes(1);
    expect(video).toHaveBeenCalledTimes(1);
  } finally {await act(() => renderer.unmount());}
});

test('native plus follows the app’s reduced-transparency preference', async () => {
  let renderer!: Renderer.ReactTestRenderer;
  await act(() => {renderer = Renderer.create(
    <OrvexGlassSurfaceProvider dark={false} reduceTransparency>
      <LibraryImportMenu dark={false} tintColor="#123" onImportVideo={jest.fn()} onImportFolder={jest.fn()} />
    </OrvexGlassSurfaceProvider>,
  );});
  try {
    expect(renderer.root.findByType(Host).props.colorScheme).toBe('light');
    expect(renderer.root.findByType(Menu).props.modifiers).toContainEqual({name: 'buttonStyle', value: 'plain'});
    expect(renderer.root.findByType(OrvexGlassSurface).findAll(node => node.props.reduceTransparency === true).length).toBeGreaterThan(0);
  } finally {await act(() => renderer.unmount());}
});

test('shows Emby / Jellyfin server option when onManageMediaServers is provided', async () => {
  const manage = jest.fn();
  let renderer!: Renderer.ReactTestRenderer;
  await act(() => {
    renderer = Renderer.create(
      <LibraryImportMenu
        dark={false}
        tintColor="#123"
        onImportVideo={jest.fn()}
        onImportFolder={jest.fn()}
        onManageMediaServers={manage}
      />,
    );
  });
  try {
    const items = renderer.root.findByType(Menu).findAllByType(Button);
    expect(items.map(node => node.props.label)).toEqual(['导入视频', '导入文件夹', '添加 Emby / Jellyfin']);
    await act(() => items[2].props.onPress());
    expect(manage).toHaveBeenCalledTimes(1);
  } finally {
    await act(() => renderer.unmount());
  }
});
