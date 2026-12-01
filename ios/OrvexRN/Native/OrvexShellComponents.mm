#import "OrvexNativeCommon.h"
#import "OrvexFolderAccess.h"
#import "OrvexThumbnailCache.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexPlaybackEnhancements.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexRNDependencyProvider.h"
#import <AsyncStorage/AsyncStorage.h>
#import <React/RCTViewComponentView.h>
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/ComponentDescriptors.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#import <react/renderer/components/OrvexNativeSpec/RCTComponentViewHelpers.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

@implementation OrvexRNDependencyProvider

- (NSDictionary<NSString *, id<RCTModuleProvider>> *)moduleProviders
{
  NSMutableDictionary<NSString *, id<RCTModuleProvider>> *providers =
      [[super moduleProviders] mutableCopy];
  providers[@"RNAsyncStorage"] = [AsyncStorage new];
  return providers;
}

@end

// System tab bar controller owns all bar geometry/material. RN content remains a sibling.
@interface OrvexSystemTabController : UITabBarController
@property (nonatomic, copy) void (^onLayout)(void);
@end
@implementation OrvexSystemTabController
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; if (self.onLayout) self.onLayout(); }
- (void)viewSafeAreaInsetsDidChange { [super viewSafeAreaInsetsDidChange]; if (self.onLayout) self.onLayout(); }
@end

static UIImage *OrvexTabGlyph(NSNumber *number)
{
  uint32_t scalar = number.unsignedIntValue;
  NSString *glyph = nil;
  if (scalar > 0 && scalar <= 0xFFFF && (scalar < 0xD800 || scalar > 0xDFFF)) {
    unichar character = (unichar)scalar;
    glyph = [NSString stringWithCharacters:&character length:1];
  } else if (scalar > 0xFFFF && scalar <= 0x10FFFF) {
    scalar -= 0x10000;
    unichar pair[] = {(unichar)(0xD800 + (scalar >> 10)), (unichar)(0xDC00 + (scalar & 0x3FF))};
    glyph = [NSString stringWithCharacters:pair length:2];
  }
  UIFont *font = [UIFont fontWithName:@"MaterialIcons-Regular" size:26];
  if (!glyph || !font) return nil;
  NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:UIColor.blackColor};
  CGSize size = [glyph sizeWithAttributes:attributes];
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28, 28)];
  UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    [glyph drawAtPoint:CGPointMake((28-size.width)/2, (28-size.height)/2) withAttributes:attributes];
  }];
  return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@interface RCTOrvexSystemTabs : RCTViewComponentView <RCTOrvexSystemTabsViewProtocol, UITabBarControllerDelegate>
