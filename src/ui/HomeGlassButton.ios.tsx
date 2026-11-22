import React from 'react';
import {StyleSheet} from 'react-native';
import {Button, Host} from '@expo/ui/swift-ui';
import {accessibilityLabel, buttonStyle, controlSize, disabled as nativeDisabled, frame, labelStyle, tint} from '@expo/ui/swift-ui/modifiers';
import {useOrvexReduceTransparency} from '../native/OrvexGlassSurface';
import type {HomeGlassButtonProps} from './HomeGlassButton.types';

/** Three-control pilot only. The SwiftUI Button owns interaction and accessibility. */
export function HomeGlassButton({label, onPress, disabled = false, iconOnly = false, dark, tintColor}: HomeGlassButtonProps) {
  const reduceTransparency = useOrvexReduceTransparency();
  return <Host matchContents colorScheme={dark ? 'dark' : 'light'} ignoreSafeArea="container"
    style={styles.host}>
    <Button label={label} systemImage={iconOnly ? 'ellipsis' : undefined}
      onPress={() => {if (!disabled) onPress();}}
      modifiers={[buttonStyle(reduceTransparency ? 'borderedProminent' : 'glass'),
        controlSize('large'), tint(reduceTransparency ? '#334155' : tintColor),
        ...(iconOnly ? [labelStyle('iconOnly')] : []),
        frame({minWidth:44, minHeight:44}), nativeDisabled(disabled), accessibilityLabel(label)]} />
  </Host>;
}
const styles = StyleSheet.create({host:{minHeight:44,minWidth:44}});
