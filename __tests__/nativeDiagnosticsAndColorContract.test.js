/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('native playback diagnostics HUD & color adjustment contracts', () => {
  test('header and implementation files exist, headers contain zero @implementation, and pbxproj registers sources', () => {
    const files = [
      'ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.h',
      'ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+DiagnosticsAndColor.mm',
    ];
    for (const rel of files) {
      expect({file: rel, exists: fs.existsSync(path.join(ROOT, rel))}).toEqual({
        file: rel,
        exists: true,
      });
    }
    const header = read('ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.h');
    expect(header).not.toContain('@implementation');

    const pbxproj = read('ios/OrvexRN.xcodeproj/project.pbxproj');
    for (const rel of files.filter(f => f.endsWith('.mm'))) {
      expect(pbxproj).toContain(path.basename(rel));
    }
  });

  test('VLCAdjustFilter stays permanently bypassed while OrvexVideoColorOverlayView renders safe adjustments', () => {
    const impl = read('ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.mm');
    const header = read('ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.h');
    const cat = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+DiagnosticsAndColor.mm');
    expect(header).toContain('OrvexVideoColorOverlayView');
    expect(header).toContain('OrvexApplyVideoAdjustToVideoView');
    expect(impl).toContain('player.adjustFilter');
    expect(impl).toContain('bypassForCompare');
    expect(impl).toContain('[config isNeutral]');
    expect(impl).toContain('resetParametersIfNeeded');
    expect(impl).toContain('filter.enabled = NO');
    expect(impl).not.toContain('filter.enabled = YES');
    expect(impl).toContain('OrvexApplyVideoAdjustToVideoView');
    expect(cat).toContain('OrvexApplyVideoAdjustToVideoView');
  });

  test('Hold-to-compare wires TouchDown and release events plus popover dismiss restore', () => {
    const cat = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+DiagnosticsAndColor.mm');
    const popovers = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Popovers.mm');
    expect(cat).toContain('UIControlEventTouchDown');
    expect(cat).toContain('beginCompareOriginalVideo');
    expect(cat).toContain('UIControlEventTouchUpInside');
    expect(cat).toContain('UIControlEventTouchUpOutside');
    expect(cat).toContain('UIControlEventTouchCancel');
    expect(cat).toContain('endCompareOriginalVideo');
    expect(popovers).toContain('[self endCompareOriginalVideo]');
    expect(popovers).toContain('videoAdjust');
    expect(popovers).toContain('statsHud');
  });

  test('Double-window performance guard resets on discontinuities and HUD is non-interactive & desensitized', () => {
    const impl = read('ios/OrvexRN/Player/OrvexPlayerDiagnosticsAndColor.mm');
    const cat = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+DiagnosticsAndColor.mm');
    const player = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    const presentation = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm');

    expect(impl).toContain('elapsed < 3.0');
    expect(impl).toContain('expectedFps * 0.90');
    expect(impl).toContain('_consecutiveDegradedWindows >= 2');
    expect(impl).toContain('resetForDiscontinuity');
    expect(impl).toContain('self.userInteractionEnabled = NO');
    expect(cat).toContain('notifyPerfGuardDiscontinuity');
    expect(cat).toContain('OrvexShortVideoCodecName');
    expect(cat).toContain('OrvexShortAudioCodecName');
    expect(cat).toContain('wasVisible');
    expect(cat).toContain('>= 0.85');
    expect(cat).not.toContain('media.url');
    expect(cat).not.toContain('_mediaName');
    expect(player).toContain('VLCMediaPlayerStateOpening');
    expect(player).toContain('notifyPerfGuardDiscontinuity');
    expect(presentation).toContain('[_statsHUDView removeFromSuperview]');
    expect(presentation).toContain('[self updateStatsHUDVisibilityAndTimer]');
    expect(presentation).toContain('constant:80.0');
    expect(presentation).toContain('self.safeAreaInsets.top + 60.0');
    expect(presentation).toContain('constraintEqualToConstant:308.0');
    expect(presentation).toContain('if (_sourceOpeningPending)');
    expect(presentation).toContain('_pickGlass.hidden = NO;');
  });

  test('Fabric recycle resets cached props and async open hides folder empty picker', () => {
    const player = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    const recycleBody = player.slice(player.indexOf('- (void)prepareForRecycle\n{'));
    expect(recycleBody.indexOf('_props = defaultProps;')).toBeGreaterThan(
      recycleBody.indexOf('[super prepareForRecycle];'),
    );
    expect(recycleBody).toContain('_sourceOpeningPending = NO;');
    expect(player).toContain('_sourceOpeningPending = YES;');
    expect(player).toContain('@"正在打开视频…"');
  });
});
