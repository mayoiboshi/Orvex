/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const native = readNativeComponentsSource();
const status = read('ios/OrvexRN/OrvexLandscapeStatus.h') + '\n' + read('ios/OrvexRN/OrvexLandscapeStatus.mm');
const policy = read('ios/OrvexRN/OrvexLandscapeStatusPolicy.h');
const player = native.slice(native.indexOf('@implementation RCTOrvexVLCPlayer'));
const layout = player.slice(player.indexOf('- (void)layoutOverlayControls\n'), player.indexOf('- (void)updatePlaybackIcon\n'));

// These are source contracts, not evidence of device rendering or API callbacks.
test('landscape adds passive row one and moves existing buttons to separate row two', () => {
  expect(status).toContain('self.userInteractionEnabled = NO');
  expect(layout).toContain('BOOL landscapeStatus = _isFullscreen && !_isExitingFullscreen && _fullscreenController != nil');
  expect(layout).toContain('_controlsContainer.superview == _fullscreenController.view && w > h');
  expect(layout).toContain('_landscapeStatus.hidden = !landscapeStatus || _controlsLocked || _episodePickerOverlay != nil');
  expect(layout).toContain('_titleLabel.hidden = YES');
  expect(layout).toContain('_landscapeStatus.drawableCenter = drawableCenter.x');
  for (const button of ['_pickGlass', '_fullscreenGlass', '_fitGlass']) {
    expect(layout).toMatch(new RegExp(`${button}\\.frame = CGRectMake\\([^;]*geometry\\.buttonY`));
  }
  expect(policy).toContain('radius * 2, 36');
  expect(layout).toContain('if (portrait) {');
  expect(layout).toContain('_fullscreenGlass.frame = CGRectMake(MAX(0, w - 48), y, 44, 44)');
  expect(player).toContain('[_controlsContainer addSubview:_landscapeStatus]');
});

test('title-only updates do not participate in source reopen conditions', () => {
  const sourceChanged = player.slice(player.indexOf('const BOOL sourceChanged ='), player.indexOf('if(sourceChanged)'));
  expect(sourceChanged).not.toContain('displayTitle');
  expect(player).toContain('_displayTitle = [NSString stringWithUTF8String:newProps.displayTitle.c_str()]');
  expect(player).toContain('_landscapeStatus.displayTitle = _displayTitle.length > 0 ? _displayTitle : _mediaName');
});

test('clock tracks local device time, minute boundaries and system time changes', () => {
  expect(status).toContain('formatter.timeZone = NSTimeZone.localTimeZone');
  expect(status).toContain('formatter.dateFormat = @"HH:mm"');
  expect(status).toContain('fmod(now.timeIntervalSince1970, 60.0)');
  expect(status).toContain('UIApplicationSignificantTimeChangeNotification');
  expect(status).toContain('NSSystemTimeZoneDidChangeNotification');
  expect(status).toContain('[weakSelf refreshClock]');
  expect(status).toContain('[_clockTimer invalidate]');
});

test('public path status is passive type-only with neutral unknown and offline states', () => {
  expect(status).toContain('nw_path_monitor_create()');
  expect(status).toContain('nw_path_get_status(path) == nw_path_status_satisfied');
  expect(status).toContain('nw_path_uses_interface_type(path, nw_interface_type_wifi)');
  expect(status).toContain('nw_path_uses_interface_type(path, nw_interface_type_cellular)');
  expect(status).toContain('text = @"离线"');
  expect(status).toContain('_networkText.text = @"—"');
  expect(status).not.toMatch(/CNCopyCurrentNetworkInfo|CTTelephonyNetworkInfo|signalStrength|RSSI|NSURLSession|CLLocationManager|nw_connection_create/);
});

test('battery keeps real percentage and charging state, unknown never looks like zero', () => {
  expect(status).toContain('UIDeviceBatteryLevelDidChangeNotification');
  expect(status).toContain('UIDeviceBatteryStateDidChangeNotification');
  expect(status).toContain('device.batteryState == UIDeviceBatteryStateCharging');
  expect(status).toContain('lround(level * 100)');
  expect(status).toContain('_battery.image = known ? [UIImage systemImageNamed:symbol] : nil');
  expect(status).toContain('charging ? UIColor.systemGreenColor : UIColor.whiteColor');
  expect(status).toContain('UIDevice.currentDevice.batteryMonitoringEnabled = _batteryMonitoringWasEnabled');
});

test('background, scene, hidden player, recycle and deallocation stop owned resources', () => {
  expect(status).toContain('UISceneActivationStateForegroundActive');
  expect(status).toContain('UISceneWillDeactivateNotification');
  expect(status).toContain('notification.object == self.window.windowScene');
  expect(status).toContain('strongSelf->_monitorEpoch != epoch');
  expect(status).toContain('nw_path_monitor_cancel(_monitor)');
  expect(status).toContain('[NSNotificationCenter.defaultCenter removeObserver:self]');
  expect(player).toContain('if (!_playerVisible) _landscapeStatus.enabled = NO');
  for (const name of ['restoreContentToHost', 'prepareForRecycle', 'dealloc']) {
    const method = player.slice(player.indexOf(`- (void)${name}\n`));
    expect(method.slice(0, method.indexOf('\n}'))).toContain('_landscapeStatus.enabled = NO');
  }
});

test('only phone HUD width changes, with unchanged centering, height and lifetime', () => {
  const volume = player.slice(player.indexOf('- (void)layoutVolumeFeedback\n'), player.indexOf('- (void)showVolumeFeedback:'));
  expect(volume).toContain('UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone');
  expect(volume).toContain('OrvexCompactFeedbackWidth');
  expect(volume).toContain('centeredFeedbackFrameInHost:host width:width height:38');
  expect(volume).toContain('insets.top + 8.0, width, 38.0');
  expect(player).toContain('_volumeFeedbackLabel.lineBreakMode = NSLineBreakByTruncatingTail');
  expect(player).toContain('scheduledTimerWithTimeInterval:1.1');
});


test('exit and inline reattachment cannot restart status while fullscreen flag is pending', () => {
  expect(player).toContain('_isExitingFullscreen = YES;\n  _landscapeStatus.enabled = NO;\n  _landscapeStatus.hidden = YES;');
  expect(player).toContain('- (void)restoreContentToHost\n{\n  _landscapeStatus.enabled = NO;\n  _landscapeStatus.hidden = YES;');
  const eligibility = layout.slice(layout.indexOf('BOOL landscapeStatus ='), layout.indexOf('_landscapeStatus.enabled ='));
  expect(eligibility).toContain('!_isExitingFullscreen');
  expect(eligibility).toContain('_controlsContainer.superview == _fullscreenController.view');
});
