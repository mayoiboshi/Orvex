#import "OrvexDanmakuTypes.h"
#include <algorithm>
#include <cmath>
#include <vector>

NSNotificationName const OrvexDanmakuPreferencesDidChangeNotification =
    @"OrvexDanmakuPreferencesDidChangeNotification";
NSString *const OrvexDanmakuDefaultApiBaseURL = @"https://api.dandanplay.net";

static NSString *const OrvexDanmakuKeyEnabled = @"orvex.danmaku.enabled";
static NSString *const OrvexDanmakuKeyAutoLoad = @"orvex.danmaku.autoLoad";
static NSString *const OrvexDanmakuKeyAreaRatio = @"orvex.danmaku.areaRatio";
static NSString *const OrvexDanmakuKeyOpacity = @"orvex.danmaku.opacity";
static NSString *const OrvexDanmakuKeyFontScale = @"orvex.danmaku.fontScale";
static NSString *const OrvexDanmakuKeySpeedScale = @"orvex.danmaku.speedScale";
static NSString *const OrvexDanmakuKeyMaxOnScreen = @"orvex.danmaku.maxOnScreen";
static NSString *const OrvexDanmakuKeyAllowScroll = @"orvex.danmaku.allowScroll";
static NSString *const OrvexDanmakuKeyAllowTop = @"orvex.danmaku.allowTop";
static NSString *const OrvexDanmakuKeyAllowBottom = @"orvex.danmaku.allowBottom";
static NSString *const OrvexDanmakuKeyBottomToScroll = @"orvex.danmaku.bottomToScroll";
static NSString *const OrvexDanmakuKeyAllowColor = @"orvex.danmaku.allowColor";
static NSString *const OrvexDanmakuKeyChConvert = @"orvex.danmaku.chConvert";
static NSString *const OrvexDanmakuKeyBlockRules = @"orvex.danmaku.blockRules";
static NSString *const OrvexDanmakuKeyAppId = @"orvex.danmaku.appId";
static NSString *const OrvexDanmakuKeyAppSecret = @"orvex.danmaku.appSecret";
static NSString *const OrvexDanmakuKeyApiBaseUrl = @"orvex.danmaku.apiBaseUrl";

@implementation OrvexDanmakuComment
@end

static double ClampDouble(double v, double lo, double hi)
{
  if (!std::isfinite(v)) return lo;
  return MIN(hi, MAX(lo, v));
}

static NSString *CleanSecretString(id value, NSUInteger maxLen)
{
  if (![value isKindOfClass:NSString.class]) return @"";
  NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  trimmed = [[trimmed componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@""];
  if (trimmed.length > maxLen) trimmed = [trimmed substringToIndex:maxLen];
  return trimmed;
}

static NSArray<NSString *> *CleanBlockRules(id value)
{
  if (![value isKindOfClass:NSArray.class]) return @[];
  NSMutableOrderedSet<NSString *> *set = [NSMutableOrderedSet new];
  for (id item in (NSArray *)value) {
    if (![item isKindOfClass:NSString.class]) continue;
    NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0 || trimmed.length > 200) continue;
    [set addObject:trimmed];
    if (set.count >= 200) break;
  }
  return set.array;
}

NSString *OrvexDanmakuValidateHttpsBaseUrl(NSString *raw, NSString *fallback)
{
  NSString *trimmed = CleanSecretString(raw, 512);
  while ([trimmed hasSuffix:@"/"]) {
    trimmed = [trimmed substringToIndex:trimmed.length - 1];
  }
  if (trimmed.length == 0) return fallback;
  NSURL *parsed = [NSURL URLWithString:trimmed];
  if (parsed == nil || ![parsed.scheme.lowercaseString isEqualToString:@"https"] ||
      parsed.host.length == 0 || parsed.user.length > 0 || parsed.password.length > 0) {
    return fallback;
  }
  NSURLComponents *comp = [NSURLComponents componentsWithURL:parsed resolvingAgainstBaseURL:NO];
  if (comp == nil) return fallback;
  comp.query = nil;
  comp.fragment = nil;
  NSString *path = comp.path ?: @"";
  while ([path hasSuffix:@"/"]) {
    path = [path substringToIndex:path.length - 1];
  }
  comp.path = path;
  return comp.string.length > 0 ? comp.string : fallback;
}

@implementation OrvexDanmakuPreferences