@end
@implementation RCTOrvexSystemTabs {
  OrvexSystemTabController *_tabsController;
  NSString *_itemsJSON;
  BOOL _barHidden;
  BOOL _geometryScheduled;
  CGFloat _lastInset;
}
- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSystemTabsProps>();
    _props = defaultProps;
    _lastInset = -1;
    self.backgroundColor = UIColor.clearColor;
    self.isAccessibilityElement = NO;
    _tabsController = [OrvexSystemTabController new];
    _tabsController.delegate = self;
    _tabsController.mode = UITabBarControllerModeTabBar;
    _tabsController.tabBarMinimizeBehavior = UITabBarMinimizeBehaviorNever;
    _tabsController.view.backgroundColor = UIColor.clearColor;
    __weak RCTOrvexSystemTabs *weakSelf = self;
    _tabsController.onLayout = ^{ [weakSelf scheduleGeometry]; };
  }
  return self;
}
- (void)attachController
{
  if (!self.window || _tabsController.parentViewController) return;
  UIViewController *parent = [self reactViewController];
  if (!parent || parent == _tabsController) return;
  [parent addChildViewController:_tabsController];
  _tabsController.view.frame = self.bounds;
  _tabsController.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self addSubview:_tabsController.view];
  [_tabsController didMoveToParentViewController:parent];
  [self scheduleGeometry];
}
- (void)detachController
{
  if (!_tabsController.parentViewController) return;
  [_tabsController willMoveToParentViewController:nil];
  [_tabsController.view removeFromSuperview];
  [_tabsController removeFromParentViewController];
}
- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window) [self attachController]; else [self detachController];
}
- (void)layoutSubviews
{
  [super layoutSubviews];
  [self attachController];
  _tabsController.view.frame = self.bounds;
  [self scheduleGeometry];
}
- (void)scheduleGeometry
{
  if (_geometryScheduled) return;
  _geometryScheduled = YES;
  __weak RCTOrvexSystemTabs *weakSelf = self;
  dispatch_async(dispatch_get_main_queue(), ^{
    RCTOrvexSystemTabs *strongSelf = weakSelf;
    if (!strongSelf) return;
    strongSelf->_geometryScheduled = NO;
    if (!strongSelf.window || !strongSelf->_eventEmitter) return;
    UITabBar *bar = strongSelf->_tabsController.tabBar;
    CGRect rect = [bar convertRect:bar.bounds toView:strongSelf];
    CGFloat inset = strongSelf->_barHidden ? 0 : MAX(0, CGRectGetMaxY(strongSelf.bounds) - CGRectGetMinY(rect));
    if (!isfinite(inset) || inset > 400 || fabs(inset-strongSelf->_lastInset) < 0.5) return;
    strongSelf->_lastInset = inset;
    auto emitter = std::static_pointer_cast<const OrvexSystemTabsEventEmitter>(strongSelf->_eventEmitter);
    emitter->onTabEvent({.type="layout", .index=(int)strongSelf->_tabsController.selectedIndex, .bottomInset=inset});
  });
}
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &p = static_cast<const OrvexSystemTabsProps &>(*props);
  NSString *json = [NSString stringWithUTF8String:p.itemsJson.c_str()];
  if (![_itemsJSON isEqualToString:json]) {
    id decoded = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if ([decoded isKindOfClass:NSArray.class] && [decoded count] >= 1 && [decoded count] <= 5) {
      NSMutableArray<UIViewController *> *controllers = [NSMutableArray new];
      for (NSDictionary *item in decoded) {
        if (![item isKindOfClass:NSDictionary.class] || ![item[@"title"] isKindOfClass:NSString.class]) { [controllers removeAllObjects]; break; }
        UIViewController *controller = [UIViewController new];
        controller.view.backgroundColor = UIColor.clearColor;
        controller.view.accessibilityElementsHidden = YES;
        controller.tabBarItem = [[UITabBarItem alloc] initWithTitle:item[@"title"] image:OrvexTabGlyph(item[@"icon"]) selectedImage:OrvexTabGlyph(item[@"selectedIcon"])];
        controller.tabBarItem.accessibilityIdentifier = [NSString stringWithFormat:@"system-tab-%lu", (unsigned long)controllers.count];
        [controllers addObject:controller];
      }
      if (controllers.count == [decoded count]) { _tabsController.viewControllers = controllers; _itemsJSON = json; }
    }
  }
  if (p.selectedIndex >= 0 && p.selectedIndex < _tabsController.viewControllers.count) _tabsController.selectedIndex = p.selectedIndex;
  _barHidden = p.barHidden;
  _tabsController.tabBarHidden = _barHidden;
  self.hidden = _barHidden;
  self.accessibilityElementsHidden = _barHidden;
  _tabsController.overrideUserInterfaceStyle = p.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  NSString *hex = [NSString stringWithUTF8String:p.tintHex.c_str()];
  if ([hex hasPrefix:@"#"]) hex = [hex substringFromIndex:1];
  unsigned int value = 0;
  NSScanner *scanner = [NSScanner scannerWithString:hex];
  if (hex.length == 6 && [scanner scanHexInt:&value] && scanner.isAtEnd) {
    _tabsController.tabBar.tintColor = [UIColor colorWithRed:((value>>16)&255)/255.0 green:((value>>8)&255)/255.0 blue:(value&255)/255.0 alpha:1];
  }
  [self scheduleGeometry];
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
  if (_barHidden || self.hidden || !self.window) return nil;
  UITabBar *bar = _tabsController.tabBar;
  CGPoint local = [self convertPoint:point toView:bar];
  if (bar.hidden || ![bar pointInside:local withEvent:event]) return nil;
  return [bar hitTest:local withEvent:event];
}
- (void)tabBarController:(UITabBarController *)controller didSelectViewController:(UIViewController *)viewController
{
  if (_barHidden || !_eventEmitter) return;
  auto emitter = std::static_pointer_cast<const OrvexSystemTabsEventEmitter>(_eventEmitter);
  emitter->onTabEvent({.type="select", .index=(int)controller.selectedIndex, .bottomInset=MAX(0, _lastInset)});
}
- (void)prepareForRecycle
{
  [self detachController];
  _lastInset = -1;
  [super prepareForRecycle];
}
+ (ComponentDescriptorProvider)componentDescriptorProvider
{ return concreteComponentDescriptorProvider<OrvexSystemTabsComponentDescriptor>(); }
@end

#include "../NativeSettings.inc"

@interface RCTOrvexGlassSurface : RCTViewComponentView <RCTOrvexGlassSurfaceViewProtocol>
@end

