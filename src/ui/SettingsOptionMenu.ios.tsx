import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Button, Host, Menu} from '@expo/ui/swift-ui';
import {
  accessibilityLabel,
  buttonStyle,
  disabled,
  menuIndicator,
  menuOrder,
  menuStyle,
  tint,
} from '@expo/ui/swift-ui/modifiers';
import type {SettingsOptionMenuProps} from './SettingsOptionMenu.types';

export function SettingsOptionMenu({
  title,
  value,
  options,
  dark,
  tintColor,
  disabled: isDisabled = false,
  onSelect,
}: SettingsOptionMenuProps) {
  return (
    <View style={styles.hostWrap}>
      <Host matchContents colorScheme={dark ? 'dark' : 'light'} ignoreSafeArea="container">
        <Menu
          label={`${value} ⌄`}
          modifiers={[
            menuStyle('button'),
            buttonStyle('plain'),
            menuIndicator('hidden'),
            menuOrder('fixed'),
            tint(tintColor),
            disabled(Boolean(isDisabled)),
            accessibilityLabel(`${title}，${value}`),
          ]}
        >
          {options.map(option => (
            <Button
              key={option.value}
              label={option.label}
              systemImage={option.selected ? 'checkmark' : undefined}
              onPress={() => onSelect(option.value)}
            />
          ))}
        </Menu>
      </Host>
    </View>
  );
}

const styles = StyleSheet.create({
  hostWrap: {minHeight: 34, justifyContent: 'center', alignItems: 'flex-end', flexShrink: 0},
});