+ (instancetype)defaultPreferences
{
  OrvexDanmakuPreferences *prefs = [OrvexDanmakuPreferences new];
  prefs.enabled = YES;
  prefs.autoLoad = YES;
  prefs.areaRatio = 0.50;
  prefs.opacity = 0.85;
  prefs.fontScale = 1.0;
  prefs.speedScale = 1.0;
  prefs.maxOnScreen = 60;
  prefs.allowScroll = YES;
  prefs.allowTop = YES;
  prefs.allowBottom = YES;
  prefs.bottomToScroll = YES;
  prefs.allowColor = YES;
  prefs.chConvert = 1;
  prefs.blockRules = @[];
  prefs.appId = @"";
  prefs.appSecret = @"";
  prefs.apiBaseUrl = OrvexDanmakuDefaultApiBaseURL;
  return prefs;
}

+ (instancetype)loadFromDefaults
{
  OrvexDanmakuPreferences *prefs = [self defaultPreferences];
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults objectForKey:OrvexDanmakuKeyEnabled] != nil) {
    prefs.enabled = [defaults boolForKey:OrvexDanmakuKeyEnabled];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAutoLoad] != nil) {
    prefs.autoLoad = [defaults boolForKey:OrvexDanmakuKeyAutoLoad];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAreaRatio] != nil) {
    prefs.areaRatio = ClampDouble([defaults doubleForKey:OrvexDanmakuKeyAreaRatio], 0.25, 1.0);
  }
  if ([defaults objectForKey:OrvexDanmakuKeyOpacity] != nil) {
    prefs.opacity = ClampDouble([defaults doubleForKey:OrvexDanmakuKeyOpacity], 0.20, 1.0);
  }
  if ([defaults objectForKey:OrvexDanmakuKeyFontScale] != nil) {
    prefs.fontScale = ClampDouble([defaults doubleForKey:OrvexDanmakuKeyFontScale], 0.75, 1.50);
  }
  if ([defaults objectForKey:OrvexDanmakuKeySpeedScale] != nil) {
    prefs.speedScale = ClampDouble([defaults doubleForKey:OrvexDanmakuKeySpeedScale], 0.60, 1.60);
  }
  if ([defaults objectForKey:OrvexDanmakuKeyMaxOnScreen] != nil) {
    NSInteger m = [defaults integerForKey:OrvexDanmakuKeyMaxOnScreen];
    prefs.maxOnScreen = MIN(120, MAX(20, m));
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAllowScroll] != nil) {
    prefs.allowScroll = [defaults boolForKey:OrvexDanmakuKeyAllowScroll];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAllowTop] != nil) {
    prefs.allowTop = [defaults boolForKey:OrvexDanmakuKeyAllowTop];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAllowBottom] != nil) {
    prefs.allowBottom = [defaults boolForKey:OrvexDanmakuKeyAllowBottom];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyBottomToScroll] != nil) {
    prefs.bottomToScroll = [defaults boolForKey:OrvexDanmakuKeyBottomToScroll];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyAllowColor] != nil) {
    prefs.allowColor = [defaults boolForKey:OrvexDanmakuKeyAllowColor];
  }
  if ([defaults objectForKey:OrvexDanmakuKeyChConvert] != nil) {
    NSInteger c = [defaults integerForKey:OrvexDanmakuKeyChConvert];
    prefs.chConvert = (c == 0 || c == 1 || c == 2) ? c : 1;
  }
  prefs.blockRules = CleanBlockRules([defaults objectForKey:OrvexDanmakuKeyBlockRules]);
  prefs.appId = CleanSecretString([defaults stringForKey:OrvexDanmakuKeyAppId], 256);
  prefs.appSecret = CleanSecretString([defaults stringForKey:OrvexDanmakuKeyAppSecret], 512);
  prefs.apiBaseUrl = OrvexDanmakuValidateHttpsBaseUrl(
      [defaults stringForKey:OrvexDanmakuKeyApiBaseUrl], OrvexDanmakuDefaultApiBaseURL);
  return prefs;
}

