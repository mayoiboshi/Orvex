import {
  ORVEX_MATERIAL_ICON_MAP,
  materialIconCodePoint,
} from './materialIconMap';

describe('Orvex Material Icons', () => {
  it('maps the current home and tab symbols to Flutter Material glyphs', () => {
    expect(materialIconCodePoint('ellipsis')).toBe(0xf8d9);
    expect(materialIconCodePoint('house')).toBe(0xf107);
    expect(materialIconCodePoint('house.fill')).toBe(0xf7f5);
    expect(materialIconCodePoint('play.rectangle.on.rectangle')).toBe(0xf488);
    expect(materialIconCodePoint('clock.arrow.circlepath')).toBe(0xf7ef);
    expect(materialIconCodePoint('gearshape')).toBe(0xf36e);
    expect(materialIconCodePoint('gearshape.fill')).toBe(0xf0164);
    expect(materialIconCodePoint('safari')).toBe(0xf037);
    expect(materialIconCodePoint('safari.fill')).toBe(0xf724);
  });

  it('keeps every glyph in the Unicode range supported by UILabel', () => {
    Object.values(ORVEX_MATERIAL_ICON_MAP).forEach(({codePoint}) => {
      expect(codePoint).toBeGreaterThan(0);
      expect(codePoint).toBeLessThanOrEqual(0x10ffff);
    });
    expect(materialIconCodePoint('list.bullet')).toBe(0xf028a);
    expect(materialIconCodePoint('arrow.clockwise')).toBe(0xf00e9);
    expect(materialIconCodePoint('film')).toBe(0xf027a);
    expect(materialIconCodePoint('unknown-symbol')).toBeUndefined();
  });
});
