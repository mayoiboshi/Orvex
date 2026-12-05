import React from 'react';
import {StyleSheet, View} from 'react-native';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {orvexDarkPalette, orvexRadius} from './designTokens';

export const workArtworkPalettes = ['#77749A', '#778D75', '#917B67', '#446B74'] as const;
const glyphs = ['moon.fill', 'rhombus.fill', 'triangle', 'circle.bottomhalf.filled'];
/** FNV-1a with avalanche: stable work key, not list position or representative episode. */
export function workArtworkSlot(key: string): number {
  /* eslint-disable no-bitwise -- FNV-1a mixes a 32-bit hash. */
  let hash = 2166136261;
  for (let index = 0; index < key.length; index += 1) hash = Math.imul(hash ^ key.charCodeAt(index), 16777619);
  hash ^= hash >>> 16;
  return (hash >>> 0) % workArtworkPalettes.length;
  /* eslint-enable no-bitwise */
}
export function LibraryWorkArtwork({workKey, compact}: {workKey: string; compact: boolean}) {
  const slot = workArtworkSlot(workKey);
  return <View testID="library-default-work-cover" pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
    style={[s.canvas, {backgroundImage: `linear-gradient(135deg, ${workArtworkPalettes[slot]} 0%, #152131 100%)`}]}>
    <View style={s.orbit} />
    <OrvexSymbol symbolName={glyphs[slot]} pointSize={compact ? 14 : 27} weight={1} tintHex="#DEDDE7"
      style={[s.glyph, compact && s.compactGlyph]} />
  </View>;
}
const s = StyleSheet.create({
  canvas: {position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, backgroundColor: '#152131', overflow: 'hidden'},
  orbit: {position: 'absolute', width: '80%', aspectRatio: 1, right: '-20%', top: '-13%', borderRadius: orvexRadius.capsule,
    borderWidth: 1, borderColor: orvexDarkPalette.border},
  glyph: {position: 'absolute', left: '15%', bottom: '13%', width: 30, height: 30, opacity: 0.8},
  compactGlyph: {width: 17, height: 17},
});