- (void)applyDictionaryPatch:(NSDictionary<NSString *, id> *)patch
{
  if (![patch isKindOfClass:NSDictionary.class]) return;
  if ([patch[@"enabled"] isKindOfClass:NSNumber.class]) self.enabled = [patch[@"enabled"] boolValue];
  if ([patch[@"autoLoad"] isKindOfClass:NSNumber.class]) self.autoLoad = [patch[@"autoLoad"] boolValue];
  if ([patch[@"areaRatio"] isKindOfClass:NSNumber.class]) {
    self.areaRatio = ClampDouble([patch[@"areaRatio"] doubleValue], 0.25, 1.0);
  }
  if ([patch[@"opacity"] isKindOfClass:NSNumber.class]) {
    self.opacity = ClampDouble([patch[@"opacity"] doubleValue], 0.20, 1.0);
  }
  if ([patch[@"fontScale"] isKindOfClass:NSNumber.class]) {
    self.fontScale = ClampDouble([patch[@"fontScale"] doubleValue], 0.75, 1.50);
  }
  if ([patch[@"speedScale"] isKindOfClass:NSNumber.class]) {
    self.speedScale = ClampDouble([patch[@"speedScale"] doubleValue], 0.60, 1.60);
  }
  if ([patch[@"maxOnScreen"] isKindOfClass:NSNumber.class]) {
    self.maxOnScreen = MIN(120, MAX(20, [patch[@"maxOnScreen"] integerValue]));
  }
  if ([patch[@"allowScroll"] isKindOfClass:NSNumber.class]) self.allowScroll = [patch[@"allowScroll"] boolValue];
  if ([patch[@"allowTop"] isKindOfClass:NSNumber.class]) self.allowTop = [patch[@"allowTop"] boolValue];
  if ([patch[@"allowBottom"] isKindOfClass:NSNumber.class]) self.allowBottom = [patch[@"allowBottom"] boolValue];
  if ([patch[@"bottomToScroll"] isKindOfClass:NSNumber.class]) self.bottomToScroll = [patch[@"bottomToScroll"] boolValue];
  if ([patch[@"allowColor"] isKindOfClass:NSNumber.class]) self.allowColor = [patch[@"allowColor"] boolValue];
  if ([patch[@"chConvert"] isKindOfClass:NSNumber.class]) {
    NSInteger c = [patch[@"chConvert"] integerValue];
    self.chConvert = (c == 0 || c == 1 || c == 2) ? c : 1;
  }
  if ([patch[@"blockRules"] isKindOfClass:NSArray.class]) {
    self.blockRules = CleanBlockRules(patch[@"blockRules"]);
  }
  if ([patch[@"appId"] isKindOfClass:NSString.class]) {
    self.appId = CleanSecretString(patch[@"appId"], 256);
  }
  if ([patch[@"appSecret"] isKindOfClass:NSString.class]) {
    self.appSecret = CleanSecretString(patch[@"appSecret"], 512);
  }
  if ([patch[@"apiBaseUrl"] isKindOfClass:NSString.class]) {
    self.apiBaseUrl = OrvexDanmakuValidateHttpsBaseUrl(patch[@"apiBaseUrl"], OrvexDanmakuDefaultApiBaseURL);
  }
}

- (void)saveToDefaultsAndNotify:(BOOL)notify
{
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  [defaults setBool:self.enabled forKey:OrvexDanmakuKeyEnabled];
  [defaults setBool:self.autoLoad forKey:OrvexDanmakuKeyAutoLoad];
  [defaults setDouble:ClampDouble(self.areaRatio, 0.25, 1.0) forKey:OrvexDanmakuKeyAreaRatio];
  [defaults setDouble:ClampDouble(self.opacity, 0.20, 1.0) forKey:OrvexDanmakuKeyOpacity];
  [defaults setDouble:ClampDouble(self.fontScale, 0.75, 1.50) forKey:OrvexDanmakuKeyFontScale];
  [defaults setDouble:ClampDouble(self.speedScale, 0.60, 1.60) forKey:OrvexDanmakuKeySpeedScale];
  [defaults setInteger:MIN(120, MAX(20, self.maxOnScreen)) forKey:OrvexDanmakuKeyMaxOnScreen];
  [defaults setBool:self.allowScroll forKey:OrvexDanmakuKeyAllowScroll];
  [defaults setBool:self.allowTop forKey:OrvexDanmakuKeyAllowTop];
  [defaults setBool:self.allowBottom forKey:OrvexDanmakuKeyAllowBottom];
  [defaults setBool:self.bottomToScroll forKey:OrvexDanmakuKeyBottomToScroll];
  [defaults setBool:self.allowColor forKey:OrvexDanmakuKeyAllowColor];
  [defaults setInteger:(self.chConvert == 0 || self.chConvert == 1 || self.chConvert == 2) ? self.chConvert : 1
               forKey:OrvexDanmakuKeyChConvert];
  [defaults setObject:CleanBlockRules(self.blockRules) forKey:OrvexDanmakuKeyBlockRules];
  [defaults setObject:CleanSecretString(self.appId, 256) forKey:OrvexDanmakuKeyAppId];
  [defaults setObject:CleanSecretString(self.appSecret, 512) forKey:OrvexDanmakuKeyAppSecret];
  [defaults setObject:OrvexDanmakuValidateHttpsBaseUrl(self.apiBaseUrl, OrvexDanmakuDefaultApiBaseURL)
               forKey:OrvexDanmakuKeyApiBaseUrl];
  if (notify) {
    dispatch_async(dispatch_get_main_queue(), ^{
      [NSNotificationCenter.defaultCenter postNotificationName:OrvexDanmakuPreferencesDidChangeNotification
                                                        object:nil];
    });
  }
}

