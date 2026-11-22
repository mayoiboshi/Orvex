import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {Button, Host} from '@expo/ui/swift-ui';
import {HomeGlassButton} from './HomeGlassButton.ios';
import {OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';
import {HomeGlassButton as FallbackButton} from './HomeGlassButtonFallback';

jest.mock('@expo/ui/swift-ui', () => {
  const R = require('react'); const {View} = require('react-native');
  return {Host: (props: object) => R.createElement(View, props), Button: (props: object) => R.createElement(View, props)};
});
jest.mock('@expo/ui/swift-ui/modifiers', () => Object.fromEntries(
  ['accessibilityLabel','buttonStyle','controlSize','disabled','frame','labelStyle','tint']
    .map(name => [name, (value: unknown) => ({name,value})]),
));

test('iOS ellipsis uses subdued system glass with symbol, single accessibility owner and explicit theme', async () => {
  const onPress = jest.fn(); let r!: Renderer.ReactTestRenderer;
  await act(() => {r=Renderer.create(<HomeGlassButton label="自定义首页" iconOnly dark tintColor="#AAAAAA" onPress={onPress} />);});
  try {
    const host=r.root.findByType(Host); const button=r.root.findByType(Button);
    expect(host.props.colorScheme).toBe('dark'); expect(host.props.matchContents).toBe(true);
    expect(host.props.ignoreSafeArea).toBe('container'); expect(host.props.accessibilityLabel).toBeUndefined();
    expect(button.props.systemImage).toBe('ellipsis');
    expect(button.props.modifiers).toEqual(expect.arrayContaining([
      {name:'buttonStyle',value:'glass'}, {name:'labelStyle',value:'iconOnly'},
      {name:'controlSize',value:'large'}, {name:'frame',value:{minWidth:44,minHeight:44}},
      {name:'accessibilityLabel',value:'自定义首页'},
    ]));
    await act(() => button.props.onPress()); expect(onPress).toHaveBeenCalledTimes(1);
  } finally {await act(() => r.unmount());}
});
test('native disabled modifier and JS guard agree; text button follows app light appearance', async () => {
  const onPress=jest.fn();let r!:Renderer.ReactTestRenderer;
  await act(() => {r=Renderer.create(<HomeGlassButton label="保存首页" disabled dark={false} tintColor="#111111" onPress={onPress} />);});
  try {
    expect(r.root.findByType(Host).props.colorScheme).toBe('light');
    const button=r.root.findByType(Button);
    expect(button.props.systemImage).toBeUndefined();
    expect(button.props.modifiers).toContainEqual({name:'disabled',value:true});
    await act(() => button.props.onPress());expect(onPress).not.toHaveBeenCalled();
  } finally {await act(() => r.unmount());}
});
test('non-iOS fallback has no SwiftUI host and preserves disabled accessible action', async () => {
  const onPress=jest.fn();let r!:Renderer.ReactTestRenderer;
  await act(() => {r=Renderer.create(<FallbackButton label="取消" disabled dark tintColor="#FFF" onPress={onPress} />);});
  try {
    expect(r.root.findAllByType(Host)).toHaveLength(0);
    const control=r.root.findAllByProps({accessibilityLabel:'取消'}).find(n=>typeof n.props.onPress==='function')!;
    expect(control.props.accessibilityState).toEqual({disabled:true});
    await act(() => control.props.onPress());expect(onPress).not.toHaveBeenCalled();
  } finally {await act(() => r.unmount());}
});

test('Orvex reduced transparency uses an opaque native button style instead of glass', async () => {
  let r!: Renderer.ReactTestRenderer;
  await act(() => {
    r = Renderer.create(
      <OrvexGlassSurfaceProvider dark={false} reduceTransparency>
        <HomeGlassButton label="保存首页" dark={false} tintColor="#111111" onPress={jest.fn()} />
      </OrvexGlassSurfaceProvider>,
    );
  });
  try {
    const mods = r.root.findByType(Button).props.modifiers;
    expect(mods).toContainEqual({name: 'buttonStyle', value: 'borderedProminent'});
    expect(mods).not.toContainEqual({name: 'buttonStyle', value: 'glass'});
  } finally {
    await act(() => r.unmount());
  }
});
