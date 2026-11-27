const fs = require('fs');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const commonMm = readNativeFile('Native/OrvexNativeCommon.mm');
const part = (start, end, haystack = source) =>
  haystack.slice(haystack.indexOf(start), haystack.indexOf(end, haystack.indexOf(start)));
test('subtitle popovers retain tinted regular glass availability fallback and regular shared controls', () => {
  const helper = part('UIVisualEffect *OrvexSubtitleGlassEffect', '// Local glyph shadows', commonMm);
  expect(helper).toContain('@available(iOS 26.0, *)');
  expect(helper).toContain('UIGlassEffectStyleRegular');
  expect(helper).toContain('effect.tintColor');
  expect(helper).toContain('UIBlurEffectStyleSystemMaterial');
  const glassImpl = fs.readFileSync('ios/OrvexRN/OrvexMountedGlassView.mm', 'utf8');
  const regularGlass = glassImpl.slice(glassImpl.indexOf('UIGlassEffect *OrvexRegularGlassEffect'), glassImpl.indexOf('BOOL OrvexGlassViewOpacityReady'));
  expect(regularGlass).toContain('UIGlassEffectStyleRegular');
  const panel = part('- (void)showSubtitlePanelPage:', '- (void)scanSubtitleDirectory');
  expect(panel.match(/initWithEffect:OrvexSubtitleGlassEffect\(\)/g)).toHaveLength(1);
  expect(panel).not.toContain('OrvexRegularGlassEffect()');
  expect(panel.match(/initWithEffect:OrvexSubtitleChildGlassEffect\(\)/g)).toHaveLength(1);
  expect(panel).toContain('_controlPopoverGlass.alpha = 1');
});
test('both transparency switches retain opaque semantic contrast; no broad wash', () => {
  const update = part('- (void)updateControlGlass:(UIVisualEffectView *)glass\n', '- (void)layoutSubviews');
  expect(update).toContain('_reduceTransparency || UIAccessibilityIsReduceTransparencyEnabled()');
  expect(update).toContain('glass == _subtitleChildGlass ? OrvexSubtitleChildGlassEffect() : OrvexSubtitleGlassEffect()');
  expect(update).toContain('clearMaterial ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight');
  expect(update).toContain('opaque ? UIColor.secondarySystemGroupedBackgroundColor : UIColor.clearColor');
  const glyph = part('void OrvexSubtitleGlyphContrast(', 'NSURL *OrvexURLForRelativePath(', commonMm);
  expect(glyph).toContain('UILabel.class');
  expect(glyph).toContain('UIImageView.class');
  expect(glyph).toContain('clearMaterial ? 0.85f : 0');
  expect(glyph).not.toContain('backgroundColor');
  expect(glyph).not.toContain('.alpha');
});
test('live system and app changes update both existing surfaces without rebuilding behavior', () => {
  expect(source.match(/name:UIAccessibilityReduceTransparencyStatusDidChangeNotification/g)).toHaveLength(2);
  const notification = part('- (void)subtitleTransparencyChanged:', '- (void)updateControlGlassEffects');
  expect(notification).toContain('subtitlePanel');
  expect(notification).toContain('[self updateControlGlass:_controlPopoverGlass]');
  expect(notification).toContain('[self updateControlGlass:_subtitleChildGlass]');
  expect(notification).not.toMatch(/renderSubtitlePanel|scanSubtitle|play\]|currentVideoSubTitleIndex/);
  const effects = part('- (void)updateControlGlassEffects', '- (void)updateControlGlass:');
  expect(effects).toContain('[self updateControlGlass:_subtitleChildGlass]');
});

test('both parent and child popovers use dark-tinted regular glass with matching legacy fallback', () => {
  const parent = part('UIVisualEffect *OrvexSubtitleGlassEffect', 'UIVisualEffect *OrvexSubtitleChildGlassEffect', commonMm);
  const child = part('UIVisualEffect *OrvexSubtitleChildGlassEffect', '// Local glyph shadows', commonMm);
  for (const effect of [parent, child]) {
    expect(effect).toContain('UIGlassEffectStyleRegular');
    expect(effect).toContain('effect.tintColor');
    expect(effect).toContain('@available(iOS 26.0, *)');
    expect(effect).toContain('UIBlurEffectStyleSystemMaterial');
    expect(effect).not.toContain('.alpha');
  }
});
