#pragma once
#import <UIKit/UIKit.h>
#import <Network/Network.h>
#import "OrvexLandscapeStatusPolicy.h"

// A passive, unboxed status row. All values come from public device APIs; the
// network glyph indicates interface type only, never invented signal strength.
@interface OrvexLandscapeStatus : UIView
@property(nonatomic, copy) NSString *displayTitle;
@property(nonatomic) CGFloat drawableCenter;
@property(nonatomic, getter=isEnabled) BOOL enabled;
- (void)refresh;
@end

@implementation OrvexLandscapeStatus {
  UILabel *_clock;
  UILabel *_title;
  UIImageView *_network;
  UILabel *_networkText;
  UIImageView *_battery;
  UILabel *_batteryText;
  NSTimer *_clockTimer;
  NSDateFormatter *_clockFormatter;
  nw_path_monitor_t _monitor;
  NSUInteger _monitorEpoch;
  BOOL _running;
  BOOL _batteryMonitoringWasEnabled;
}

- (UILabel *)newLabel
{
  UILabel *label = [UILabel new];
  label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
  label.textColor = UIColor.whiteColor;
  label.lineBreakMode = NSLineBreakByTruncatingTail;
  label.layer.shadowColor = UIColor.blackColor.CGColor;
  label.layer.shadowOpacity = 0.8;
  label.layer.shadowRadius = 3;
  [self addSubview:label];
  return label;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if ((self = [super initWithFrame:frame])) {
    self.userInteractionEnabled = NO;
    _clock = [self newLabel];
    _clock.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
    _clockFormatter = [NSDateFormatter new];
    _clockFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    _clockFormatter.timeZone = NSTimeZone.localTimeZone;
    _clockFormatter.dateFormat = @"HH:mm";
    _title = [self newLabel];
    _title.textAlignment = NSTextAlignmentCenter;
    _networkText = [self newLabel];
    _networkText.textAlignment = NSTextAlignmentRight;
    _batteryText = [self newLabel];
    _batteryText.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    _batteryText.textAlignment = NSTextAlignmentRight;
    _network = [UIImageView new];
    _battery = [UIImageView new];
    for (UIImageView *icon in @[_network, _battery]) {
      icon.tintColor = UIColor.whiteColor;
      icon.contentMode = UIViewContentModeScaleAspectFit;
      [self addSubview:icon];
    }
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(applicationInactive:)
        name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(applicationActive:)
        name:UIApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(sceneInactive:)
        name:UISceneWillDeactivateNotification object:nil];
    [center addObserver:self selector:@selector(sceneActive:)
        name:UISceneDidActivateNotification object:nil];
    [center addObserver:self selector:@selector(clockChanged:)
        name:UIApplicationSignificantTimeChangeNotification object:nil];
    [center addObserver:self selector:@selector(clockChanged:)
        name:NSSystemTimeZoneDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(batteryChanged:)
        name:UIDeviceBatteryLevelDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(batteryChanged:)
        name:UIDeviceBatteryStateDidChangeNotification object:nil];
  }
  return self;
}

- (void)setDisplayTitle:(NSString *)displayTitle
{
  _displayTitle = [displayTitle copy];
  _title.text = _displayTitle;
  _title.accessibilityLabel = _displayTitle;
}

- (void)setDrawableCenter:(CGFloat)drawableCenter
{
  _drawableCenter = drawableCenter;
  [self setNeedsLayout];
}

- (void)setEnabled:(BOOL)enabled
{
  _enabled = enabled;
  [self updateMonitoring];
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self updateMonitoring];
}

- (void)applicationInactive:(NSNotification *)notification { [self stopMonitoring]; }
- (void)applicationActive:(NSNotification *)notification { [self updateMonitoring]; }
- (void)sceneInactive:(NSNotification *)notification
{
  if (notification.object == self.window.windowScene) [self stopMonitoring];
}
- (void)sceneActive:(NSNotification *)notification
{
  if (notification.object == self.window.windowScene) [self updateMonitoring];
}
- (void)clockChanged:(NSNotification *)notification { if (_running) [self refreshClock]; }
- (void)batteryChanged:(NSNotification *)notification { if (_running) [self refreshBattery]; }

- (void)refreshClock
{
  NSDateFormatter *formatter = _clockFormatter;
  formatter.timeZone = NSTimeZone.localTimeZone;
  formatter.dateFormat = @"HH:mm";
  NSDate *now = NSDate.date;
  _clock.text = [formatter stringFromDate:now];
  _clock.accessibilityLabel = [@"时间 " stringByAppendingString:_clock.text];
  [_clockTimer invalidate];
  if (!_running) return;
  // Align to the device's next minute rather than drift from presentation time.
  NSTimeInterval delay = 60.0 - fmod(now.timeIntervalSince1970, 60.0) + 0.02;
  __weak OrvexLandscapeStatus *weakSelf = self;
  _clockTimer = [NSTimer scheduledTimerWithTimeInterval:delay repeats:NO block:^(NSTimer *timer) {
    [weakSelf refreshClock];
  }];
}

