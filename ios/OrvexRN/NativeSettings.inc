// Settings-only UIKit containment. Other tabs and playback remain RN-owned.
static NSString *OrvexSettingsString(id value)
{
  return [value isKindOfClass:NSString.class] ? (NSString *)value : nil;
}

static BOOL OrvexSettingsBool(id value)
{
  return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO;
}

static BOOL OrvexValidSettingsCategories(id value)
{
  if (![value isKindOfClass:NSArray.class]) return NO;
  NSArray *categories = (NSArray *)value;
  if (categories.count == 0) return NO;
  for (id item in categories) {
    if (![item isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *category = (NSDictionary *)item;
    if (OrvexSettingsString(category[@"id"]).length == 0 ||
        OrvexSettingsString(category[@"group"]).length == 0 ||
        ![category[@"rows"] isKindOfClass:NSArray.class]) {
      return NO;
    }
    for (id rowItem in (NSArray *)category[@"rows"]) {
      if (![rowItem isKindOfClass:NSDictionary.class]) return NO;
      NSDictionary *row = (NSDictionary *)rowItem;
      if (OrvexSettingsString(row[@"id"]).length == 0 ||
          OrvexSettingsString(row[@"title"]).length == 0) {
        return NO;
      }
    }
  }
  return YES;
}

static UIImage *OrvexSettingsIconImage(NSString *symbolName, BOOL destructive)
{
  if (symbolName.length == 0) return nil;
  UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium];
  UIImage *symbol = [UIImage systemImageNamed:symbolName withConfiguration:config];
  if (symbol == nil) return nil;
  UIColor *tintColor = destructive ? UIColor.systemRedColor : UIColor.systemBlueColor;
  UIColor *badgeColor = [tintColor colorWithAlphaComponent:0.15];
  CGSize size = CGSizeMake(30, 30);
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
  return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:9];
    [badgeColor setFill];
    [bg fill];
    UIImage *tinted = [symbol imageWithTintColor:tintColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGSize symSize = tinted.size;
    CGFloat maxDim = 18;
    CGFloat scale = (symSize.width > maxDim || symSize.height > maxDim)
        ? MIN(maxDim / MAX(symSize.width, 1), maxDim / MAX(symSize.height, 1))
        : 1;
    CGSize drawSize = CGSizeMake(symSize.width * scale, symSize.height * scale);
    CGRect drawRect = CGRectMake((size.width - drawSize.width) / 2, (size.height - drawSize.height) / 2, drawSize.width, drawSize.height);
    [tinted drawInRect:drawRect];
  }];
}

