#import "OrvexCastTypes.h"
#include <algorithm>
#include <cmath>

NSNotificationName const OrvexDLNACastStateDidChangeNotification = @"OrvexDLNACastStateDidChangeNotification";
NSString *const OrvexDLNARecentDevicesDefaultsKey = @"orvex.dlna.recentDevices.v1";

NSString *OrvexDLNACastStateString(OrvexDLNACastState state)
{
  switch (state) {
    case OrvexDLNACastStateDiscovering: return @"discovering";
    case OrvexDLNACastStateConnecting: return @"connecting";
    case OrvexDLNACastStatePlaying: return @"playing";
    case OrvexDLNACastStatePaused: return @"paused";
    case OrvexDLNACastStateBuffering: return @"buffering";
    case OrvexDLNACastStateError: return @"error";
    case OrvexDLNACastStateDisconnected: return @"disconnected";
    case OrvexDLNACastStateIdle:
    default: return @"idle";
  }
}

@implementation OrvexDLNADevice

- (id)copyWithZone:(NSZone *)zone
{
  OrvexDLNADevice *copy = [[[self class] allocWithZone:zone] init];
  copy.udn = _udn;
  copy.friendlyName = _friendlyName;
  copy.manufacturer = _manufacturer;
  copy.modelName = _modelName;
  copy.host = _host;
  copy.port = _port;
  copy.locationURL = _locationURL;
  copy.avTransportControlURL = _avTransportControlURL;
  copy.renderingControlURL = _renderingControlURL;
  copy.isCached = _isCached;
  copy.lastSeenMs = _lastSeenMs;
  return copy;
}

- (NSString *)identifierKey
{
  NSString *trimmedUdn = [_udn stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmedUdn.length > 0) return trimmedUdn.lowercaseString;
  return (_locationURL ?: @"").lowercaseString;
}

- (NSDictionary<NSString *, id> *)toDictionary
{
  return @{
    @"udn": _udn ?: @"",
    @"friendlyName": _friendlyName ?: @"DLNA 设备",
    @"manufacturer": _manufacturer ?: @"",
    @"modelName": _modelName ?: @"",
    @"host": _host ?: @"",
    @"port": @(_port),
    @"locationURL": _locationURL ?: @"",
    @"avTransportControlURL": _avTransportControlURL ?: @"",
    @"renderingControlURL": _renderingControlURL ?: @"",
    @"isCached": @(_isCached),
    @"lastSeenMs": @(_lastSeenMs),
  };
}

+ (nullable instancetype)fromDictionary:(NSDictionary<NSString *, id> *)dict
{
  if (![dict isKindOfClass:NSDictionary.class]) return nil;
  NSString *locationURL = [dict[@"locationURL"] isKindOfClass:NSString.class] ? dict[@"locationURL"] : @"";
  NSString *avControl = [dict[@"avTransportControlURL"] isKindOfClass:NSString.class] ? dict[@"avTransportControlURL"] : @"";
  if (locationURL.length == 0 || avControl.length == 0) return nil;
  OrvexDLNADevice *device = [OrvexDLNADevice new];
  device.udn = [dict[@"udn"] isKindOfClass:NSString.class] ? dict[@"udn"] : @"";
  device.friendlyName = [dict[@"friendlyName"] isKindOfClass:NSString.class] ? dict[@"friendlyName"] : @"DLNA 设备";
  device.manufacturer = [dict[@"manufacturer"] isKindOfClass:NSString.class] ? dict[@"manufacturer"] : @"";
  device.modelName = [dict[@"modelName"] isKindOfClass:NSString.class] ? dict[@"modelName"] : @"";
  device.host = [dict[@"host"] isKindOfClass:NSString.class] ? dict[@"host"] : @"";
  device.port = [dict[@"port"] isKindOfClass:NSNumber.class] ? [dict[@"port"] integerValue] : 0;
  device.locationURL = locationURL;
  device.avTransportControlURL = avControl;
  NSString *rc = [dict[@"renderingControlURL"] isKindOfClass:NSString.class] ? dict[@"renderingControlURL"] : nil;
  device.renderingControlURL = rc.length > 0 ? rc : nil;
  device.isCached = YES;
  device.lastSeenMs = [dict[@"lastSeenMs"] isKindOfClass:NSNumber.class] ? [dict[@"lastSeenMs"] longLongValue] : 0;
  return device;
}

