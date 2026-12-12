// Settings-only UIKit containment. Other tabs and playback remain RN-owned.
static NSString *OrvexSettingsString(id value)
{
  return [value isKindOfClass:NSString.class] ? (NSString *)value : nil;
}

static BOOL OrvexSettingsBool(id value)
{
  return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO;
}

static BOOL OrvexValidSettingsRows(id value);
static BOOL OrvexValidSettingsSections(id value);

static BOOL OrvexValidSettingsRows(id value)
{
  if (![value isKindOfClass:NSArray.class]) return NO;
  for (id rowItem in (NSArray *)value) {
    if (![rowItem isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *row = (NSDictionary *)rowItem;
    if (OrvexSettingsString(row[@"id"]).length == 0 ||
        OrvexSettingsString(row[@"title"]).length == 0) {
      return NO;
    }
    if ([OrvexSettingsString(row[@"kind"]) isEqual:@"subpage"]) {
      id subSections = row[@"sections"];
      id subRows = row[@"rows"];
      BOOL hasSections = [subSections isKindOfClass:NSArray.class] && OrvexValidSettingsSections(subSections);
      BOOL hasRows = [subRows isKindOfClass:NSArray.class] && OrvexValidSettingsRows(subRows);
      if (!hasSections && !hasRows) return NO;
    }
  }
  return YES;
}

static BOOL OrvexValidSettingsSections(id value)
{
  if (![value isKindOfClass:NSArray.class]) return NO;
  NSArray *sections = (NSArray *)value;
  if (sections.count == 0) return NO;
  for (id secItem in sections) {
    if (![secItem isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *section = (NSDictionary *)secItem;
    if (!OrvexValidSettingsRows(section[@"rows"])) return NO;
  }
  return YES;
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
        OrvexSettingsString(category[@"group"]).length == 0) {
      return NO;
    }
    id sections = category[@"sections"];
    id rows = category[@"rows"];
    BOOL hasSections = [sections isKindOfClass:NSArray.class] && OrvexValidSettingsSections(sections);
    BOOL hasRows = [rows isKindOfClass:NSArray.class] && OrvexValidSettingsRows(rows);
    if (!hasSections && !hasRows) return NO;
  }
  return YES;
}

static NSArray<NSDictionary *> *OrvexSettingsFlattenRows(NSDictionary *node)
{
  if (![node isKindOfClass:NSDictionary.class]) return @[];
  id sections = node[@"sections"];
  if ([sections isKindOfClass:NSArray.class]) {
    NSMutableArray<NSDictionary *> *collected = [NSMutableArray new];
    for (id secItem in (NSArray *)sections) {
      if (![secItem isKindOfClass:NSDictionary.class]) continue;
      id rows = ((NSDictionary *)secItem)[@"rows"];
      if ([rows isKindOfClass:NSArray.class]) {
        for (id rowItem in (NSArray *)rows) {
          if ([rowItem isKindOfClass:NSDictionary.class]) [collected addObject:rowItem];
        }
      }
    }
    return collected;
  }
  id rows = node[@"rows"];
  if ([rows isKindOfClass:NSArray.class]) {
    NSMutableArray<NSDictionary *> *collected = [NSMutableArray new];
    for (id rowItem in (NSArray *)rows) {
      if ([rowItem isKindOfClass:NSDictionary.class]) [collected addObject:rowItem];
    }
    return collected;
  }
  return @[];
}

static NSDictionary *OrvexSettingsResolveNode(NSArray<NSDictionary *> *categories, NSArray<NSString *> *nodePath)
{
  if (nodePath.count == 0 || ![categories isKindOfClass:NSArray.class]) return nil;
  NSString *rootID = nodePath[0];
  NSDictionary *current = nil;
  for (NSDictionary *category in categories) {
    if ([category isKindOfClass:NSDictionary.class] &&
        [OrvexSettingsString(category[@"id"]) isEqual:rootID]) {
      current = category;
      break;
    }
  }
  if (!current) return nil;
  for (NSUInteger i = 1; i < nodePath.count; i++) {
    NSString *childID = nodePath[i];
    NSDictionary *next = nil;
    for (NSDictionary *row in OrvexSettingsFlattenRows(current)) {
      if ([OrvexSettingsString(row[@"id"]) isEqual:childID]) {
        next = row;
        break;
      }
    }
    if (!next) return nil;
    current = next;
  }
  return current;
}

// Aligned with src/ui/designTokens.ts:
// Light: #F2F4F8 canvas / #FFFFFF surface / #F6F7FA highlight / #2F6BFF accent
// Dark:  #07090E canvas / #13161D surface / #1E222C highlight / #6E9BFF accent
static UIColor *OrvexSettingsDynamicColor(UIColor *lightColor, UIColor *darkColor)
{
  return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
    return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? darkColor : lightColor;
  }];
}

static UIColor *OrvexSettingsCanvasColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:242.0 / 255.0 green:244.0 / 255.0 blue:248.0 / 255.0 alpha:1.0],
      [UIColor colorWithRed:7.0 / 255.0 green:9.0 / 255.0 blue:14.0 / 255.0 alpha:1.0]);
}

static UIColor *OrvexSettingsSurfaceColor(void)
{
  return OrvexSettingsDynamicColor(
      UIColor.whiteColor,
      [UIColor colorWithRed:19.0 / 255.0 green:22.0 / 255.0 blue:29.0 / 255.0 alpha:1.0]);
}

static UIColor *OrvexSettingsSurfaceHighlightColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:246.0 / 255.0 green:247.0 / 255.0 blue:250.0 / 255.0 alpha:1.0],
      [UIColor colorWithRed:30.0 / 255.0 green:34.0 / 255.0 blue:44.0 / 255.0 alpha:1.0]);
}

static UIColor *OrvexSettingsLabelColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:13.0 / 255.0 green:18.0 / 255.0 blue:32.0 / 255.0 alpha:1.0],
      [UIColor colorWithRed:243.0 / 255.0 green:245.0 / 255.0 blue:250.0 / 255.0 alpha:1.0]);
}

static UIColor *OrvexSettingsSecondaryLabelColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:40.0 / 255.0 green:48.0 / 255.0 blue:66.0 / 255.0 alpha:0.68],
      [UIColor colorWithRed:225.0 / 255.0 green:232.0 / 255.0 blue:245.0 / 255.0 alpha:0.62]);
}

static UIColor *OrvexSettingsTertiaryLabelColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:40.0 / 255.0 green:48.0 / 255.0 blue:66.0 / 255.0 alpha:0.42],
      [UIColor colorWithRed:225.0 / 255.0 green:232.0 / 255.0 blue:245.0 / 255.0 alpha:0.36]);
}

static UIColor *OrvexSettingsSeparatorColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:30.0 / 255.0 green:40.0 / 255.0 blue:60.0 / 255.0 alpha:0.10],
      [UIColor colorWithWhite:1.0 alpha:0.09]);
}

static UIColor *OrvexSettingsAccentColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:47.0 / 255.0 green:107.0 / 255.0 blue:255.0 / 255.0 alpha:1.0],
      [UIColor colorWithRed:110.0 / 255.0 green:155.0 / 255.0 blue:255.0 / 255.0 alpha:1.0]);
}

static UIColor *OrvexSettingsDangerColor(void)
{
  return OrvexSettingsDynamicColor(
      [UIColor colorWithRed:229.0 / 255.0 green:72.0 / 255.0 blue:77.0 / 255.0 alpha:1.0],
      [UIColor colorWithRed:255.0 / 255.0 green:99.0 / 255.0 blue:105.0 / 255.0 alpha:1.0]);
}