@interface OrvexSettingsTable : UITableViewController
@property(nonatomic, copy) NSArray<NSDictionary *> *categories;
@property(nonatomic, copy) NSString *categoryID;
@property(nonatomic, copy) void (^onOpen)(NSString *categoryID);
@property(nonatomic, copy) void (^onAction)(NSString *type, NSString *identifier, BOOL value);
@end
@implementation OrvexSettingsTable
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
  [super viewDidLoad];
  self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
  self.tableView.rowHeight = UITableViewAutomaticDimension;
  self.tableView.estimatedRowHeight = 60;
  self.tableView.cellLayoutMarginsFollowReadableWidth = NO;
  if (self.categoryID.length == 0) {
    if (@available(iOS 15.0, *)) {
      self.tableView.sectionHeaderTopPadding = 8;
    }
    CGFloat headerWidth = CGRectGetWidth(self.tableView.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, headerWidth > 0 ? headerWidth : 320, 57)];
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 10, MAX(0, CGRectGetWidth(header.bounds) - 40), 41)];
    titleLabel.text = @"设置";
    titleLabel.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    titleLabel.textColor = UIColor.labelColor;
    titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [header addSubview:titleLabel];
    self.tableView.tableHeaderView = header;
  }
}
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  if (self.categoryID.length == 0 && self.tableView.tableHeaderView != nil) {
    UIView *header = self.tableView.tableHeaderView;
    CGFloat targetWidth = CGRectGetWidth(self.tableView.bounds);
    if (targetWidth > 0 && fabs(CGRectGetWidth(header.frame) - targetWidth) > 0.5) {
      CGRect frame = header.frame;
      frame.size.width = targetWidth;
      header.frame = frame;
      self.tableView.tableHeaderView = header;
    }
  }
}
- (NSDictionary *)category {
  for (NSDictionary *category in self.categories) {
    if ([category isKindOfClass:NSDictionary.class] && [OrvexSettingsString(category[@"id"]) isEqual:self.categoryID]) {
      return category;
    }
  }
  return nil;
}
- (NSArray<NSString *> *)groups {
  NSMutableArray *groups = [NSMutableArray new];
  for (NSDictionary *category in self.categories) {
    if (![category isKindOfClass:NSDictionary.class]) continue;
    NSString *group = OrvexSettingsString(category[@"group"]);
    if (group.length && ![groups containsObject:group]) [groups addObject:group];
  }
  return groups;
}
- (NSArray<NSDictionary *> *)rows:(NSInteger)section {
  if (self.categoryID.length) {
    id rows = [self category][@"rows"];
    return [rows isKindOfClass:NSArray.class] ? rows : @[];
  }
  NSArray<NSString *> *groups = [self groups];
  if (section < 0 || section >= (NSInteger)groups.count) return @[];
  NSString *group = groups[section];
  return [self.categories filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *item, NSDictionary *bindings) {
    return [item isKindOfClass:NSDictionary.class] && [OrvexSettingsString(item[@"group"]) isEqual:group];
  }]];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.categoryID.length ? 1 : [self groups].count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self rows:section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
  if (self.categoryID.length) return nil;
  NSArray<NSString *> *groups = [self groups];
  return (section >= 0 && section < (NSInteger)groups.count) ? groups[section] : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
  return self.categoryID.length ? OrvexSettingsString([self category][@"footer"]) : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  NSArray<NSDictionary *> *sectionRows = [self rows:indexPath.section];
  NSDictionary *row = (indexPath.row >= 0 && indexPath.row < (NSInteger)sectionRows.count && [sectionRows[indexPath.row] isKindOfClass:NSDictionary.class])
      ? sectionRows[indexPath.row] : @{};
  UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OrvexSettingsRow"]
      ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"OrvexSettingsRow"];
  cell.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
  UIListContentConfiguration *content = [cell defaultContentConfiguration];
  NSString *title = OrvexSettingsString(row[@"title"]);
  content.text = title;
  content.textProperties.numberOfLines = 0;
  content.textProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
  content.textProperties.adjustsFontForContentSizeCategory = YES;
  NSString *value = OrvexSettingsString(row[@"value"]), *detail = OrvexSettingsString(row[@"detail"]);
  NSString *identifier = OrvexSettingsString(row[@"id"]) ?: @"";
  NSString *kind = OrvexSettingsString(row[@"kind"]);
  BOOL toggle = [kind isEqual:@"toggle"];
  id rawOptions = row[@"options"];
  BOOL hasMenu = !toggle && [rawOptions isKindOfClass:NSArray.class] && [(NSArray *)rawOptions count] > 0;
  content.secondaryText = hasMenu
      ? (detail.length ? detail : nil)
      : (value.length && detail.length ? [NSString stringWithFormat:@"%@\n%@", value, detail] : value.length ? value : detail);
  content.secondaryTextProperties.numberOfLines = 0;
  content.secondaryTextProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
  content.secondaryTextProperties.adjustsFontForContentSizeCategory = YES;
  content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
  BOOL enabled = !OrvexSettingsBool(row[@"disabled"]);
  BOOL destructive = OrvexSettingsBool(row[@"destructive"]);
  content.textProperties.color = !enabled ? UIColor.tertiaryLabelColor : destructive ? UIColor.systemRedColor : UIColor.labelColor;
  UIImage *iconImage = OrvexSettingsIconImage(OrvexSettingsString(row[@"icon"]), destructive || [identifier isEqual:@"records"]);
  if (iconImage != nil) {
    content.image = iconImage;
  }
  cell.contentConfiguration = content;
  cell.accessibilityIdentifier = [@"settings-row-" stringByAppendingString:identifier];
  BOOL actionable = !self.categoryID.length || (!hasMenu && [kind isEqual:@"action"]);
  cell.accessoryType = actionable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
  cell.selectionStyle = actionable && enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
  if (toggle) {
    UISwitch *control = [UISwitch new];
    control.on = OrvexSettingsBool(row[@"on"]);
    control.enabled = enabled;
    control.accessibilityLabel = title;
    control.accessibilityHint = detail;
    __weak OrvexSettingsTable *weakSelf = self;
    [control addAction:[UIAction actionWithHandler:^(UIAction *action) {
      OrvexSettingsTable *owner = weakSelf;
      if (owner == nil || identifier.length == 0) return;
      id currentRows = [owner category][@"rows"];
      if (![currentRows isKindOfClass:NSArray.class]) return;
      // Validate against the latest model, not a recycled cell's older enabled state.
      for (NSDictionary *current in (NSArray *)currentRows) {
        if (![current isKindOfClass:NSDictionary.class]) continue;
        if ([OrvexSettingsString(current[@"id"]) isEqual:identifier] &&
            !OrvexSettingsBool(current[@"disabled"]) &&
            [OrvexSettingsString(current[@"kind"]) isEqual:@"toggle"] &&
            owner.onAction) {
          owner.onAction(@"toggle", identifier, ((UISwitch *)action.sender).isOn);
        }
      }
    }] forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = control;
  } else if (hasMenu) {
    NSMutableArray<UIAction *> *menuActions = [NSMutableArray new];
    __weak OrvexSettingsTable *weakSelf = self;
    for (id optItem in (NSArray *)rawOptions) {
      if (![optItem isKindOfClass:NSDictionary.class]) continue;
      NSDictionary *opt = (NSDictionary *)optItem;
      NSString *optID = OrvexSettingsString(opt[@"id"]);
      NSString *optTitle = OrvexSettingsString(opt[@"title"]);
      if (optID.length == 0 || optTitle.length == 0) continue;
      BOOL selected = OrvexSettingsBool(opt[@"selected"]);
      UIAction *menuAction = [UIAction actionWithTitle:optTitle image:nil identifier:nil handler:^(__kindof UIAction *action) {
        OrvexSettingsTable *owner = weakSelf;
        if (owner == nil || identifier.length == 0) return;
        id currentRows = [owner category][@"rows"];
        if (![currentRows isKindOfClass:NSArray.class]) return;
        for (NSDictionary *current in (NSArray *)currentRows) {
          if (![current isKindOfClass:NSDictionary.class]) continue;
          if ([OrvexSettingsString(current[@"id"]) isEqual:identifier] &&
              !OrvexSettingsBool(current[@"disabled"]) &&
              owner.onAction) {
            owner.onAction(@"select", [NSString stringWithFormat:@"%@:%@", identifier, optID], YES);
          }
        }
      }];
      menuAction.state = selected ? UIMenuElementStateOn : UIMenuElementStateOff;
      [menuActions addObject:menuAction];
    }
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = value.length ? value : @"选择";
    config.baseForegroundColor = enabled ? UIColor.secondaryLabelColor : UIColor.tertiaryLabelColor;
    config.image = [UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightMedium]];
    config.imagePlacement = NSDirectionalRectEdgeTrailing;
    config.imagePadding = 4;
    config.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 0);
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.menu = [UIMenu menuWithChildren:menuActions];
    button.showsMenuAsPrimaryAction = YES;
    button.enabled = enabled;
    button.accessibilityLabel = [NSString stringWithFormat:@"%@，%@", title, value.length ? value : @"选择"];
    [button sizeToFit];
    cell.accessoryView = button;
  } else {
    cell.accessoryView = nil;
  }
  return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  [tableView deselectRowAtIndexPath:indexPath animated:YES];
  NSArray<NSDictionary *> *sectionRows = [self rows:indexPath.section];
  if (indexPath.row < 0 || indexPath.row >= (NSInteger)sectionRows.count) return;
  NSDictionary *row = sectionRows[indexPath.row];
  if (![row isKindOfClass:NSDictionary.class] || OrvexSettingsBool(row[@"disabled"])) return;
  NSString *identifier = OrvexSettingsString(row[@"id"]);
  if (identifier.length == 0) return;
  if (!self.categoryID.length) { if (self.onOpen) self.onOpen(identifier); }
  else if ([OrvexSettingsString(row[@"kind"]) isEqual:@"action"] && self.onAction) self.onAction(@"action", identifier, NO);
}
@end

