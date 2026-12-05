import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Button, Host, Image, Menu} from '@expo/ui/swift-ui';
import {
  accessibilityLabel,
  buttonStyle,
  contentShape,
  disabled,
  frame,
  menuIndicator,
  menuOrder,
  menuStyle,
  shapes,
} from '@expo/ui/swift-ui/modifiers';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexRadius} from './designTokens';
import type {HomeCustomizeMenuProps} from './HomeCustomizeMenu.types';

export function HomeCustomizeMenu({
  dark,
  tintColor,
  embedded = false,
  modules,
  loaded,
  onToggleModule,
  onOpenSheet,
}: HomeCustomizeMenuProps) {
  return (
    <View style={[styles.trigger, embedded && styles.triggerEmbedded]}>
      {!embedded ? <OrvexGlassSurface style={styles.glass} /> : null}
      <Host matchContents colorScheme={dark ? 'dark' : 'light'} ignoreSafeArea="container" style={[styles.host, embedded && styles.hostEmbedded]}>
        <Menu
          label={<Image systemName="slider.horizontal.3" size={19} color={tintColor} modifiers={[frame({width: embedded ? 40 : 44, height: embedded ? 40 : 44}), contentShape(shapes.rectangle())]} />}
          modifiers={[
            menuStyle('button'),
            buttonStyle('plain'),
            menuIndicator('hidden'),
            menuOrder('fixed'),
            accessibilityLabel('自定义首页'),
          ]}
        >
          {modules.map(module => (
            <Button
              key={module.id}
              label={module.name}
              systemImage={module.visible ? 'checkmark' : undefined}
              modifiers={[disabled(!loaded)]}
              onPress={() => onToggleModule(module.id)}
            />
          ))}
          <Button label="排序与智能分类…" systemImage="slider.horizontal.3" onPress={onOpenSheet} />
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