- (void)refreshBattery
{
  UIDevice *device = UIDevice.currentDevice;
  float level = device.batteryLevel;
  BOOL known = level >= 0 && level <= 1 && device.batteryState != UIDeviceBatteryStateUnknown;
  BOOL charging = device.batteryState == UIDeviceBatteryStateCharging;
  NSInteger percent = known ? lround(level * 100) : 0;
  _batteryText.text = known ? [NSString stringWithFormat:@"%ld%%", (long)percent] : @"—";
  NSInteger iconLevel = percent >= 88 ? 100 : percent >= 63 ? 75 : percent >= 38 ? 50 : percent >= 13 ? 25 : 0;
  NSString *symbol = charging ? @"battery.100percent.bolt" : [NSString stringWithFormat:@"battery.%ldpercent", (long)iconLevel];
  _battery.image = known ? [UIImage systemImageNamed:symbol] : nil;
  _battery.tintColor = charging ? UIColor.systemGreenColor : UIColor.whiteColor;
  _batteryText.textColor = charging ? UIColor.systemGreenColor : UIColor.whiteColor;
  _battery.isAccessibilityElement = NO;
  _batteryText.accessibilityLabel = known
      ? [NSString stringWithFormat:@"电量 %ld%%%@", (long)percent, charging ? @"，充电中" : @""]
      : @"电量未知";
}

- (void)refresh
{
  if (!_running) return;
  [self refreshClock];
  [self refreshBattery];
}

- (void)updateMonitoring
{
  BOOL wanted = _enabled && self.window != nil &&
      self.window.windowScene.activationState == UISceneActivationStateForegroundActive &&
      UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
  if (!wanted) { [self stopMonitoring]; return; }
  if (_running) return;
  _running = YES;
  _batteryMonitoringWasEnabled = UIDevice.currentDevice.batteryMonitoringEnabled;
  UIDevice.currentDevice.batteryMonitoringEnabled = YES;
  [self refresh];
  _network.image = nil;
  _networkText.text = @"—";
  _networkText.accessibilityLabel = @"网络状态未知";
  _networkText.isAccessibilityElement = YES;
  _monitor = nw_path_monitor_create();
  NSUInteger epoch = ++_monitorEpoch;
  __weak OrvexLandscapeStatus *weakSelf = self;
  nw_path_monitor_set_update_handler(_monitor, ^(nw_path_t path) {
    OrvexLandscapeStatus *strongSelf = weakSelf;
    if (!strongSelf || !strongSelf->_running || strongSelf->_monitorEpoch != epoch) return;
    NSString *symbol = nil;
    NSString *text = @"—";
    NSString *accessibility = @"网络状态未知";
    if (nw_path_get_status(path) == nw_path_status_satisfied) {
      if (nw_path_uses_interface_type(path, nw_interface_type_wifi)) {
        symbol = @"wifi"; text = @""; accessibility = @"Wi-Fi 连接";
      } else if (nw_path_uses_interface_type(path, nw_interface_type_cellular)) {
        symbol = @"antenna.radiowaves.left.and.right"; text = @""; accessibility = @"蜂窝连接";
      } else { text = @"网络"; accessibility = @"其他网络连接"; }
    } else if (nw_path_get_status(path) == nw_path_status_unsatisfied) {
      text = @"离线"; accessibility = @"网络未连接";
    }
    strongSelf->_network.image = symbol ? [UIImage systemImageNamed:symbol] : nil;
    strongSelf->_networkText.text = text;
    strongSelf->_networkText.accessibilityLabel = accessibility;
  });
  nw_path_monitor_set_queue(_monitor, dispatch_get_main_queue());
  nw_path_monitor_start(_monitor);
}

- (void)stopMonitoring
{
  ++_monitorEpoch;
  [_clockTimer invalidate];
  _clockTimer = nil;
  if (_monitor) { nw_path_monitor_cancel(_monitor); _monitor = nil; }
  BOOL wasRunning = _running;
  _running = NO;
  if (wasRunning) UIDevice.currentDevice.batteryMonitoringEnabled = _batteryMonitoringWasEnabled;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  CGFloat width = CGRectGetWidth(self.bounds);
  CGFloat rightWidth = 122;
  OrvexLandscapeStatusGeometry geometry = OrvexLandscapeStatusLayout(width, _drawableCenter, 60, rightWidth);
  _clock.frame = CGRectMake(12, 0, 60, 24);
  _title.frame = CGRectMake(geometry.titleX, 0, geometry.titleWidth, 24);
  _network.frame = CGRectMake(width - 122, 4, 24, 16);
  _networkText.frame = CGRectMake(width - 134, 0, 36, 24);
  _batteryText.frame = CGRectMake(width - 94, 0, 48, 24);
  _battery.frame = CGRectMake(width - 42, 3, 30, 18);
}

- (void)dealloc
{
  [self stopMonitoring];
  [NSNotificationCenter.defaultCenter removeObserver:self];
}
@end