@interface RCTOrvexSettings : RCTViewComponentView <RCTOrvexSettingsViewProtocol, UINavigationControllerDelegate>
@end
@implementation RCTOrvexSettings {
  UINavigationController *_navigation;
  OrvexSettingsTable *_root;
  NSString *_modelJSON;
  CGFloat _bottomInset;
  CGFloat _detailBottomInset;
}
- (instancetype)init {
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSettingsProps>(); _props = defaultProps;
    _root = [OrvexSettingsTable new]; _root.title = @"设置";
    _navigation = [[UINavigationController alloc] initWithRootViewController:_root];
    _navigation.delegate = self; _navigation.navigationBar.prefersLargeTitles = NO;
    [_navigation setNavigationBarHidden:YES animated:NO];
    __weak RCTOrvexSettings *weakSelf = self;
    _root.onOpen = ^(NSString *identifier) { [weakSelf openCategory:identifier]; };
    self.backgroundColor = UIColor.systemGroupedBackgroundColor;
  }
  return self;
}
- (void)emit:(NSString *)type identifier:(NSString *)identifier value:(BOOL)value depth:(int)depth {
  if (!_eventEmitter || !self.window) return;
  auto emitter = std::static_pointer_cast<const OrvexSettingsEventEmitter>(_eventEmitter);
  emitter->onSettingsEvent({.type=type.UTF8String, .id=(identifier ?: @"").UTF8String, .value=(bool)value, .depth=depth});
}
- (void)openCategory:(NSString *)identifier {
  if (_navigation.viewControllers.count != 1 || _navigation.transitionCoordinator) return;
  NSDictionary *category = nil;
  for (NSDictionary *item in _root.categories) if ([item[@"id"] isEqual:identifier]) { category = item; break; }
  if (!category) return;
  OrvexSettingsTable *detail = [OrvexSettingsTable new]; detail.categoryID = identifier; detail.categories = _root.categories;
  detail.title = category[@"title"]; detail.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
  __weak RCTOrvexSettings *weakSelf = self;
  detail.onAction = ^(NSString *type, NSString *rowID, BOOL value) { [weakSelf emit:type identifier:rowID value:value depth:1]; };
  // Hide the sibling tab bar before the push. Restore only after the pop commits.
  [self emit:@"navigation" identifier:@"" value:NO depth:1];
  [_navigation pushViewController:detail animated:YES];
}
- (void)navigationController:(UINavigationController *)navigationController willShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
  [navigationController setNavigationBarHidden:(viewController == _root) animated:animated];
}
- (void)navigationController:(UINavigationController *)navigationController didShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
  BOOL shouldHide = (viewController == _root);
  if (navigationController.navigationBarHidden != shouldHide) {
    [navigationController setNavigationBarHidden:shouldHide animated:NO];
  }
  [self emit:@"navigation" identifier:@"" value:NO depth:viewController == _root ? 0 : 1];
  [self updateBottomInset];
}
- (void)updateBottomInset {
  for (OrvexSettingsTable *controller in _navigation.viewControllers) {
    CGFloat occupied = controller == _root ? _bottomInset : _detailBottomInset;
    controller.tableView.contentInset = UIEdgeInsetsMake(0, 0, MAX(0, occupied - controller.view.safeAreaInsets.bottom), 0);
    controller.tableView.verticalScrollIndicatorInsets = controller.tableView.contentInset;
  }
}
- (void)attachController {
  if (!self.window || _navigation.parentViewController) return;
  UIViewController *parent = [self reactViewController]; if (!parent || parent == _navigation) return;
  [parent addChildViewController:_navigation];
  _navigation.view.frame = self.bounds; _navigation.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self addSubview:_navigation.view]; [_navigation didMoveToParentViewController:parent];
}
- (void)detachController {
  if (!_navigation.parentViewController) return;
  [_navigation willMoveToParentViewController:nil]; [_navigation.view removeFromSuperview]; [_navigation removeFromParentViewController];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window) [self attachController]; else [self detachController]; }
