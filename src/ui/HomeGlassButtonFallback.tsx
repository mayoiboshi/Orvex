import React from 'react';
import {Pressable, StyleSheet, Text} from 'react-native';
import {orvexType} from './designTokens';
import type {HomeGlassButtonProps} from './HomeGlassButton.types';

/** Non-iOS fallback. Does not load SwiftUI or claim a native glass material. */
export function HomeGlassButton({label, onPress, disabled = false, iconOnly = false, tintColor}: HomeGlassButtonProps) {
  return <Pressable accessibilityRole="button" accessibilityLabel={label} accessibilityState={{disabled}}
    disabled={disabled} onPress={() => {if (!disabled) onPress();}}
    style={[styles.button, iconOnly && styles.icon, disabled && styles.disabled]}>
    <Text style={[styles.text, {color: tintColor}]}>{iconOnly ? '⋯' : label}</Text>
  </Pressable>;
}
const styles = StyleSheet.create({button: {minHeight:44, minWidth:44, paddingHorizontal:12, justifyContent:'center', alignItems:'center'}, icon:{width:44}, text:{...orvexType.footnote,fontWeight:'600'}, disabled:{opacity:0.4}});
