#import "OrvexLocalMediaServer.h"
#import "OrvexCastTypes.h"
#import <Network/Network.h>
#import <Security/Security.h>
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <string.h>

static const NSUInteger kOrvexStreamChunkSize = 256 * 1024;
static const NSUInteger kOrvexMaxLocalMediaConnections = 24;
static const NSTimeInterval kOrvexHeaderReadTimeoutSec = 10.0;
static const void * const kOrvexLocalMediaServerQueueKey = &kOrvexLocalMediaServerQueueKey;

@implementation OrvexLocalMediaServer {
  nw_listener_t _listener;
  dispatch_queue_t _queue;
  NSMutableSet<nw_connection_t> *_activeConnections;
  NSMutableSet<nw_connection_t> *_awaitingHeaderConnections;
  NSURL *_mediaFileURL;
  NSURL *_subtitleFileURL;
  NSData *_subtitleUTF8Data;
  uint64_t _mediaFileSize;
  NSString *_mediaFileName;
  NSString *_mediaMimeType;
  NSString *_sessionToken;
  NSString *_activeHostIPv4;
  uint16_t _activePort;
  BOOL _running;
}

- (instancetype)init
{
  if (self = [super init]) {
    _queue = dispatch_queue_create("dev.orvex.cast.httpserver", DISPATCH_QUEUE_SERIAL);
    dispatch_queue_set_specific(_queue, kOrvexLocalMediaServerQueueKey, (void *)kOrvexLocalMediaServerQueueKey, NULL);
    _activeConnections = [NSMutableSet new];
    _awaitingHeaderConnections = [NSMutableSet new];
  }
  return self;
}

- (void)dealloc
{
  _running = NO;
  nw_listener_t listener = _listener;
  _listener = nil;
  if (listener) {
    nw_listener_cancel(listener);
  }
  NSSet<nw_connection_t> *connections = [_activeConnections copy];
  [_activeConnections removeAllObjects];
  [_awaitingHeaderConnections removeAllObjects];
  for (nw_connection_t conn in connections) {
    nw_connection_cancel(conn);
  }
}

+ (nullable NSString *)activeLANIPv4Address
{
  struct ifaddrs *interfaces = NULL;
  if (getifaddrs(&interfaces) != 0 || interfaces == NULL) return nil;

  NSString *wifiIP = nil;
  NSString *fallbackIP = nil;
  for (struct ifaddrs *addr = interfaces; addr != NULL; addr = addr->ifa_next) {
    if (!addr->ifa_addr || addr->ifa_addr->sa_family != AF_INET) continue;
    unsigned int flags = addr->ifa_flags;
    if ((flags & IFF_UP) == 0 || (flags & IFF_LOOPBACK) != 0) continue;
    NSString *name = [NSString stringWithUTF8String:addr->ifa_name];
    if (!name || [name hasPrefix:@"utun"] || [name hasPrefix:@"pdp_ip"] || [name hasPrefix:@"lo"]) continue;

    char buf[INET_ADDRSTRLEN] = {0};
    const struct sockaddr_in *sin = (const struct sockaddr_in *)addr->ifa_addr;
    if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;
    NSString *ip = [NSString stringWithUTF8String:buf];
    if ([ip hasPrefix:@"127."] || [ip hasPrefix:@"169.254."]) continue;

    if ([name isEqualToString:@"en0"] || [name isEqualToString:@"en1"]) {
      wifiIP = ip;
      break;
    }
    if ([name hasPrefix:@"en"] || [name hasPrefix:@"bridge"]) {
      if (!fallbackIP) fallbackIP = ip;
    }
  }
  freeifaddrs(interfaces);
  return wifiIP ?: fallbackIP;
}

+ (NSString *)generateRandomHexToken
{
  uint8_t bytes[16] = {0};
  if (SecRandomCopyBytes(kSecRandomDefault, sizeof(bytes), bytes) != errSecSuccess) {
    arc4random_buf(bytes, sizeof(bytes));
  }
  NSMutableString *hex = [NSMutableString stringWithCapacity:32];
  for (size_t i = 0; i < sizeof(bytes); i++) {
    [hex appendFormat:@"%02x", bytes[i]];
  }
  return hex;
}