- (NSDictionary<NSString *, id> *)toDictionary
{
  return @{
    @"enabled": @(self.enabled),
    @"autoLoad": @(self.autoLoad),
    @"areaRatio": @(self.areaRatio),
    @"opacity": @(self.opacity),
    @"fontScale": @(self.fontScale),
    @"speedScale": @(self.speedScale),
    @"maxOnScreen": @(self.maxOnScreen),
    @"allowScroll": @(self.allowScroll),
    @"allowTop": @(self.allowTop),
    @"allowBottom": @(self.allowBottom),
    @"bottomToScroll": @(self.bottomToScroll),
    @"allowColor": @(self.allowColor),
    @"chConvert": @(self.chConvert),
    @"blockRules": self.blockRules ?: @[],
    @"appId": self.appId ?: @"",
    @"appSecret": self.appSecret ?: @"",
    @"apiBaseUrl": self.apiBaseUrl ?: OrvexDanmakuDefaultApiBaseURL,
  };
}

@end

static OrvexDanmakuMode NormalizeDanmakuMode(NSInteger rawMode)
{
  if (rawMode == 4) return OrvexDanmakuModeBottom;
  if (rawMode == 5) return OrvexDanmakuModeTop;
  return OrvexDanmakuModeScroll;
}

static BOOL IsSupportedDanmakuRawMode(NSInteger rawMode)
{
  return rawMode == 1 || rawMode == 2 || rawMode == 3 || rawMode == 4 || rawMode == 5;
}

static NSArray<OrvexDanmakuComment *> *SortCommentsByTime(NSMutableArray<OrvexDanmakuComment *> *items)
{
  [items sortUsingComparator:^NSComparisonResult(OrvexDanmakuComment *a, OrvexDanmakuComment *b) {
    if (a.timeSec < b.timeSec) return NSOrderedAscending;
    if (a.timeSec > b.timeSec) return NSOrderedDescending;
    if (a.cid < b.cid) return NSOrderedAscending;
    if (a.cid > b.cid) return NSOrderedDescending;
    return NSOrderedSame;
  }];
  return items;
}

@interface OrvexBilibiliXMLParserDelegate : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<OrvexDanmakuComment *> *items;
@property (nonatomic, assign) BOOL inDElement;
@property (nonatomic, copy) NSString *currentP;
@property (nonatomic, strong) NSMutableString *currentText;
@property (nonatomic, assign) int64_t nextCid;
@end

@implementation OrvexBilibiliXMLParserDelegate