@end

@implementation OrvexDLNAPositionInfo
@end

BOOL OrvexParseHTTPByteRange(NSString * _Nullable rangeHeader,
                             uint64_t fileSize,
                             OrvexHTTPByteRange *outRange,
                             BOOL *outUnsatisfiable)
{
  if (outUnsatisfiable) *outUnsatisfiable = NO;
  if (!rangeHeader || rangeHeader.length == 0) return NO;

  NSString *trimmed = [rangeHeader stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  NSRange eqRange = [trimmed rangeOfString:@"="];
  if (eqRange.location == NSNotFound) return NO;
  NSString *unit = [[trimmed substringToIndex:eqRange.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
  if (![unit isEqualToString:@"bytes"]) return NO;

  if (fileSize == 0) {
    if (outUnsatisfiable) *outUnsatisfiable = YES;
    return NO;
  }

  NSString *spec = [[trimmed substringFromIndex:eqRange.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
  NSRange comma = [spec rangeOfString:@","];
  if (comma.location != NSNotFound) {
    spec = [[spec substringToIndex:comma.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
  }
  NSRange dash = [spec rangeOfString:@"-"];
  if (dash.location == NSNotFound) {
    if (outUnsatisfiable) *outUnsatisfiable = YES;
    return NO;
  }

  NSString *startPart = [[spec substringToIndex:dash.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
  NSString *endPart = [[spec substringFromIndex:dash.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];

  uint64_t start = 0;
  uint64_t end = fileSize - 1;

  if (startPart.length == 0) {
    if (endPart.length == 0) {
      if (outUnsatisfiable) *outUnsatisfiable = YES;
      return NO;
    }
    unsigned long long suffixLen = 0;
    NSScanner *scanner = [NSScanner scannerWithString:endPart];
    if (![scanner scanUnsignedLongLong:&suffixLen] || !scanner.isAtEnd || suffixLen == 0) {
      if (outUnsatisfiable) *outUnsatisfiable = YES;
      return NO;
    }
    start = suffixLen >= fileSize ? 0 : (fileSize - (uint64_t)suffixLen);
    end = fileSize - 1;
  } else {
    unsigned long long parsedStart = 0;
    NSScanner *startScanner = [NSScanner scannerWithString:startPart];
    if (![startScanner scanUnsignedLongLong:&parsedStart] || !startScanner.isAtEnd) {
      if (outUnsatisfiable) *outUnsatisfiable = YES;
      return NO;
    }
    if (parsedStart >= fileSize) {
      if (outUnsatisfiable) *outUnsatisfiable = YES;
      return NO;
    }
    start = (uint64_t)parsedStart;
    if (endPart.length > 0) {
      unsigned long long parsedEnd = 0;
      NSScanner *endScanner = [NSScanner scannerWithString:endPart];
      if (![endScanner scanUnsignedLongLong:&parsedEnd] || !endScanner.isAtEnd || parsedEnd < start) {
        if (outUnsatisfiable) *outUnsatisfiable = YES;
        return NO;
      }
      end = MIN(fileSize - 1, (uint64_t)parsedEnd);
    }
  }

  if (outRange) {
    outRange->start = start;
    outRange->end = end;
    outRange->valid = YES;
  }
  return YES;
}

NSString *OrvexEscapeXML(NSString * _Nullable text)
{
  if (!text || text.length == 0) return @"";
  NSMutableString *escaped = [text mutableCopy];
  [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:NSMakeRange(0, escaped.length)];
  [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:NSMakeRange(0, escaped.length)];
  [escaped replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:NSMakeRange(0, escaped.length)];
  [escaped replaceOccurrencesOfString:@"\"" withString:@"&quot;" options:0 range:NSMakeRange(0, escaped.length)];
  [escaped replaceOccurrencesOfString:@"'" withString:@"&apos;" options:0 range:NSMakeRange(0, escaped.length)];
  return escaped;
}

NSString *OrvexFormatDLNATimeSeconds(double seconds)
{
  double safe = std::isfinite(seconds) && seconds > 0 ? seconds : 0.0;
  long long total = llround(floor(safe));
  long long hrs = total / 3600;
  long long mins = (total % 3600) / 60;
  long long secs = total % 60;
  return [NSString stringWithFormat:@"%02lld:%02lld:%02lld", hrs, mins, secs];
}

double OrvexParseDLNATimeString(NSString * _Nullable timeString)
{
  if (!timeString || timeString.length == 0) return 0.0;
  NSString *trimmed = [timeString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if ([trimmed isEqualToString:@"NOT_IMPLEMENTED"] || [trimmed isEqualToString:@"UNKNOWN"]) return 0.0;
  NSArray<NSString *> *parts = [trimmed componentsSeparatedByString:@":"];
  if (parts.count == 3) {
    double h = [parts[0] doubleValue];
    double m = [parts[1] doubleValue];
    double s = [parts[2] doubleValue];
    if (std::isfinite(h) && std::isfinite(m) && std::isfinite(s)) {
      return MAX(0.0, h * 3600.0 + m * 60.0 + s);
    }
  } else if (parts.count == 2) {
    double m = [parts[0] doubleValue];
    double s = [parts[1] doubleValue];
    if (std::isfinite(m) && std::isfinite(s)) {
      return MAX(0.0, m * 60.0 + s);
    }
  }
  return 0.0;
}

NSString *OrvexMimeTypeForPath(NSString * _Nullable path)
{
  NSString *ext = (path ?: @"").pathExtension.lowercaseString;
  if ([ext isEqualToString:@"mkv"]) return @"video/x-matroska";
  if ([ext isEqualToString:@"mp4"] || [ext isEqualToString:@"m4v"]) return @"video/mp4";
  if ([ext isEqualToString:@"mov"]) return @"video/quicktime";
  if ([ext isEqualToString:@"ts"] || [ext isEqualToString:@"m2ts"]) return @"video/mp2t";
  if ([ext isEqualToString:@"avi"]) return @"video/x-msvideo";
  if ([ext isEqualToString:@"webm"]) return @"video/webm";
  if ([ext isEqualToString:@"flv"]) return @"video/x-flv";
  return @"video/mp4";
}

NSString *OrvexBuildDIDLLiteMetadata(NSString *mediaURL,
                                      NSString *title,
                                      NSString *mimeType,
                                      uint64_t fileSize,
                                      NSString * _Nullable subtitleURL)
{
  NSString *safeURL = OrvexEscapeXML(mediaURL);
  NSString *safeTitle = OrvexEscapeXML(title.length > 0 ? title : @"Orvex Video");
  NSString *safeMime = OrvexEscapeXML(mimeType.length > 0 ? mimeType : @"video/mp4");
  NSString *sizeAttr = fileSize > 0 ? [NSString stringWithFormat:@" size=\"%llu\"", fileSize] : @"";
  NSMutableString *extras = [NSMutableString new];
  if (subtitleURL.length > 0) {
    NSString *safeSub = OrvexEscapeXML(subtitleURL);
    [extras appendFormat:@"<res protocolInfo=\"http-get:*:text/srt:*\">%@</res>", safeSub];
    [extras appendFormat:@"<sec:CaptionInfoEx sec:type=\"srt\">%@</sec:CaptionInfoEx>", safeSub];
  }
  NSString *pvAttr = subtitleURL.length > 0
      ? [NSString stringWithFormat:@" xmlns:pv=\"http://www.pv.com/pvns/\" pv:subtitleFileUri=\"%@\" pv:subtitleFileType=\"srt\"",
         OrvexEscapeXML(subtitleURL)]
      : @"";
  return [NSString stringWithFormat:
          @"<DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" "
           "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" "
           "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\" "
           "xmlns:sec=\"http://www.sec.co.kr/\">"
           "<item id=\"0\" parentID=\"-1\" restricted=\"1\">"
           "<dc:title>%@</dc:title>"
           "<upnp:class>object.item.videoItem</upnp:class>"
           "<res protocolInfo=\"http-get:*:%@:DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000\"%@%@>%@</res>"
           "%@"
           "</item></DIDL-Lite>",
          safeTitle, safeMime, sizeAttr, pvAttr, safeURL, extras];
}

NSArray<NSURL *> *OrvexCandidateDescriptionURLsForManualInput(NSString * _Nullable rawInput)
{
  NSString *trimmed = [rawInput stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length == 0) return @[];

  if ([trimmed.lowercaseString hasPrefix:@"http://"] || [trimmed.lowercaseString hasPrefix:@"https://"]) {
    NSURL *url = [NSURL URLWithString:trimmed];
    if (!url || !url.host) return @[];
    if (url.path.length > 1) return @[url];
    NSString *host = url.host;
    NSInteger explicitPort = url.port ? url.port.integerValue : 0;
    if (explicitPort > 0) {
      NSArray<NSString *> *paths = @[@"/description.xml", @"/dmr.xml", @"/rootDesc.xml", @"/DeviceDescription.xml", @"/upnp/desc.xml", @"/dlna/device.xml"];
      NSMutableArray<NSURL *> *list = [NSMutableArray new];
      for (NSString *p in paths) {
        NSURL *candidate = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%ld%@", host, (long)explicitPort, p]];
        if (candidate) [list addObject:candidate];
      }
      return list;
    }
    trimmed = host;
  }

  NSString *host = trimmed;
  NSInteger singlePort = 0;
  NSArray<NSString *> *colonParts = [trimmed componentsSeparatedByString:@":"];
  if (colonParts.count == 2) {
    host = colonParts[0];
    singlePort = [colonParts[1] integerValue];
  }
  NSRegularExpression *ipRegex = [NSRegularExpression regularExpressionWithPattern:@"^((25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)$"
                                                                           options:0 error:nil];
  BOOL isIP = [ipRegex numberOfMatchesInString:host options:0 range:NSMakeRange(0, host.length)] == 1;
  BOOL isLocalHostName = [host.lowercaseString hasSuffix:@".local"] && host.length > 6;
  if (!isIP && !isLocalHostName) return @[];

  NSArray<NSNumber *> *ports = singlePort > 0
      ? @[@(singlePort)]
      : @[@49152, @49153, @49154, @1900, @8200, @8008, @38520, @52235, @60606, @1400, @49999, @9999];
  NSArray<NSString *> *paths = @[@"/description.xml", @"/dmr.xml", @"/rootDesc.xml", @"/DeviceDescription.xml", @"/upnp/desc.xml", @"/dlna/device.xml", @"/MediaRenderer/desc.xml"];

  NSMutableArray<NSURL *> *candidates = [NSMutableArray new];
  for (NSNumber *portNum in ports) {
    for (NSString *path in paths) {
      NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%ld%@", host, (long)portNum.integerValue, path]];
      if (u) [candidates addObject:u];
    }
  }
  return candidates;
}

@implementation OrvexDLNARecentDevicesStore

+ (NSArray<OrvexDLNADevice *> *)loadRecentDevices
{
  NSArray *rawList = [NSUserDefaults.standardUserDefaults arrayForKey:OrvexDLNARecentDevicesDefaultsKey];
  if (![rawList isKindOfClass:NSArray.class]) return @[];
  NSMutableArray<OrvexDLNADevice *> *devices = [NSMutableArray new];
  for (id item in rawList) {
    if (![item isKindOfClass:NSDictionary.class]) continue;
    OrvexDLNADevice *device = [OrvexDLNADevice fromDictionary:item];
    if (device) [devices addObject:device];
  }
  return devices;
}

+ (void)saveOrPromoteDevice:(OrvexDLNADevice *)device
{
  if (!device || device.locationURL.length == 0 || device.avTransportControlURL.length == 0) return;
  NSMutableArray<OrvexDLNADevice *> *list = [[self loadRecentDevices] mutableCopy];
  NSString *targetKey = [device identifierKey];
  for (NSInteger i = (NSInteger)list.count - 1; i >= 0; i--) {
    if ([[list[(NSUInteger)i] identifierKey] isEqualToString:targetKey]) {
      [list removeObjectAtIndex:(NSUInteger)i];
    }
  }
  OrvexDLNADevice *stored = [device copy];
  stored.isCached = YES;
  stored.lastSeenMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
  [list insertObject:stored atIndex:0];
  while (list.count > 12) {
    [list removeLastObject];
  }
  NSMutableArray<NSDictionary *> *serialized = [NSMutableArray arrayWithCapacity:list.count];
  for (OrvexDLNADevice *d in list) {
    [serialized addObject:[d toDictionary]];
  }
  [NSUserDefaults.standardUserDefaults setObject:serialized forKey:OrvexDLNARecentDevicesDefaultsKey];
}

+ (void)clearAll
{
  [NSUserDefaults.standardUserDefaults removeObjectForKey:OrvexDLNARecentDevicesDefaultsKey];
}

@end