+ (nullable NSData *)loadUTF8SubtitleDataFromURL:(NSURL *)subtitleURL
{
  if (!subtitleURL) return nil;
  NSData *raw = [NSData dataWithContentsOfURL:subtitleURL options:NSDataReadingMappedIfSafe error:nil];
  if (!raw || raw.length == 0) return nil;
  NSString *text = [[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding];
  if (!text) {
    NSStringEncoding gbk = CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingGB_18030_2000);
    text = [[NSString alloc] initWithData:raw encoding:gbk];
  }
  if (!text) {
    text = [[NSString alloc] initWithData:raw encoding:NSUTF16StringEncoding];
  }
  if (!text) return raw;
  NSString *srt = OrvexConvertSubtitleTextToSRT(text, subtitleURL.pathExtension);
  if (srt.length == 0) return nil;
  return [srt dataUsingEncoding:NSUTF8StringEncoding];
}

- (BOOL)isRunning
{
  return _running;
}

- (NSString *)activeHostIPv4
{
  return _activeHostIPv4;
}

- (uint16_t)activePort
{
  return _activePort;
}

- (NSString *)sessionToken
{
  return _sessionToken;
}

- (uint64_t)mediaFileSizeBytes
{
  return _mediaFileSize;
}

- (BOOL)startWithMediaFileURL:(NSURL *)mediaURL
                  subtitleURL:(NSURL * _Nullable)subtitleURL
                     outError:(NSError * _Nullable * _Nullable)outError
{
  [self stop];

  NSString *lanIP = [OrvexLocalMediaServer activeLANIPv4Address];
  if (lanIP.length == 0) {
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexCastServer" code:101
                                  userInfo:@{NSLocalizedDescriptionKey: @"当前未连接 Wi-Fi 局域网，无法启动本地媒体服务"}];
    }
    return NO;
  }

  NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:mediaURL.path error:outError];
  if (!attrs || ![attrs[NSFileType] isEqualToString:NSFileTypeRegular]) {
    if (outError && !*outError) {
      *outError = [NSError errorWithDomain:@"OrvexCastServer" code:102
                                  userInfo:@{NSLocalizedDescriptionKey: @"视频文件不存在或无权读取"}];
    }
    return NO;
  }

  NSNumber *sizeNum = attrs[NSFileSize];
  _mediaFileSize = sizeNum ? sizeNum.unsignedLongLongValue : 0;
  _mediaFileURL = [mediaURL copy];
  _mediaFileName = mediaURL.lastPathComponent.length > 0 ? mediaURL.lastPathComponent : @"video.mp4";
  _mediaMimeType = OrvexMimeTypeForPath(_mediaFileName);
  _subtitleFileURL = [subtitleURL copy];
  _subtitleUTF8Data = [OrvexLocalMediaServer loadUTF8SubtitleDataFromURL:subtitleURL];
  _sessionToken = [OrvexLocalMediaServer generateRandomHexToken];
  _activeHostIPv4 = lanIP;

  nw_parameters_t params = nw_parameters_create_secure_tcp(
      NW_PARAMETERS_DISABLE_PROTOCOL,
      NW_PARAMETERS_DEFAULT_CONFIGURATION);
  nw_parameters_set_reuse_local_address(params, true);

  nw_listener_t listener = nw_listener_create_with_port("0", params);
  if (!listener) {
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexCastServer" code:103
                                  userInfo:@{NSLocalizedDescriptionKey: @"无法创建本地 HTTP 流媒体端口"}];
    }
    [self stop];
    return NO;
  }

  _listener = listener;
  nw_listener_set_queue(listener, _queue);

  dispatch_semaphore_t readySem = dispatch_semaphore_create(0);
  __block BOOL listenerReady = NO;
  __weak OrvexLocalMediaServer *weakSelf = self;

  nw_listener_set_state_changed_handler(listener, ^(nw_listener_state_t state, nw_error_t __unused error) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner) {
      dispatch_semaphore_signal(readySem);
      return;
    }
    if (state == nw_listener_state_ready) {
      owner->_activePort = nw_listener_get_port(listener);
      owner->_running = owner->_activePort > 0;
      listenerReady = owner->_running;
      dispatch_semaphore_signal(readySem);
    } else if (state == nw_listener_state_failed || state == nw_listener_state_cancelled) {
      owner->_running = NO;
      dispatch_semaphore_signal(readySem);
    }
  });

  nw_listener_set_new_connection_handler(listener, ^(nw_connection_t connection) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner || !owner->_running) {
      nw_connection_cancel(connection);
      return;
    }
    [owner handleNewConnection:connection];
  });

  nw_listener_start(listener);
  dispatch_semaphore_wait(readySem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)));

  if (!listenerReady || _activePort == 0) {
    [self stop];
    if (outError) {
      *outError = [NSError errorWithDomain:@"OrvexCastServer" code:104
                                  userInfo:@{NSLocalizedDescriptionKey: @"本地 HTTP 供流端口启动超时"}];
    }
    return NO;
  }
  return YES;
}

