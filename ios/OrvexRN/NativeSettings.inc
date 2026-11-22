// Settings-only UIKit containment. Other tabs and playback remain RN-owned.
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
}
- (NSDictionary *)category {
  for (NSDictionary *category in self.categories) if ([category[@"id"] isEqual:self.categoryID]) return category;
  return nil;
}
- (NSArray<NSString *> *)groups {
  NSMutableArray *groups = [NSMutableArray new];
  for (NSDictionary *category in self.categories) if (![groups containsObject:category[@"group"]]) [groups addObject:category[@"group"]];
  return groups;
}
- (NSArray<NSDictionary *> *)rows:(NSInteger)section {
  if (self.categoryID.length) return [self category][@"rows"] ?: @[];
  NSString *group = [self groups][section];
  return [self.categories filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *item, NSDictionary *bindings) { return [item[@"group"] isEqual:group]; }]];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.categoryID.length ? 1 : [self groups].count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self rows:section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.categoryID.length ? nil : [self groups][section]; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section { return self.categoryID.length ? [self category][@"footer"] : nil; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  NSDictionary *row = [self rows:indexPath.section][indexPath.row];
  UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
  cell.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
  UIListContentConfiguration *content = [cell defaultContentConfiguration];
  content.text = row[@"title"];
  content.textProperties.numberOfLines = 0;
  content.textProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
  content.textProperties.adjustsFontForContentSizeCategory = YES;
  NSString *value = row[@"value"], *detail = row[@"detail"];
  content.secondaryText = value.length && detail.length ? [NSString stringWithFormat:@"%@\n%@", value, detail] : value.length ? value : detail;
  content.secondaryTextProperties.numberOfLines = 0;
  content.secondaryTextProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
  content.secondaryTextProperties.adjustsFontForContentSizeCategory = YES;
  content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
  BOOL enabled = ![row[@"disabled"] boolValue];
  content.textProperties.color = !enabled ? UIColor.tertiaryLabelColor : [row[@"destructive"] boolValue] ? UIColor.systemRedColor : UIColor.labelColor;
  cell.contentConfiguration = content;
  cell.accessibilityIdentifier = [@"settings-row-" stringByAppendingString:row[@"id"]];
  BOOL toggle = [row[@"kind"] isEqual:@"toggle"];
  BOOL actionable = !self.categoryID.length || [row[@"kind"] isEqual:@"action"];
  cell.accessoryType = actionable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
  cell.selectionStyle = actionable && enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
  if (toggle) {
    UISwitch *control = [UISwitch new]; control.on = [row[@"on"] boolValue]; control.enabled = enabled;
    control.accessibilityLabel = row[@"title"]; control.accessibilityHint = detail;
    __weak OrvexSettingsTable *weakSelf = self;
    NSString *identifier = row[@"id"];
    [control addAction:[UIAction actionWithHandler:^(UIAction *action) {
      OrvexSettingsTable *owner = weakSelf;
      // Validate against the latest model, not a recycled cell's older enabled state.
      for (NSDictionary *current in [owner category][@"rows"]) {
        if ([current[@"id"] isEqual:identifier] && ![current[@"disabled"] boolValue] && [current[@"kind"] isEqual:@"toggle"] && owner.onAction)
          owner.onAction(@"toggle", identifier, ((UISwitch *)action.sender).isOn);
      }
    }] forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = control;
  }
  return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  [tableView deselectRowAtIndexPath:indexPath animated:YES];
  NSDictionary *row = [self rows:indexPath.section][indexPath.row];
  if ([row[@"disabled"] boolValue]) return;
  if (!self.categoryID.length) { if (self.onOpen) self.onOpen(row[@"id"]); }
  else if ([row[@"kind"] isEqual:@"action"] && self.onAction) self.onAction(@"action", row[@"id"], NO);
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
    _root.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    _navigation = [[UINavigationController alloc] initWithRootViewController:_root];
    _navigation.delegate = self; _navigation.navigationBar.prefersLargeTitles = YES;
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
- (void)navigationController:(UINavigationController *)navigationController didShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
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
    id categories = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if ([categories isKindOfClass:NSArray.class] && [categories count] == 6) {
      BOOL hadModel = _modelJSON != nil;
      _modelJSON = json;
      // Update existing controllers in place: preserve stack, scroll, and interactive pop state.
      for (OrvexSettingsTable *controller in _navigation.viewControllers) {
        NSString *priorAnnouncement = [controller category][@"announcement"];
        controller.categories = categories;
        NSString *announcement = [controller category][@"announcement"];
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
