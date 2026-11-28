/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function countLines(relPath) {
  const full = path.join(ROOT, relPath);
  return fs.readFileSync(full, 'utf8').split(/\r?\n/).length;
}

describe('modular architecture guard contracts', () => {
  test('App.tsx stays thin after screen/controller modularization', () => {
    expect(countLines('App.tsx')).toBeLessThan(1200);
  });

  test('NativeComponents.mm stays a thin index after native module split', () => {
    expect(countLines('ios/OrvexRN/NativeComponents.mm')).toBeLessThan(100);
  });

  test('no Objective-C header in ios/OrvexRN contains @implementation', () => {
    const walk = dir => {
      const results = [];
      for (const entry of fs.readdirSync(dir, {withFileTypes: true})) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) {
          results.push(...walk(full));
        } else if (entry.name.endsWith('.h')) {
          results.push(full);
        }
      }
      return results;
    };
    const headers = walk(path.join(ROOT, 'ios/OrvexRN'));
    expect(headers.length).toBeGreaterThan(0);
    for (const h of headers) {
      const text = fs.readFileSync(h, 'utf8');
      expect({file: path.relative(ROOT, h), hasImpl: /@implementation\b/.test(text)}).toEqual({
        file: path.relative(ROOT, h),
        hasImpl: false,
      });
    }
  });

  test('expected frontend and iOS native module files exist', () => {
    const expectedModules = [
      'src/media/naturalCompare.ts',
      'src/app/AppChrome.tsx',
      'src/app/useAppPreferences.ts',
      'src/app/useMediaCatalog.ts',
      'src/app/useMetadataCatalog.ts',
      'src/screens/LibraryScreen.tsx',
      'src/player/playerTypes.ts',
      'src/player/PlayerControlsChrome.tsx',
      'src/player/PlayerFolderBrowser.tsx',
      'src/player/PlayerSubtitleSheet.tsx',
      'src/player/PlayerAdvancedSheet.tsx',
      'src/player/PlayerScreen.tsx',
      'ios/OrvexRN/Native/OrvexNativeCommon.h',
      'ios/OrvexRN/Native/OrvexNativeCommon.mm',
      'ios/OrvexRN/Native/OrvexFolderAccess.h',
      'ios/OrvexRN/Native/OrvexFolderAccess.mm',
      'ios/OrvexRN/Native/OrvexThumbnailCache.h',
      'ios/OrvexRN/Native/OrvexThumbnailCache.mm',
      'ios/OrvexRN/Native/OrvexShellComponents.mm',
      'ios/OrvexRN/Native/OrvexEdgeBackView.mm',
      'ios/OrvexRN/Player/OrvexPlayerSupportingViews.h',
      'ios/OrvexRN/Player/OrvexPlayerSupportingViews.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+Private.h',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+GesturesAndHUD.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+EpisodePicker.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+Popovers.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+Enhancements.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+SubtitlePanel.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+Subtitles.mm',
    ];
    for (const rel of expectedModules) {
      expect({file: rel, exists: fs.existsSync(path.join(ROOT, rel))}).toEqual({
        file: rel,
        exists: true,
      });
    }
  });

  test('LaunchScreen uses Orvex LaunchMark without Powered by React Native notice', () => {
    const storyboard = fs.readFileSync(path.join(ROOT, 'ios/OrvexRN/LaunchScreen.storyboard'), 'utf8');
    const sceneDelegate = fs.readFileSync(path.join(ROOT, 'ios/OrvexRN/SceneDelegate.swift'), 'utf8');
    expect(storyboard).toContain('LaunchMark');
    expect(storyboard).toContain('LaunchBackground');
    expect(storyboard).not.toContain('Powered by React Native');
    expect(sceneDelegate).toContain('OrvexLaunchSplashOverlay');
    expect(sceneDelegate).toContain('transform.rotation.z');
  });

  test('Production Info.plist and project metadata use Orvex display name and 1.0.0 version', () => {
    const prodPlist = fs.readFileSync(path.join(ROOT, 'ios/OrvexRN/Info.plist'), 'utf8');
    const pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
    const pbxproj = fs.readFileSync(path.join(ROOT, 'ios/OrvexRN.xcodeproj/project.pbxproj'), 'utf8');
    expect(prodPlist).toContain('<key>CFBundleDisplayName</key>');
    expect(prodPlist).toContain('<string>Orvex</string>');
    expect(pkg.version).toBe('1.0.0');
    expect(pbxproj).toContain('MARKETING_VERSION = 1.0.0;');
  });
});