@implementation RCTOrvexGlassSurface {
  OrvexMountedGlassView *_glassView;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexGlassSurfaceProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;

    _glassView = [OrvexMountedGlassView new];
    _glassView.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    [_glassView setRegularGlassEnabled:YES];
    _glassView.userInteractionEnabled = NO;
    [self addSubview:_glassView];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexGlassSurfaceProps &>(*props);
  UIUserInterfaceStyle interfaceStyle = newProps.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  self.overrideUserInterfaceStyle = interfaceStyle;
  _glassView.overrideUserInterfaceStyle = interfaceStyle;
#if ORVEX_TEST_DIAGNOSTICS
  OrvexGlassTraceRole traceRole = OrvexGlassTraceNone;
  if ([self.nativeId isEqualToString:@"orvex-glass-playlist-search"]) traceRole = OrvexGlassTraceSearch;
  else if ([self.nativeId isEqualToString:@"orvex-glass-playlist-filter"]) traceRole = OrvexGlassTraceFilter;
  [_glassView setGlassTraceRole:traceRole];
#endif
  if (newProps.reduceTransparency) {
    [_glassView setRegularGlassEnabled:NO];
    NSString *opaqueColor = [NSString stringWithUTF8String:newProps.opaqueColor.c_str()];
    self.backgroundColor = OrvexColorFromHex(opaqueColor);
  } else {
    self.backgroundColor = UIColor.clearColor;
    [_glassView setRegularGlassEnabled:YES];
  }
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  _glassView.frame = self.bounds;
  CGFloat radius = self.layer.cornerRadius > 0 ? self.layer.cornerRadius : self.superview.layer.cornerRadius;
  CGFloat maxRadius = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.5;
  if (maxRadius > 0) {
    if (@available(iOS 26.0, *)) {
      if (radius >= maxRadius - 0.5) {
        _glassView.cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
      } else if (radius > 0) {
        _glassView.cornerConfiguration = [UICornerConfiguration configurationWithRadius:[UICornerRadius fixedRadius:radius]];
      } else {
        _glassView.cornerConfiguration = [UICornerConfiguration configurationWithRadius:[UICornerRadius fixedRadius:0]];
      }
    } else if (radius > 0) {
      _glassView.layer.cornerRadius = MIN(radius, maxRadius);
      _glassView.layer.cornerCurve = kCACornerCurveContinuous;
      _glassView.clipsToBounds = YES;
    }
  }
  if (self.subviews.count > 1 && self.subviews.lastObject == _glassView) {
    [self sendSubviewToBack:_glassView];
  }
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexGlassSurfaceComponentDescriptor>();
}

@end

@interface RCTOrvexThumbnail : RCTViewComponentView <RCTOrvexThumbnailViewProtocol>
@end

@implementation RCTOrvexThumbnail {
  UIImageView *_imageView;
  NSString *_mediaId;
  NSString *_relativePath;
  NSString *_folderGrant;
  NSString *_folderPath;
  NSString *_fileGrant;
  NSString *_fileIdentity;
  BOOL _visible;
  BOOL _requestPending;
  NSUInteger _requestGeneration;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexThumbnailProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    _imageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = YES;
    _imageView.userInteractionEnabled = NO;
    self.contentView = _imageView;
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexThumbnailProps &>(*props);
  NSString *mediaId = [NSString stringWithUTF8String:newProps.mediaId.c_str()];
  NSString *relativePath = [NSString stringWithUTF8String:newProps.relativePath.c_str()];
  NSString *folderGrant = [NSString stringWithUTF8String:newProps.folderGrant.c_str()];
  NSString *folderPath = [NSString stringWithUTF8String:newProps.folderPath.c_str()];
  NSString *fileGrant = [NSString stringWithUTF8String:newProps.fileGrant.c_str()];
  NSString *fileIdentity = [NSString stringWithUTF8String:newProps.fileIdentity.c_str()];
  BOOL mediaChanged = ![_mediaId isEqualToString:mediaId] || ![_relativePath isEqualToString:relativePath] ||
      ![_folderGrant isEqualToString:folderGrant] || ![_folderPath isEqualToString:folderPath] ||
      ![_fileGrant isEqualToString:fileGrant] || ![_fileIdentity isEqualToString:fileIdentity];
  if (mediaChanged) {
    _requestGeneration += 1;
    _requestPending = NO;
    _imageView.image = nil;
    _mediaId = mediaId;
    _relativePath = relativePath;
    _folderGrant = folderGrant;
    _folderPath = folderPath;
    _fileGrant=fileGrant; _fileIdentity=fileIdentity;
  }
  _visible = newProps.visible;
  if (_visible) {
    [self requestThumbnailIfNeeded];
  } else {
    _imageView.image = nil;
  }
}