static UIImage *OrvexSettingsIconImage(NSString *symbolName, BOOL destructive, BOOL dark)
{
  if (symbolName.length == 0) return nil;
  UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium];
  UIImage *symbol = [UIImage systemImageNamed:symbolName withConfiguration:config];
  if (symbol == nil) return nil;
  UIColor *tintColor = destructive
      ? (dark ? [UIColor colorWithRed:255.0 / 255.0 green:99.0 / 255.0 blue:105.0 / 255.0 alpha:1.0]
              : [UIColor colorWithRed:229.0 / 255.0 green:72.0 / 255.0 blue:77.0 / 255.0 alpha:1.0])
      : (dark ? [UIColor colorWithRed:110.0 / 255.0 green:155.0 / 255.0 blue:255.0 / 255.0 alpha:1.0]
              : [UIColor colorWithRed:47.0 / 255.0 green:107.0 / 255.0 blue:255.0 / 255.0 alpha:1.0]);
  UIColor *badgeColor = [tintColor colorWithAlphaComponent:(dark ? 0.16 : 0.12)];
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
@property(nonatomic, copy) NSArray<NSString *> *nodePath;
@property(nonatomic, copy) void (^onOpen)(NSArray<NSString *> *path);
@property(nonatomic, copy) void (^onAction)(NSString *type, NSString *identifier, BOOL value);
@end
@implementation OrvexSettingsTable
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = OrvexSettingsCanvasColor();
  self.tableView.backgroundColor = OrvexSettingsCanvasColor();
  self.tableView.separatorColor = OrvexSettingsSeparatorColor();
  self.tableView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 20, 0, 20);
  self.tableView.rowHeight = UITableViewAutomaticDimension;
  self.tableView.estimatedRowHeight = 60;
  self.tableView.cellLayoutMarginsFollowReadableWidth = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad);
  if (self.nodePath.count == 0) {
    if (@available(iOS 15.0, *)) {
      self.tableView.sectionHeaderTopPadding = 8;
    }
    CGFloat headerWidth = CGRectGetWidth(self.tableView.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, headerWidth > 0 ? headerWidth : 320, 57)];
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 10, MAX(0, CGRectGetWidth(header.bounds) - 40), 41)];
    titleLabel.text = @"设置";
    titleLabel.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    titleLabel.textColor = OrvexSettingsLabelColor();
    titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [header addSubview:titleLabel];
    self.tableView.tableHeaderView = header;
  }
}
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  if (self.nodePath.count == 0 && self.tableView.tableHeaderView != nil) {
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
  return OrvexSettingsResolveNode(self.categories, self.nodePath);
}
- (NSArray<NSDictionary *> *)detailSections {
  if (self.nodePath.count == 0) return @[];
  NSDictionary *node = [self category];
  id sections = node[@"sections"];
  if ([sections isKindOfClass:NSArray.class] && [(NSArray *)sections count] > 0) {
    return (NSArray<NSDictionary *> *)sections;
  }
  id rows = [node[@"rows"] isKindOfClass:NSArray.class] ? node[@"rows"] : @[];
  NSString *footer = OrvexSettingsString(node[@"footer"]) ?: @"";
  return @[@{@"rows": rows, @"footer": footer}];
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
  if (self.nodePath.count > 0) {
    NSArray<NSDictionary *> *sections = [self detailSections];
    if (section < 0 || section >= (NSInteger)sections.count) return @[];
    id rows = sections[section][@"rows"];
    return [rows isKindOfClass:NSArray.class] ? rows : @[];
  }
  NSArray<NSString *> *groups = [self groups];
  if (section < 0 || section >= (NSInteger)groups.count) return @[];
  NSString *group = groups[section];
  return [self.categories filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *item, NSDictionary *bindings) {
    return [item isKindOfClass:NSDictionary.class] && [OrvexSettingsString(item[@"group"]) isEqual:group];
  }]];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.nodePath.count ? [self detailSections].count : [self groups].count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self rows:section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
  if (self.nodePath.count > 0) {
    NSArray<NSDictionary *> *sections = [self detailSections];
    if (section < 0 || section >= (NSInteger)sections.count) return nil;
    NSString *title = OrvexSettingsString(sections[section][@"title"]);
    return title.length ? title : nil;
  }
  NSArray<NSString *> *groups = [self groups];
  return (section >= 0 && section < (NSInteger)groups.count) ? groups[section] : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
  if (self.nodePath.count > 0) {
    NSArray<NSDictionary *> *sections = [self detailSections];
    if (section < 0 || section >= (NSInteger)sections.count) return nil;
    NSString *sectionFooter = OrvexSettingsString(sections[section][@"footer"]);
    if (sectionFooter.length) return sectionFooter;
    if (section == (NSInteger)sections.count - 1) {
      NSString *nodeFooter = OrvexSettingsString([self category][@"footer"]);
      return nodeFooter.length ? nodeFooter : nil;
    }
    return nil;
  }
  return nil;
}
- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
  if ([view isKindOfClass:UITableViewHeaderFooterView.class]) {
    UITableViewHeaderFooterView *headerFooter = (UITableViewHeaderFooterView *)view;
    headerFooter.textLabel.textColor = OrvexSettingsSecondaryLabelColor();
  }
}
- (void)tableView:(UITableView *)tableView willDisplayFooterView:(UIView *)view forSection:(NSInteger)section {
  if ([view isKindOfClass:UITableViewHeaderFooterView.class]) {
    UITableViewHeaderFooterView *headerFooter = (UITableViewHeaderFooterView *)view;
    headerFooter.textLabel.textColor = OrvexSettingsSecondaryLabelColor();
  }
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  NSArray<NSDictionary *> *sectionRows = [self rows:indexPath.section];
  NSDictionary *row = (indexPath.row >= 0 && indexPath.row < (NSInteger)sectionRows.count && [sectionRows[indexPath.row] isKindOfClass:NSDictionary.class])
      ? sectionRows[indexPath.row] : @{};
  UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OrvexSettingsRow"]
      ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"OrvexSettingsRow"];
  cell.backgroundColor = OrvexSettingsSurfaceColor();
  cell.configurationUpdateHandler = ^(UITableViewCell *c, UICellConfigurationState *state) {
    UIBackgroundConfiguration *bg = [UIBackgroundConfiguration listGroupedCellConfiguration];
    bg.backgroundColor = (state.highlighted || state.selected)
        ? OrvexSettingsSurfaceHighlightColor()
        : OrvexSettingsSurfaceColor();
    c.backgroundConfiguration = bg;
  };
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
  BOOL isSubpage = [kind isEqual:@"subpage"];
  id rawOptions = row[@"options"];
  BOOL hasMenu = !toggle && !isSubpage && [rawOptions isKindOfClass:NSArray.class] && [(NSArray *)rawOptions count] > 0;
  content.secondaryText = hasMenu
      ? (detail.length ? detail : nil)
      : (value.length && detail.length ? [NSString stringWithFormat:@"%@\n%@", value, detail] : value.length ? value : detail);
  content.secondaryTextProperties.numberOfLines = 0;
  content.secondaryTextProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
  content.secondaryTextProperties.adjustsFontForContentSizeCategory = YES;
  content.secondaryTextProperties.color = OrvexSettingsSecondaryLabelColor();
  BOOL enabled = !OrvexSettingsBool(row[@"disabled"]);
  BOOL destructive = OrvexSettingsBool(row[@"destructive"]);
  content.textProperties.color = !enabled ? OrvexSettingsTertiaryLabelColor() : destructive ? OrvexSettingsDangerColor() : OrvexSettingsLabelColor();
  BOOL isDark = (tableView.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
  UIImage *iconImage = OrvexSettingsIconImage(OrvexSettingsString(row[@"icon"]), destructive || [identifier isEqual:@"records"], isDark);
  if (iconImage != nil) {
    content.image = iconImage;
  }
  cell.contentConfiguration = content;
  cell.accessibilityIdentifier = [@"settings-row-" stringByAppendingString:identifier];
  BOOL actionable = (self.nodePath.count == 0) || isSubpage || (!hasMenu && [kind isEqual:@"action"]);
  cell.accessoryType = actionable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
  cell.selectionStyle = actionable && enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
  if (toggle) {
    UISwitch *control = [UISwitch new];
    control.on = OrvexSettingsBool(row[@"on"]);
    control.onTintColor = OrvexSettingsAccentColor();
    control.enabled = enabled;
    control.accessibilityLabel = title;
    control.accessibilityHint = detail;
    __weak OrvexSettingsTable *weakSelf = self;
    [control addAction:[UIAction actionWithHandler:^(UIAction *action) {
      OrvexSettingsTable *owner = weakSelf;
      if (owner == nil || identifier.length == 0) return;
      // Validate against the latest model, not a recycled cell's older enabled state.
      for (NSDictionary *current in OrvexSettingsFlattenRows([owner category])) {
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
        for (NSDictionary *current in OrvexSettingsFlattenRows([owner category])) {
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
    config.baseForegroundColor = enabled ? OrvexSettingsSecondaryLabelColor() : OrvexSettingsTertiaryLabelColor();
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
  if (self.nodePath.count == 0) {
    if (self.onOpen) self.onOpen(@[identifier]);
    return;
  }
  NSString *kind = OrvexSettingsString(row[@"kind"]);
  if ([kind isEqual:@"subpage"]) {
    if (self.onOpen) self.onOpen([self.nodePath arrayByAddingObject:identifier]);
    return;
  }
  BOOL hasMenu = [row[@"options"] isKindOfClass:NSArray.class] && [(NSArray *)row[@"options"] count] > 0;
  if ([kind isEqual:@"action"] && !hasMenu && self.onAction) {
    self.onAction(@"action", identifier, NO);
  }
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
  BOOL _hasTheme;
  BOOL _lastDark;
}
- (instancetype)init {
  if (self = [super init]) {
    static const auto defaultProps = std::make_shared<const OrvexSettingsProps>(); _props = defaultProps;
    _root = [OrvexSettingsTable new]; _root.title = @"设置";
    _navigation = [[UINavigationController alloc] initWithRootViewController:_root];
    _navigation.delegate = self; _navigation.navigationBar.prefersLargeTitles = NO;
    _navigation.view.backgroundColor = OrvexSettingsCanvasColor();
    _navigation.navigationBar.tintColor = OrvexSettingsAccentColor();
    [_navigation setNavigationBarHidden:YES animated:NO];
    __weak RCTOrvexSettings *weakSelf = self;
    _root.onOpen = ^(NSArray<NSString *> *path) { [weakSelf openPath:path]; };
    self.backgroundColor = OrvexSettingsCanvasColor();
  }
  return self;
}
- (void)emit:(NSString *)type identifier:(NSString *)identifier value:(BOOL)value depth:(int)depth {
  if ([type isEqualToString:@"toggle"] && [identifier isEqualToString:@"miniPlayer"]) {
    OrvexSetAutoMiniWindowEnabled(value);
  } else if ([type isEqualToString:@"select"] && [identifier hasPrefix:@"endMode:"]) {
    OrvexSetPlaybackEndModeValue([identifier substringFromIndex:8]);
  }
  if (!_eventEmitter || !self.window) return;
  auto emitter = std::static_pointer_cast<const OrvexSettingsEventEmitter>(_eventEmitter);
  emitter->onSettingsEvent({.type=type.UTF8String, .id=(identifier ?: @"").UTF8String, .value=(bool)value, .depth=depth});
}
- (void)openPath:(NSArray<NSString *> *)path {
  if (path.count == 0 || _navigation.transitionCoordinator || path.count != _navigation.viewControllers.count) return;
  NSDictionary *node = OrvexSettingsResolveNode(_root.categories, path);
  if (!node) return;
  OrvexSettingsTable *detail = [OrvexSettingsTable new];
  detail.nodePath = path;
  detail.categories = _root.categories;
  detail.title = OrvexSettingsString(node[@"title"]);
  detail.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
  __weak RCTOrvexSettings *weakSelf = self;
  detail.onOpen = ^(NSArray<NSString *> *nextPath) { [weakSelf openPath:nextPath]; };
  detail.onAction = ^(NSString *type, NSString *rowID, BOOL value) { [weakSelf emit:type identifier:rowID value:value depth:1]; };
  if (_navigation.viewControllers.count == 1) {
    // Hide the sibling tab bar before the push. Restore only after the pop commits.
    [self emit:@"navigation" identifier:@"" value:NO depth:1];
  }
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
  BOOL themeChanged = !_hasTheme || _lastDark != (BOOL)p.dark;
  _hasTheme = YES;
  _lastDark = (BOOL)p.dark;
  _navigation.overrideUserInterfaceStyle = p.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
  BOOL reloadedForModel = NO;
  NSString *json = [NSString stringWithUTF8String:p.modelJson.c_str()];
  if (![_modelJSON isEqual:json]) {
    NSData *jsonData = [json dataUsingEncoding:NSUTF8StringEncoding];
    id categories = jsonData ? [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil] : nil;
    if (OrvexValidSettingsCategories(categories)) {
      BOOL hadModel = _modelJSON != nil;
      _modelJSON = json;
      reloadedForModel = YES;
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
  if (themeChanged && !reloadedForModel && _modelJSON != nil) {
    for (OrvexSettingsTable *controller in _navigation.viewControllers) {
      CGPoint offset = controller.tableView.contentOffset;
      [controller.tableView reloadData]; [controller.tableView layoutIfNeeded];
      CGFloat maxY = MAX(-controller.tableView.adjustedContentInset.top, controller.tableView.contentSize.height - controller.tableView.bounds.size.height + controller.tableView.adjustedContentInset.bottom);
      offset.y = MIN(MAX(offset.y, -controller.tableView.adjustedContentInset.top), maxY);
      [controller.tableView setContentOffset:offset animated:NO];
    }
  }
  UINavigationBarAppearance *appearance = [UINavigationBarAppearance new];
  appearance.titleTextAttributes = @{NSForegroundColorAttributeName: OrvexSettingsLabelColor()};
  if (p.reduceTransparency || UIAccessibilityIsReduceTransparencyEnabled()) {
    [appearance configureWithOpaqueBackground]; appearance.backgroundColor = OrvexSettingsCanvasColor();
  } else {
    [appearance configureWithDefaultBackground];
    appearance.backgroundColor = [OrvexSettingsCanvasColor() colorWithAlphaComponent:0.84];
  }
  _navigation.navigationBar.tintColor = OrvexSettingsAccentColor();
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
