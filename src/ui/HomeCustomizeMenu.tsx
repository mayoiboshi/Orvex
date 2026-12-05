import React from 'react';
import {Pressable, StyleSheet} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {orvexRadius} from './designTokens';
import type {HomeCustomizeMenuProps} from './HomeCustomizeMenu.types';

export function HomeCustomizeMenu({
  tintColor,
  embedded = false,
  onOpenSheet,
}: HomeCustomizeMenuProps) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel="自定义首页"
      onPress={onOpenSheet}
      style={[styles.trigger, embedded && styles.triggerEmbedded]}
    >
      {!embedded ? <OrvexGlassSurface style={styles.glass} /> : null}
      <OrvexSymbol
        symbolName="slider.horizontal.3"
        pointSize={19}
        weight={2}
        tintHex={tintColor}
        style={styles.symbol}
        accessibilityElementsHidden
        importantForAccessibility="no"
      />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  trigger: {width: 44, height: 44, borderRadius: orvexRadius.capsule, overflow: 'hidden', alignItems: 'center', justifyContent: 'center'},
  triggerEmbedded: {width: 40, height: 40, borderRadius: orvexRadius.capsule},
  glass: {position: 'absolute', width: 40, height: 40, borderRadius: orvexRadius.capsule, overflow: 'hidden'},
  symbol: {width: 22, height: 22},
});