- (void)requestThumbnailIfNeeded
{
  if (!_visible || _requestPending || _imageView.image != nil || _mediaId.length == 0 || _relativePath.length == 0) return;
  _requestPending = YES;
  NSUInteger generation = ++_requestGeneration;
  NSString *mediaId = [_mediaId copy];
  NSString *relativePath = [_relativePath copy];
  NSString *folderGrant = [_folderGrant copy];
  NSString *folderPath = [_folderPath copy];
  NSString *fileGrant = [_fileGrant copy], *fileIdentity = [_fileIdentity copy];
  __weak RCTOrvexThumbnail *weakSelf = self;
  [[OrvexThumbnailCache sharedCache] requestMediaId:mediaId
                                       relativePath:relativePath
                                        folderGrant:folderGrant
                                         folderPath:folderPath
                                          fileGrant:fileGrant
                                       fileIdentity:fileIdentity
                                         completion:^(UIImage *image) {
    RCTOrvexThumbnail *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_requestGeneration != generation) return;
    strongSelf->_requestPending = NO;
    if (image == nil || !strongSelf->_visible) return;
    strongSelf->_imageView.image = image;
    if (strongSelf->_eventEmitter != nullptr) {
      auto emitter = std::dynamic_pointer_cast<const OrvexThumbnailEventEmitter>(strongSelf->_eventEmitter);
      if (emitter) emitter->onThumbnailReady({mediaId.UTF8String ?: ""});
    }
  }];
}

- (void)prepareForRecycle
{
  _requestGeneration += 1;
  _requestPending = NO;
  _visible = NO;
  _imageView.image = nil;
  _mediaId = nil;
  _relativePath = nil;
  _folderGrant = nil;
  _folderPath = nil;
  _fileGrant = nil;
  _fileIdentity = nil;
  [super prepareForRecycle];
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexThumbnailComponentDescriptor>();
}

@end

@interface RCTOrvexSymbol : RCTViewComponentView <RCTOrvexSymbolViewProtocol>
@end

@implementation RCTOrvexSymbol {
  UILabel *_glyphLabel;
}

- (instancetype)init
{
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSymbolProps>();
    _props = defaultProps;
    self.backgroundColor = UIColor.clearColor;

    _glyphLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _glyphLabel.textAlignment = NSTextAlignmentCenter;
    _glyphLabel.adjustsFontSizeToFitWidth = NO;
    _glyphLabel.userInteractionEnabled = NO;
    _glyphLabel.accessibilityElementsHidden = YES;
    [self addSubview:_glyphLabel];
  }
  return self;
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newProps = static_cast<const OrvexSymbolProps &>(*props);
  NSString *tintHex = [NSString stringWithUTF8String:newProps.tintHex.c_str()];
  const CGFloat pointSize = std::max(1, newProps.pointSize);
  const int32_t glyphCodePoint = newProps.glyphCodePoint;
  UIFont *materialIcons = [UIFont fontWithName:@"MaterialIcons-Regular" size:pointSize];
  NSString *glyph = nil;
  if (glyphCodePoint > 0 && glyphCodePoint <= 0xFFFF &&
      (glyphCodePoint < 0xD800 || glyphCodePoint > 0xDFFF)) {
    unichar character = (unichar)glyphCodePoint;
    glyph = [NSString stringWithCharacters:&character length:1];
  } else if (glyphCodePoint > 0xFFFF && glyphCodePoint <= 0x10FFFF) {
    // Some Flutter Material Icons use supplementary private-use code points
    // (for example view_list_rounded at U+F028A), which require a surrogate pair.
    uint32_t scalar = (uint32_t)glyphCodePoint - 0x10000;
    unichar characters[2] = {
      (unichar)(0xD800 + (scalar >> 10)),
      (unichar)(0xDC00 + (scalar & 0x3FF)),
    };
    glyph = [NSString stringWithCharacters:characters length:2];
  }
  if (materialIcons != nil && glyph != nil) {
    _glyphLabel.text = glyph;
    _glyphLabel.hidden = NO;
  } else {
    // Unknown icon names are blank rather than silently switching icon sets.
    _glyphLabel.text = @"";
    _glyphLabel.hidden = YES;
  }
  _glyphLabel.font = materialIcons;

  UIColor *parsed = OrvexParseColor(tintHex, nil);
  if (parsed == nil && tintHex.length == 6 && ![tintHex hasPrefix:@"#"]) {
    parsed = OrvexParseColor([@"#" stringByAppendingString:tintHex], nil);
  }
  _glyphLabel.textColor = parsed != nil ? parsed : UIColor.labelColor;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  _glyphLabel.frame = self.bounds;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<OrvexSymbolComponentDescriptor>();
}

@end
