import {
  getOrvexTheme,
  orvexDarkPalette,
  orvexLightPalette,
  orvexPageInset,
  orvexRadius,
  orvexSpace,
  orvexType,
} from './designTokens';

describe('designTokens', () => {
  test('returns matching light and dark palettes', () => {
    expect(getOrvexTheme(false)).toBe(orvexLightPalette);
    expect(getOrvexTheme(true)).toBe(orvexDarkPalette);
    expect(orvexLightPalette.canvas).not.toBe(orvexDarkPalette.canvas);
    expect(orvexLightPalette.accent).not.toBe(orvexDarkPalette.accent);
    expect(orvexLightPalette.border).not.toBe(orvexDarkPalette.border);
    expect(orvexLightPalette.fillSecondary).not.toBe(orvexDarkPalette.fillSecondary);
    expect(orvexLightPalette.onMedia).toBe('#FFFFFF');
    expect(orvexDarkPalette.onMedia).toBe('#FFFFFF');
    expect(orvexLightPalette.mediaScrim).toBe('rgba(0,0,0,0.42)');
    expect(orvexDarkPalette.mediaScrim).toBe('rgba(0,0,0,0.42)');
  });

  test('exposes 6-step concentric radius scale, decorative micro-radii, and 4pt spacing grid', () => {
    expect(orvexRadius.hair).toBe(2);
    expect(orvexRadius.tick).toBe(4);
    expect(Object.values(orvexRadius)).toEqual([2, 4, 8, 12, 16, 22, 28, 999]);
    expect(orvexSpace[1]).toBe(4);
    expect(orvexSpace[5]).toBe(20);
    expect(orvexSpace[8]).toBe(32);
  });

  test('computes responsive page insets for phone and iPad widths', () => {
    expect(orvexPageInset(393)).toBe(20);
    expect(orvexPageInset(768)).toBe(32);
    expect(orvexPageInset(1180)).toBe(32);
    expect(orvexType.largeTitle.fontSize).toBe(34);
  });
});
