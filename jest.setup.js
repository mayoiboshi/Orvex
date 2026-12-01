/* eslint-env jest */

jest.mock('@react-native-async-storage/async-storage', () => {
  const values = new Map();
  return {
    __esModule: true,
    default: {
      getItem: jest.fn(async key => values.get(key) ?? null),
      setItem: jest.fn(async (key, value) => values.set(key, value)),
      removeItem: jest.fn(async key => values.delete(key)),
      clear: jest.fn(async () => values.clear()),
      getAllKeys: jest.fn(async () => [...values.keys()]),
      multiGet: jest.fn(async keys => keys.map(key => [key, values.get(key) ?? null])),
    },
  };
});

// UIKit is not executed by Jest. This stand-in tests JS state/events only, not glass or hit targets.
jest.mock('./specs/OrvexSystemTabsNativeComponent', () => {
  const React = require('react');
  const {View, Pressable} = require('react-native');
  return {__esModule: true, default: props => React.createElement(View, {...props, testID: props.barHidden ? 'system-tabs-hidden' : 'bottom-tab-bar'},
    props.barHidden ? null : JSON.parse(props.itemsJson || '[]').map((item, index) => React.createElement(Pressable, {
      key: item.title, testID: `tab-${({首页: 'home', 媒体库: 'library', 探索: 'explore', 播放记录: 'history', 设置: 'settings'}[item.title] || ['home', 'library', 'explore', 'history', 'settings'][index])}`, accessibilityLabel: item.title, accessibilityRole: 'tab',
      accessibilityState: {selected: props.selectedIndex === index},
      onPress: () => props.onTabEvent?.({nativeEvent: {type: 'select', index, bottomInset: 0}}),
    })))};
});

// SwiftUI is not executed by Jest. Preserve button callback/accessibility/disabled
// semantics for sheet tests; these mocks do not prove native layout, glass or taps.
jest.mock('@expo/ui/swift-ui/modifiers', () => ({
  ...Object.fromEntries(
    ['accessibilityLabel', 'buttonStyle', 'contentShape', 'controlSize', 'disabled', 'frame', 'labelStyle', 'tint', 'menuIndicator', 'menuStyle', 'pickerStyle', 'tag', 'menuOrder']
      .map(name => [name, value => ({name, value})]),
  ),
  shapes: {rectangle: () => ({type: 'rectangle'})},
}));
jest.mock('@expo/ui/swift-ui', () => {
  const React = require('react');
  const {View, Pressable, Text} = require('react-native');
  return {
    Host: ({children, style}) => React.createElement(View, {style}, children),
    Image: props => React.createElement(View, props),
    Text: ({children}) => React.createElement(Text, null, children),
    Menu: ({children, modifiers = [], ...props}) => React.createElement(View, {...props,
      accessibilityLabel: modifiers.find(item => item.name === 'accessibilityLabel')?.value}, children),
    Picker: props => React.createElement(View, props),
    Button: ({label, onPress, modifiers = []}) => {
      const value = name => modifiers.find(item => item.name === name)?.value;
      const disabled = value('disabled') === true;
      return React.createElement(Pressable, {onPress, disabled, accessibilityRole: 'button',
        accessibilityLabel: value('accessibilityLabel') || label, accessibilityState: {disabled}},
      React.createElement(Text, null, label));
    },
  };
});

// Native recognizer is not executed here: integration tests inject completion events.
jest.mock('./specs/OrvexEdgeBackViewNativeComponent', () => {
  const React = require('react'); const {View} = require('react-native');
  return {__esModule: true, default: props => React.createElement(View, props)};
});

// Settings stack/table stand-in: validates events and state only, not native UIKit gestures.
jest.mock('./specs/OrvexSettingsNativeComponent', () => {
  const React = require('react');
  const {View, Pressable, Text, Switch} = require('react-native');
  return {__esModule: true, default: function SettingsMock(props) {
    const [category, setCategory] = React.useState(null);
    const model = JSON.parse(props.modelJson || '[]');
    const selected = model.find(item => item.id === category);
    const emit = event => props.onSettingsEvent?.({nativeEvent: event});
    const open = id => {setCategory(id); emit({type: 'navigation', depth: id ? 1 : 0, id: '', value: false});};
    return React.createElement(View, props,
      React.createElement(Text, {accessibilityRole: 'header'}, selected?.title || '设置'),
      selected ? React.createElement(Pressable, {accessibilityLabel: '返回设置', onPress: () => open(null)}) : null,
      ...(selected ? selected.rows : model).map(row => row.kind === 'toggle' ? React.createElement(Switch, {
        key: row.id, accessibilityLabel: row.title, disabled: row.disabled, value: row.on,
        onValueChange: value => emit({type: 'toggle', id: row.id, value, depth: 1}),
      }) : React.createElement(Pressable, {key: row.id, accessibilityLabel: row.title, disabled: row.disabled,
        onPress: () => selected ? emit({type: 'action', id: row.id, value: false, depth: 1}) : open(row.id)},
        React.createElement(Text, null, row.title), React.createElement(Text, null, row.value), React.createElement(Text, null, row.detail))),
      selected?.footer ? React.createElement(Text, null, selected.footer) : null);
  }};
});