- (void)stopOnQueue
{
  _running = NO;
  nw_listener_t listener = _listener;
  _listener = nil;
  if (listener) {
    nw_listener_cancel(listener);
  }
  for (nw_connection_t conn in _activeConnections) {
    nw_connection_cancel(conn);
  }
  [_activeConnections removeAllObjects];
  [_awaitingHeaderConnections removeAllObjects];
  _mediaFileURL = nil;
  _subtitleFileURL = nil;
  _subtitleUTF8Data = nil;
  _mediaFileSize = 0;
  _activePort = 0;
  _sessionToken = nil;
}

- (void)stop
{
  if (_queue && dispatch_get_specific(kOrvexLocalMediaServerQueueKey) == NULL) {
    dispatch_sync(_queue, ^{
      [self stopOnQueue];
    });
  } else {
    [self stopOnQueue];
  }
}

- (nullable NSURL *)mediaHTTPURL
{
  if (!_running || _activeHostIPv4.length == 0 || _activePort == 0 || _sessionToken.length == 0) return nil;
  NSString *encodedName = [_mediaFileName stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet] ?: @"video.mp4";
  NSString *urlString = [NSString stringWithFormat:@"http://%@:%u/media/%@/%@",
                         _activeHostIPv4, _activePort, _sessionToken, encodedName];
  return [NSURL URLWithString:urlString];
}

- (nullable NSURL *)subtitleHTTPURL
{
  if (!_running || _activeHostIPv4.length == 0 || _activePort == 0 || _sessionToken.length == 0 || _subtitleUTF8Data.length == 0) {
    return nil;
  }
  NSString *urlString = [NSString stringWithFormat:@"http://%@:%u/sub/%@/subtitle.srt",
                         _activeHostIPv4, _activePort, _sessionToken];
  return [NSURL URLWithString:urlString];
}

- (void)handleNewConnection:(nw_connection_t)connection
{
  if (_activeConnections.count >= kOrvexMaxLocalMediaConnections) {
    nw_connection_cancel(connection);
    return;
  }
  [_activeConnections addObject:connection];
  nw_connection_set_queue(connection, _queue);
  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_set_state_changed_handler(connection, ^(nw_connection_state_t state, nw_error_t __unused error) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner) return;
    if (state == nw_connection_state_ready) {
      [owner->_awaitingHeaderConnections addObject:connection];
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kOrvexHeaderReadTimeoutSec * NSEC_PER_SEC)), owner->_queue, ^{
        OrvexLocalMediaServer *timedOwner = weakSelf;
        if (timedOwner && [timedOwner->_awaitingHeaderConnections containsObject:connection]) {
          [timedOwner closeConnection:connection];
        }
      });
      [owner receiveHTTPRequestOnConnection:connection buffer:[NSMutableData new]];
    } else if (state == nw_connection_state_failed || state == nw_connection_state_cancelled) {
      [owner->_awaitingHeaderConnections removeObject:connection];
      [owner->_activeConnections removeObject:connection];
    }
  });
  nw_connection_start(connection);
}