- (instancetype)init
{
  if (self = [super init]) {
    _items = [NSMutableArray new];
    _currentText = [NSMutableString new];
    _nextCid = 1;
  }
  return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
    attributes:(NSDictionary<NSString *, NSString *> *)attributeDict
{
  if ([elementName isEqualToString:@"d"]) {
    _inDElement = YES;
    _currentP = attributeDict[@"p"];
    [_currentText setString:@""];
  }
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string
{
  if (_inDElement && string.length > 0) {
    [_currentText appendString:string];
  }
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
{
  if (!_inDElement || ![elementName isEqualToString:@"d"]) return;
  _inDElement = NO;
  NSString *text = [_currentText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  text = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
  if (text.length == 0 || _currentP.length == 0) return;

  NSArray<NSString *> *parts = [_currentP componentsSeparatedByString:@","];
  if (parts.count < 2) return;
  double timeSec = parts[0].doubleValue;
  NSInteger rawMode = parts[1].integerValue;
  if (!std::isfinite(timeSec) || timeSec < 0 || !IsSupportedDanmakuRawMode(rawMode)) return;

  uint32_t colorRGB = 0xFFFFFF;
  if (parts.count >= 4) {
    long long rawColor = parts[3].longLongValue;
    if (rawColor >= 0 && rawColor <= 0xFFFFFF) {
      colorRGB = (uint32_t)rawColor;
    }
  }
  int64_t cid = _nextCid++;
  if (parts.count >= 8) {
    int64_t parsedCid = parts[7].longLongValue;
    if (parsedCid > 0) cid = parsedCid;
  }

  OrvexDanmakuComment *item = [OrvexDanmakuComment new];
  item.timeSec = timeSec;
  item.mode = NormalizeDanmakuMode(rawMode);
  item.colorRGB = colorRGB;
  item.cid = cid;
  item.text = text.length > 200 ? [text substringToIndex:200] : text;
  [_items addObject:item];
}

@end

NSArray<OrvexDanmakuComment *> *OrvexDanmakuParseBilibiliXML(NSData *xmlData)
{
  if (xmlData.length == 0) return @[];
  OrvexBilibiliXMLParserDelegate *delegate = [OrvexBilibiliXMLParserDelegate new];
  NSXMLParser *parser = [[NSXMLParser alloc] initWithData:xmlData];
  parser.delegate = delegate;
  [parser parse];
  return SortCommentsByTime(delegate.items);
}

NSArray<OrvexDanmakuComment *> *OrvexDanmakuParseDandanJSON(NSData *jsonData)
{
  if (jsonData.length == 0) return @[];
  id parsed = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil];
  NSArray *rawComments = nil;
  if ([parsed isKindOfClass:NSDictionary.class]) {
    id commentsField = ((NSDictionary *)parsed)[@"comments"];
    if ([commentsField isKindOfClass:NSArray.class]) rawComments = commentsField;
  } else if ([parsed isKindOfClass:NSArray.class]) {
    rawComments = parsed;
  }
  if (![rawComments isKindOfClass:NSArray.class]) return @[];

  NSMutableArray<OrvexDanmakuComment *> *items = [NSMutableArray arrayWithCapacity:rawComments.count];
  int64_t fallbackCid = 1;
  for (id rowObj in rawComments) {
    if (![rowObj isKindOfClass:NSDictionary.class]) continue;
    NSDictionary *row = rowObj;
    id pObj = row[@"p"];
    id mObj = row[@"m"];
    if (![pObj isKindOfClass:NSString.class] || ![mObj isKindOfClass:NSString.class]) continue;
    NSString *text = [(NSString *)mObj stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    text = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
    if (text.length == 0) continue;

    NSArray<NSString *> *parts = [(NSString *)pObj componentsSeparatedByString:@","];
    if (parts.count < 2) continue;
    double timeSec = parts[0].doubleValue;
    NSInteger rawMode = parts[1].integerValue;
    if (!std::isfinite(timeSec) || timeSec < 0 || !IsSupportedDanmakuRawMode(rawMode)) continue;

    uint32_t colorRGB = 0xFFFFFF;
    if (parts.count >= 3) {
      long long rawColor = parts[2].longLongValue;
      if (rawColor >= 0 && rawColor <= 0xFFFFFF) {
        colorRGB = (uint32_t)rawColor;
      }
    }
    int64_t cid = fallbackCid++;
    if ([row[@"cid"] isKindOfClass:NSNumber.class]) {
      int64_t parsedCid = [(NSNumber *)row[@"cid"] longLongValue];
      if (parsedCid > 0) cid = parsedCid;
    }

    OrvexDanmakuComment *item = [OrvexDanmakuComment new];
    item.timeSec = timeSec;
    item.mode = NormalizeDanmakuMode(rawMode);
    item.colorRGB = colorRGB;
    item.cid = cid;
    item.text = text.length > 200 ? [text substringToIndex:200] : text;
    [items addObject:item];
  }
  return SortCommentsByTime(items);
}

NSArray<OrvexDanmakuComment *> *OrvexDanmakuFilterComments(
    NSArray<OrvexDanmakuComment *> *comments,
    OrvexDanmakuPreferences *prefs)
{
  if (comments.count == 0 || prefs == nil || !prefs.enabled) return @[];

  NSMutableArray<NSString *> *substrings = [NSMutableArray new];
  NSMutableArray<NSRegularExpression *> *regexes = [NSMutableArray new];
  for (NSString *rule in prefs.blockRules ?: @[]) {
    NSString *trimmed = [rule stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) continue;
    NSString *pattern = nil;
    if ([trimmed hasPrefix:@"re:"]) {
      pattern = [trimmed substringFromIndex:3];
    } else if (trimmed.length >= 3 && [trimmed hasPrefix:@"/"] && [trimmed hasSuffix:@"/"]) {
      pattern = [trimmed substringWithRange:NSMakeRange(1, trimmed.length - 2)];
    }
    if (pattern != nil) {
      if (pattern.length > 0 && pattern.length <= 120) {
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                               options:NSRegularExpressionCaseInsensitive
                                                                                 error:nil];
        if (regex != nil) [regexes addObject:regex];
      }
    } else {
      [substrings addObject:trimmed];
    }
  }

  NSMutableArray<OrvexDanmakuComment *> *filtered = [NSMutableArray arrayWithCapacity:comments.count];
  for (OrvexDanmakuComment *item in comments) {
    if (item.mode == OrvexDanmakuModeScroll && !prefs.allowScroll) continue;
    if (item.mode == OrvexDanmakuModeTop && !prefs.allowTop) continue;
    if (item.mode == OrvexDanmakuModeBottom && !prefs.allowBottom) continue;

    BOOL blocked = NO;
    for (NSString *sub in substrings) {
      if ([item.text rangeOfString:sub options:NSCaseInsensitiveSearch].location != NSNotFound) {
        blocked = YES;
        break;
      }
    }
    if (!blocked && regexes.count > 0) {
      NSRange fullRange = NSMakeRange(0, item.text.length);
      for (NSRegularExpression *regex in regexes) {
        if ([regex firstMatchInString:item.text options:0 range:fullRange] != nil) {
          blocked = YES;
          break;
        }
      }
    }
    if (blocked) continue;

    if (!prefs.allowColor && item.colorRGB != 0xFFFFFF) {
      OrvexDanmakuComment *copy = [OrvexDanmakuComment new];
      copy.timeSec = item.timeSec;
      copy.mode = item.mode;
      copy.colorRGB = 0xFFFFFF;
      copy.cid = item.cid;
      copy.text = item.text;
      [filtered addObject:copy];
    } else {
      [filtered addObject:item];
    }
  }
  return filtered;
}

NSArray<NSNumber *> *OrvexDanmakuComputeDensityBuckets(
    NSArray<OrvexDanmakuComment *> *comments,
    double durationSec,
    NSInteger bucketCount)
{
  if (comments.count == 0 || !std::isfinite(durationSec) || durationSec <= 0 || bucketCount <= 0) {
    return @[];
  }
  NSInteger count = MIN(240, MAX(12, bucketCount));
  std::vector<double> raw(count, 0.0);
  double invDuration = (double)count / durationSec;
  for (OrvexDanmakuComment *item in comments) {
    if (item.timeSec < 0 || item.timeSec > durationSec) continue;
    NSInteger idx = (NSInteger)floor(item.timeSec * invDuration);
    if (idx >= count) idx = count - 1;
    if (idx < 0) idx = 0;
    raw[idx] += 1.0;
  }

  std::vector<double> compressed(count, 0.0);
  for (NSInteger i = 0; i < count; i++) {
    compressed[i] = std::log1p(raw[i]);
  }
  std::vector<double> smoothed(count, 0.0);
  double maxVal = 0.0;
  for (NSInteger i = 0; i < count; i++) {
    double prev = i > 0 ? compressed[i - 1] : compressed[i];
    double next = i + 1 < count ? compressed[i + 1] : compressed[i];
    smoothed[i] = 0.25 * prev + 0.50 * compressed[i] + 0.25 * next;
    maxVal = std::max(maxVal, smoothed[i]);
  }
  if (maxVal <= 0.0) return @[];

  NSMutableArray<NSNumber *> *result = [NSMutableArray arrayWithCapacity:count];
  for (NSInteger i = 0; i < count; i++) {
    [result addObject:@(MIN(1.0, MAX(0.0, smoothed[i] / maxVal)))];
  }
  return result;
}
