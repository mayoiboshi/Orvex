/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const native = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeSettings.inc'), 'utf8');
const app = fs.readFileSync(path.join(__dirname, '../App.tsx'), 'utf8');
test('settings uses a local actual UIKit stack and opaque grouped content, not a fake glass row', () => {
  for (const token of ['UITableViewStyleInsetGrouped', 'OrvexSettingsCanvasColor', 'OrvexSettingsSurfaceColor', 'OrvexSettingsAccentColor', '#07090E', '#13161D', '#F2F4F8', '#FFFFFF', 'UINavigationController', 'pushViewController:detail', 'addChildViewController:_navigation', 'removeFromParentViewController', 'UIFontTextStyleBody', 'adjustsFontForContentSizeCategory = YES']) expect(native).toContain(token);
  expect(native).not.toMatch(/UIBlurEffect|UIVisualEffectView|GlassCard|setDelegate:.*interactivePop/);
  expect(native).toContain('configureWithOpaqueBackground');
  expect(native).toContain('UIAccessibilityIsReduceTransparencyEnabled');
});
test('model refresh preserves stack and scroll, pop restoration waits for didShow and settings supports both iPhone and iPad', () => {
  const updates = native.split('- (void)updateProps:')[1].split('- (void)prepareForRecycle')[0];
  expect(updates).not.toMatch(/setViewControllers|pushViewController|popViewController/);
  expect(updates).toContain('setContentOffset:offset animated:NO');
  expect(native).toContain('didShowViewController:');
  expect(native).toContain('depth:viewController == _root ? 0 : 1');
  expect(native).toContain('cellLayoutMarginsFollowReadableWidth = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad)');
  expect(app).toContain("const nativeSettings = Platform.OS === 'ios'");
  expect(app).toContain('nativeSettings={nativeSettings}');
  expect(app).toContain("hidden={playerOpen || (tab === 'settings' && settingsDepth > 0)}");
  expect(app).toContain("!(nativeSettings && tab === 'settings' && settingsDepth > 0)");
  expect(app).toContain('setSettingsDepth(0); setSelectedWorkKey(null); setTab');
});

test('all native tables reserve actual floating overlay occupancy and announce changed errors/results', () => {
  expect(native).toContain('controller == _root ? _bottomInset : _detailBottomInset');
  expect(native).toContain('occupied - controller.view.safeAreaInsets.bottom');
  expect(app).toContain('bottomInset={rootSourceBottomInset}');
  expect(app).toContain('detailBottomInset={floatingPlayerVisible ? bottomOverlayInset : 0}');
  expect(native).toContain('hadModel && self.window && controller == _navigation.topViewController');
  expect(native).toContain('![announcement isEqual:priorAnnouncement]');
  expect(native).toContain('UIAccessibilityAnnouncementNotification');
});

test('native settings supports sectioned detail pages and multi-level subpage pushing', () => {
  expect(native).toContain('OrvexSettingsResolveNode');
  expect(native).toContain('nodePath');
  expect(native).toContain('detailSections');
  expect(native).toContain('[kind isEqual:@"subpage"]');
  expect(native).toContain('openPath:');
});