- (void)receiveHTTPRequestOnConnection:(nw_connection_t)connection buffer:(NSMutableData *)buffer
{
  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_receive(connection, 1, 16384, ^(dispatch_data_t content, nw_content_context_t __unused context, bool is_complete, nw_error_t error) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner || error) {
      [owner closeConnection:connection];
      return;
    }
    if (content) {
      const void *bytes = NULL;
      size_t len = 0;
      dispatch_data_t mapped = dispatch_data_create_map(content, &bytes, &len);
      (void)mapped;
      if (bytes && len > 0) [buffer appendBytes:bytes length:len];
    }
    NSData *delimiter = [@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSRange headerEnd = [buffer rangeOfData:delimiter options:0 range:NSMakeRange(0, buffer.length)];
    if (headerEnd.location != NSNotFound) {
      NSData *headerData = [buffer subdataWithRange:NSMakeRange(0, headerEnd.location)];
      [owner processHTTPHeaderData:headerData onConnection:connection];
      return;
    }
    if (is_complete || buffer.length > 32768) {
      [owner sendSimpleStatus:400 statusText:@"Bad Request" extraHeaders:nil onConnection:connection];
      return;
    }
    [owner receiveHTTPRequestOnConnection:connection buffer:buffer];
  });
}

- (void)closeConnection:(nw_connection_t)connection
{
  if (!connection) return;
  [_awaitingHeaderConnections removeObject:connection];
  [_activeConnections removeObject:connection];
  nw_connection_cancel(connection);
}

- (void)sendSimpleStatus:(NSInteger)statusCode
              statusText:(NSString *)statusText
            extraHeaders:(NSDictionary<NSString *, NSString *> * _Nullable)extraHeaders
            onConnection:(nw_connection_t)connection
{
  NSMutableString *resp = [NSMutableString stringWithFormat:@"HTTP/1.1 %ld %@\r\nConnection: close\r\nContent-Length: 0\r\n", (long)statusCode, statusText];
  [extraHeaders enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL * __unused stop) {
    [resp appendFormat:@"%@: %@\r\n", k, v];
  }];
  [resp appendString:@"\r\n"];
  NSData *data = [resp dataUsingEncoding:NSUTF8StringEncoding];
  dispatch_data_t dd = dispatch_data_create(data.bytes, data.length, _queue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_send(connection, dd, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t __unused err) {
    OrvexLocalMediaServer *owner = weakSelf;
    [owner closeConnection:connection];
  });
}