- (void)layoutSubviews { [super layoutSubviews]; [self attachController]; _navigation.view.frame = self.bounds; [self updateBottomInset]; }
- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps {
  [super updateProps:props oldProps:oldProps];
  const auto &p = static_cast<const OrvexSettingsProps &>(*props);
  NSString *json = [NSString stringWithUTF8String:p.modelJson.c_str()];
  if (![_modelJSON isEqual:json]) {
    NSData *jsonData = [json dataUsingEncoding:NSUTF8StringEncoding];
    id categories = jsonData ? [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil] : nil;
    if (OrvexValidSettingsCategories(categories)) {
      BOOL hadModel = _modelJSON != nil;
      _modelJSON = json;
      // Update existing controllers in place: preserve stack, scroll, and interactive pop state.
      for (OrvexSettingsTable *controller in _navigation.viewControllers) {
        NSString *priorAnnouncement = OrvexSettingsString([controller category][@"announcement"]);
        controller.categories = categories;
        NSString *announcement = OrvexSettingsString([controller category][@"announcement"]);
        if (hadModel && self.window && controller == _navigation.topViewController && announcement.length && ![announcement isEqual:priorAnnouncement])
          UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, announcement);
        CGPoint offset = controller.tableView.contentOffset;
        [controller.tableView reloadData]; [controller.tableView layoutIfNeeded];
        CGFloat maxY = MAX(-controller.tableView.adjustedContentInset.top, controller.tableView.contentSize.height - controller.tableView.bounds.size.height + controller.tableView.adjustedContentInset.bottom);
        offset.y = MIN(MAX(offset.y, -controller.tableView.adjustedContentInset.top), maxY);
        [controller.tableView setContentOffset:offset animated:NO];
      }
    }
  }
  _navigation.overrideUserInterfaceStyle = p.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  UINavigationBarAppearance *appearance = [UINavigationBarAppearance new];
  if (p.reduceTransparency || UIAccessibilityIsReduceTransparencyEnabled()) {
    [appearance configureWithOpaqueBackground]; appearance.backgroundColor = UIColor.systemGroupedBackgroundColor;
  } else [appearance configureWithDefaultBackground];
  _navigation.navigationBar.standardAppearance = appearance;
  _navigation.navigationBar.scrollEdgeAppearance = appearance;
  _navigation.navigationBar.compactAppearance = appearance;
  _bottomInset = p.bottomInset; _detailBottomInset = p.detailBottomInset; [self updateBottomInset];
}
- (void)prepareForRecycle {
  [self detachController];
  [_navigation setViewControllers:@[_root] animated:NO]; _root.categories = @[]; _modelJSON = nil;
  [super prepareForRecycle];
}
+ (ComponentDescriptorProvider)componentDescriptorProvider { return concreteComponentDescriptorProvider<OrvexSettingsComponentDescriptor>(); }
@end
