import {StyleSheet} from 'react-native';

export type OrvexPalette = Readonly<{
  canvas: string;
  surface: string;
  surfaceSecondary: string;
  surfaceElevated: string;
  label: string;
  labelSecondary: string;
  labelTertiary: string;
  separator: string;
  border: string;
  fill: string;
  fillSecondary: string;
  accent: string;
  accentSoft: string;
  onAccent: string;
  danger: string;
  dangerSoft: string;
  success: string;
  artworkPlaceholder: string;
  heroFallback: string;
  onMedia: string;
  mediaScrim: string;
}>;

export const orvexLightPalette: OrvexPalette = {
  canvas: '#F2F4F8',
  surface: '#FFFFFF',
  surfaceSecondary: '#F6F7FA',
  surfaceElevated: '#FFFFFF',
  label: '#0D1220',
  labelSecondary: 'rgba(40,48,66,0.68)',
  labelTertiary: 'rgba(40,48,66,0.42)',
  separator: 'rgba(30,40,60,0.10)',
  border: 'rgba(100,120,155,0.18)',
  fill: 'rgba(120,130,150,0.14)',
  fillSecondary: 'rgba(20,30,60,0.08)',
  accent: '#2F6BFF',
  accentSoft: 'rgba(47,107,255,0.12)',
  onAccent: '#FFFFFF',
  danger: '#E5484D',
  dangerSoft: 'rgba(229,72,77,0.12)',
  success: '#2DA44E',
  artworkPlaceholder: '#E1EAF3',
  heroFallback: '#132234',
  onMedia: '#FFFFFF',
  mediaScrim: 'rgba(0,0,0,0.42)',
};

export const orvexDarkPalette: OrvexPalette = {
  canvas: '#07090E',
  surface: '#13161D',
  surfaceSecondary: '#1A1E27',
  surfaceElevated: '#1E222C',
  label: '#F3F5FA',
  labelSecondary: 'rgba(225,232,245,0.62)',
  labelTertiary: 'rgba(225,232,245,0.36)',
  separator: 'rgba(255,255,255,0.09)',
  border: 'rgba(135,152,182,0.28)',
  fill: 'rgba(140,150,175,0.16)',
  fillSecondary: 'rgba(255,255,255,0.08)',
  accent: '#6E9BFF',
  accentSoft: 'rgba(110,155,255,0.16)',
  onAccent: '#06102A',
  danger: '#FF6369',
  dangerSoft: 'rgba(255,99,105,0.16)',
  success: '#4CC38A',
  artworkPlaceholder: '#23364D',
  heroFallback: '#132234',
  onMedia: '#FFFFFF',
  mediaScrim: 'rgba(0,0,0,0.42)',
};

export function getOrvexTheme(dark: boolean): OrvexPalette {
  return dark ? orvexDarkPalette : orvexLightPalette;
}

/** 6-step concentric radius scale (inner = outer - padding) plus decorative micro-radii. */
export const orvexRadius = {
  hair: 2,
  tick: 4,
  xs: 8,
  s: 12,
  m: 16,
  l: 22,
  xl: 28,
  capsule: 999,
} as const;

/** 4pt spacing grid. */
export const orvexSpace = {
  1: 4,
  2: 8,
  3: 12,
  4: 16,
  5: 20,
  6: 24,
  8: 32,
} as const;

/** Aligned with iOS Dynamic Type scale. */
export const orvexType = {
  largeTitle: {fontSize: 34, lineHeight: 41, fontWeight: '700' as const, letterSpacing: 0.2},
  title1: {fontSize: 28, lineHeight: 34, fontWeight: '700' as const},
  title2: {fontSize: 22, lineHeight: 28, fontWeight: '700' as const},
  title3: {fontSize: 20, lineHeight: 25, fontWeight: '600' as const},
  headline: {fontSize: 17, lineHeight: 22, fontWeight: '600' as const},
  body: {fontSize: 17, lineHeight: 22, fontWeight: '400' as const},
  callout: {fontSize: 16, lineHeight: 21, fontWeight: '400' as const},
  subhead: {fontSize: 15, lineHeight: 20, fontWeight: '400' as const},
  footnote: {fontSize: 13, lineHeight: 18, fontWeight: '400' as const},
  caption: {fontSize: 12, lineHeight: 16, fontWeight: '400' as const},
  caption2: {fontSize: 11, lineHeight: 13, fontWeight: '500' as const},
} as const;

export function orvexPageInset(width: number): number {
  return width >= 768 ? orvexSpace[8] : orvexSpace[5];
}

export const orvexHairline = StyleSheet.hairlineWidth;