- (void)processHTTPHeaderData:(NSData *)headerData onConnection:(nw_connection_t)connection
{
  [_awaitingHeaderConnections removeObject:connection];
  NSString *raw = [[NSString alloc] initWithData:headerData encoding:NSUTF8StringEncoding];
  if (!raw) {
    [self sendSimpleStatus:400 statusText:@"Bad Request" extraHeaders:nil onConnection:connection];
    return;
  }
  NSArray<NSString *> *lines = [raw componentsSeparatedByString:@"\r\n"];
  if (lines.count == 0) {
    [self sendSimpleStatus:400 statusText:@"Bad Request" extraHeaders:nil onConnection:connection];
    return;
  }
  NSArray<NSString *> *reqParts = [lines[0] componentsSeparatedByString:@" "];
  if (reqParts.count < 2) {
    [self sendSimpleStatus:400 statusText:@"Bad Request" extraHeaders:nil onConnection:connection];
    return;
  }
  NSString *method = reqParts[0].uppercaseString;
  NSString *target = reqParts[1];
  if (![method isEqualToString:@"GET"] && ![method isEqualToString:@"HEAD"]) {
    [self sendSimpleStatus:405 statusText:@"Method Not Allowed" extraHeaders:nil onConnection:connection];
    return;
  }
  NSRange qMark = [target rangeOfString:@"?"];
  NSString *rawPath = qMark.location != NSNotFound ? [target substringToIndex:qMark.location] : target;
  if ([rawPath containsString:@".."] || [rawPath.lowercaseString containsString:@"%2e"]) {
    [self sendSimpleStatus:403 statusText:@"Forbidden" extraHeaders:nil onConnection:connection];
    return;
  }

  NSMutableDictionary<NSString *, NSString *> *headers = [NSMutableDictionary new];
  for (NSUInteger i = 1; i < lines.count; i++) {
    NSRange colon = [lines[i] rangeOfString:@":"];
    if (colon.location == NSNotFound) continue;
    NSString *key = [[lines[i] substringToIndex:colon.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    NSString *val = [[lines[i] substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    headers[key] = val;
  }

  NSString *mediaPrefix = [NSString stringWithFormat:@"/media/%@/", _sessionToken ?: @""];
  NSString *subPath = [NSString stringWithFormat:@"/sub/%@/subtitle.srt", _sessionToken ?: @""];

  BOOL headOnly = [method isEqualToString:@"HEAD"];
  if (_sessionToken.length > 0 && [rawPath hasPrefix:mediaPrefix]) {
    [self serveMediaWithRangeHeader:headers[@"range"] headOnly:headOnly onConnection:connection];
  } else if (_sessionToken.length > 0 && [rawPath isEqualToString:subPath] && _subtitleUTF8Data.length > 0) {
    [self serveSubtitleHeadOnly:headOnly onConnection:connection];
  } else {
    [self sendSimpleStatus:403 statusText:@"Forbidden" extraHeaders:nil onConnection:connection];
  }
}

- (void)serveSubtitleHeadOnly:(BOOL)headOnly onConnection:(nw_connection_t)connection
{
  uint64_t total = _subtitleUTF8Data.length;
  NSString *resp = [NSString stringWithFormat:
                    @"HTTP/1.1 200 OK\r\n"
                     "Content-Type: text/srt; charset=utf-8\r\n"
                     "Content-Length: %llu\r\n"
                     "Accept-Ranges: none\r\n"
                     "transferMode.dlna.org: Background\r\n"
                     "Access-Control-Allow-Origin: *\r\n"
                     "Connection: close\r\n\r\n", total];
  NSData *headerData = [resp dataUsingEncoding:NSUTF8StringEncoding];
  NSMutableData *payload = [headerData mutableCopy];
  if (!headOnly && _subtitleUTF8Data.length > 0) {
    [payload appendData:_subtitleUTF8Data];
  }
  dispatch_data_t dd = dispatch_data_create(payload.bytes, payload.length, _queue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_send(connection, dd, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t __unused err) {
    OrvexLocalMediaServer *owner = weakSelf;
    [owner closeConnection:connection];
  });
}

- (void)serveMediaWithRangeHeader:(NSString * _Nullable)rangeHeader
                         headOnly:(BOOL)headOnly
                     onConnection:(nw_connection_t)connection
{
  if (!_running || !_mediaFileURL) {
    [self sendSimpleStatus:404 statusText:@"Not Found" extraHeaders:nil onConnection:connection];
    return;
  }

  uint64_t totalSize = _mediaFileSize;
  OrvexHTTPByteRange range = {0, totalSize > 0 ? totalSize - 1 : 0, NO};
  BOOL unsatisfiable = NO;
  BOOL isPartial = OrvexParseHTTPByteRange(rangeHeader, totalSize, &range, &unsatisfiable);
  if (unsatisfiable) {
    [self sendSimpleStatus:416
                statusText:@"Range Not Satisfiable"
              extraHeaders:@{@"Content-Range": [NSString stringWithFormat:@"bytes */%llu", totalSize]}
              onConnection:connection];
    return;
  }

  uint64_t start = isPartial ? range.start : 0;
  uint64_t end = isPartial ? range.end : (totalSize > 0 ? totalSize - 1 : 0);
  uint64_t contentLength = totalSize == 0 ? 0 : (end - start + 1);

  NSMutableString *resp = [NSMutableString new];
  if (isPartial) {
    [resp appendString:@"HTTP/1.1 206 Partial Content\r\n"];
    [resp appendFormat:@"Content-Range: bytes %llu-%llu/%llu\r\n", start, end, totalSize];
  } else {
    [resp appendString:@"HTTP/1.1 200 OK\r\n"];
  }
  [resp appendFormat:@"Content-Type: %@\r\n", _mediaMimeType ?: @"video/mp4"];
  [resp appendFormat:@"Content-Length: %llu\r\n", contentLength];
  [resp appendString:@"Accept-Ranges: bytes\r\n"];
  [resp appendString:@"transferMode.dlna.org: Streaming\r\n"];
  [resp appendString:@"contentFeatures.dlna.org: DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000\r\n"];
  NSURL *subURL = [self subtitleHTTPURL];
  if (subURL != nil) {
    [resp appendFormat:@"CaptionInfo.sec: %@\r\n", subURL.absoluteString];
  }
  [resp appendString:@"Connection: close\r\n\r\n"];

  NSData *headerData = [resp dataUsingEncoding:NSUTF8StringEncoding];
  dispatch_data_t ddHeader = dispatch_data_create(headerData.bytes, headerData.length, _queue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);

  if (headOnly || contentLength == 0) {
    __weak OrvexLocalMediaServer *weakSelf = self;
    nw_connection_send(connection, ddHeader, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, true, ^(nw_error_t __unused err) {
      OrvexLocalMediaServer *owner = weakSelf;
      [owner closeConnection:connection];
    });
    return;
  }

  NSError *openErr = nil;
  NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:_mediaFileURL error:&openErr];
  if (!handle || ![handle seekToOffset:start error:&openErr]) {
    if (handle) [handle closeFile];
    [self sendSimpleStatus:500 statusText:@"Internal Server Error" extraHeaders:nil onConnection:connection];
    return;
  }

  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_send(connection, ddHeader, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, true, ^(nw_error_t err) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner || err || !owner->_running) {
      [handle closeFile];
      [owner closeConnection:connection];
      return;
    }
    [owner streamFileHandle:handle remaining:contentLength onConnection:connection];
  });
}

- (void)streamFileHandle:(NSFileHandle *)handle
               remaining:(uint64_t)remaining
            onConnection:(nw_connection_t)connection
{
  if (!_running || remaining == 0) {
    [handle closeFile];
    [self closeConnection:connection];
    return;
  }

  NSUInteger toRead = (NSUInteger)MIN((uint64_t)kOrvexStreamChunkSize, remaining);
  NSError *readErr = nil;
  NSData *chunk = [handle readDataUpToLength:toRead error:&readErr];
  if (readErr || !chunk || chunk.length == 0) {
    [handle closeFile];
    [self closeConnection:connection];
    return;
  }

  uint64_t nextRemaining = remaining - chunk.length;
  bool isFinal = nextRemaining == 0;
  nw_content_context_t ctx = isFinal ? NW_CONNECTION_FINAL_MESSAGE_CONTEXT : NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT;
  dispatch_data_t dd = dispatch_data_create(chunk.bytes, chunk.length, _queue, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
  __weak OrvexLocalMediaServer *weakSelf = self;
  nw_connection_send(connection, dd, ctx, true, ^(nw_error_t err) {
    OrvexLocalMediaServer *owner = weakSelf;
    if (!owner || err || !owner->_running || isFinal) {
      [handle closeFile];
      [owner closeConnection:connection];
      return;
    }
    [owner streamFileHandle:handle remaining:nextRemaining onConnection:connection];
  });
}

@end
