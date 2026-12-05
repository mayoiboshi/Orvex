import React from 'react';
import {Alert, Pressable, StyleSheet, Text} from 'react-native';
import {orvexType} from './designTokens';
import type {SettingsOptionMenuProps} from './SettingsOptionMenu.types';

export function SettingsOptionMenu({
  title,
  value,
  options,
  tintColor,
  disabled = false,
  onSelect,
}: SettingsOptionMenuProps) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`${title}，${value}`}
      disabled={disabled}
      onPress={() => Alert.alert(title, undefined, [
        ...options.map(option => ({
          text: `${option.selected ? '✓ ' : ''}${option.label}`,
          onPress: () => onSelect(option.value),
        })),
        {text: '取消', style: 'cancel'},
      ])}
      style={styles.trigger}
    >
      <Text style={[styles.valueText, {color: tintColor}]}>{value}  ⌄</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  trigger: {minHeight: 34, justifyContent: 'center', alignItems: 'flex-end', flexShrink: 0},
  valueText: {...orvexType.footnote},
});
