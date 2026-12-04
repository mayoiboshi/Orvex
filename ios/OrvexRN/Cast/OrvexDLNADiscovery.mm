#import "OrvexDLNADiscovery.h"
#import "OrvexDLNAClient.h"
#import "OrvexLocalMediaServer.h"
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

@implementation OrvexDLNAUnicastDiscovery {
  dispatch_queue_t _queue;
  int _udpSocket;
  dispatch_source_t _readSource;
  NSMutableSet<NSString *> *_seenLocations;
  BOOL _active;
  NSUInteger _scanToken;
}

- (NSString *)strategyIdentifier
{
  return @"unicast";
}

- (instancetype)init
{
  if (self = [super init]) {
    _queue = dispatch_queue_create("dev.orvex.cast.unicastDiscovery", DISPATCH_QUEUE_SERIAL);
    _udpSocket = -1;
    _seenLocations = [NSMutableSet new];
  }
  return self;
}

- (void)dealloc
{
  _scanToken += 1;
  _active = NO;
  dispatch_source_t source = _readSource;
  _readSource = nil;
  if (source) {
    dispatch_source_cancel(source);
  } else if (_udpSocket >= 0) {
    close(_udpSocket);
    _udpSocket = -1;
  }
}

+ (nullable NSString *)extractLocationHeaderFromSSDPResponse:(NSString *)packet
{
  NSArray<NSString *> *lines = [packet componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
  for (NSString *line in lines) {
    NSRange colon = [line rangeOfString:@":"];
    if (colon.location == NSNotFound) continue;
    NSString *headerName = [[line substringToIndex:colon.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    if ([headerName isEqualToString:@"location"]) {
      NSString *val = [[line substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
      if (val.length > 0) return val;
    }
  }
  return nil;
}

- (void)startDiscoveryWithHandler:(void (^)(OrvexDLNADevice *device))onDevice
                     errorHandler:(void (^ _Nullable)(NSString *errorMessage))onError
{
  [self stopDiscovery];

  NSString *lanIP = [OrvexLocalMediaServer activeLANIPv4Address];
  if (lanIP.length == 0) {
    if (onError) onError(@"当前未连接 Wi-Fi 局域网，无法搜索 DLNA 设备");
    return;
  }

  dispatch_async(_queue, ^{
    self->_active = YES;
    self->_scanToken += 1;
    NSUInteger token = self->_scanToken;
    [self->_seenLocations removeAllObjects];

    // 1. Immediately probe cached recent devices via direct HTTP description GET.
    NSArray<OrvexDLNADevice *> *recent = [OrvexDLNARecentDevicesStore loadRecentDevices];
    for (OrvexDLNADevice *cached in recent) {
      NSURL *loc = [NSURL URLWithString:cached.locationURL];
      if (!loc) continue;
      [self->_seenLocations addObject:cached.locationURL.lowercaseString];
      [[OrvexDLNAClient sharedClient] fetchDeviceDescriptionAtURL:loc completion:^(OrvexDLNADevice *resolved, NSString * __unused err) {
        if (!resolved || !self->_active || self->_scanToken != token) return;
        resolved.isCached = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
          if (onDevice) onDevice(resolved);
        });
      }];
    }

    // 2. Open non-blocking UDP socket for unicast /24 subnet M-SEARCH (no multicast entitlement required).
    int fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (fd < 0) {
      if (onError) {
        dispatch_async(dispatch_get_main_queue(), ^{
          onError(@"无法创建局域网探测通道");
        });
      }
      return;
    }
    int flags = fcntl(fd, F_GETFL, 0);
    if (flags >= 0) fcntl(fd, F_SETFL, flags | O_NONBLOCK);

    struct sockaddr_in bindAddr;
    memset(&bindAddr, 0, sizeof(bindAddr));
    bindAddr.sin_family = AF_INET;
    bindAddr.sin_port = htons(0);
    bindAddr.sin_addr.s_addr = htonl(INADDR_ANY);
    if (bind(fd, (const struct sockaddr *)&bindAddr, sizeof(bindAddr)) < 0) {
      close(fd);
      if (onError) {
        dispatch_async(dispatch_get_main_queue(), ^{
          onError(@"无法绑定局域网接收端口");
        });
      }
      return;
    }

    self->_udpSocket = fd;
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)fd, 0, self->_queue);
    self->_readSource = source;
    __weak OrvexDLNAUnicastDiscovery *weakSelf = self;

    dispatch_source_set_event_handler(source, ^{
      OrvexDLNAUnicastDiscovery *owner = weakSelf;
      if (!owner || !owner->_active || owner->_scanToken != token || owner->_udpSocket < 0) return;
      char buf[4096];
      struct sockaddr_in srcAddr;
      socklen_t addrLen = sizeof(srcAddr);
      while (true) {
        ssize_t n = recvfrom(owner->_udpSocket, buf, sizeof(buf) - 1, 0, (struct sockaddr *)&srcAddr, &addrLen);
        if (n <= 0) break;
        buf[n] = '\0';
        NSString *pkt = [[NSString alloc] initWithBytes:buf length:(NSUInteger)n encoding:NSUTF8StringEncoding];
        if (!pkt) continue;
        NSString *location = [OrvexDLNAUnicastDiscovery extractLocationHeaderFromSSDPResponse:pkt];
        if (!location || location.length == 0) continue;
        NSString *key = location.lowercaseString;
        if ([owner->_seenLocations containsObject:key]) continue;
        [owner->_seenLocations addObject:key];
        NSURL *locURL = [NSURL URLWithString:location];
        if (!locURL) continue;
        [[OrvexDLNAClient sharedClient] fetchDeviceDescriptionAtURL:locURL completion:^(OrvexDLNADevice *device, NSString * __unused err) {
          OrvexDLNAUnicastDiscovery *inner = weakSelf;
          if (!inner || !inner->_active || inner->_scanToken != token || !device) return;
          dispatch_async(dispatch_get_main_queue(), ^{
            if (onDevice) onDevice(device);
          });
        }];
      }
    });

    dispatch_source_set_cancel_handler(source, ^{
      close(fd);
    });
    dispatch_resume(source);

    // 3. Concurrently probe /24 hosts at port 1900 via unicast M-SEARCH.
    NSArray<NSString *> *octets = [lanIP componentsSeparatedByString:@"."];
    if (octets.count == 4) {
      NSString *prefix = [NSString stringWithFormat:@"%@.%@.%@", octets[0], octets[1], octets[2]];
      NSInteger selfLastOctet = octets[3].integerValue;
      dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<NSString *> *targets = @[
          @"urn:schemas-upnp-org:device:MediaRenderer:1",
          @"urn:schemas-upnp-org:service:AVTransport:1",
        ];
        BOOL reportedPermissionError = NO;
        for (NSInteger hostIdx = 1; hostIdx <= 254; hostIdx++) {
          OrvexDLNAUnicastDiscovery *owner = weakSelf;
          if (!owner || !owner->_active || owner->_scanToken != token) return;
          if (hostIdx == selfLastOctet) continue;
          NSString *targetIP = [NSString stringWithFormat:@"%@.%ld", prefix, (long)hostIdx];
          struct sockaddr_in dst;
          memset(&dst, 0, sizeof(dst));
          dst.sin_family = AF_INET;
          dst.sin_port = htons(1900);
          inet_pton(AF_INET, targetIP.UTF8String, &dst.sin_addr);

          for (NSString *st in targets) {
            NSString *payload = [NSString stringWithFormat:
                                 @"M-SEARCH * HTTP/1.1\r\n"
                                  "HOST: %@:1900\r\n"
                                  "MAN: \"ssdp:discover\"\r\n"
                                  "MX: 2\r\n"
                                  "ST: %@\r\n\r\n",
                                 targetIP, st];
            NSData *data = [payload dataUsingEncoding:NSUTF8StringEncoding];
            __block ssize_t sent = 0;
            __block int savedErrno = 0;
            __block BOOL socketClosed = NO;
            dispatch_sync(owner->_queue, ^{
              if (!owner->_active || owner->_scanToken != token || owner->_udpSocket < 0) {
                socketClosed = YES;
                return;
              }
              sent = sendto(owner->_udpSocket, data.bytes, data.length, 0, (const struct sockaddr *)&dst, sizeof(dst));
              if (sent < 0) savedErrno = errno;
            });
            if (socketClosed) return;
            if (sent < 0 && (savedErrno == EPERM || savedErrno == EACCES) && !reportedPermissionError) {
              reportedPermissionError = YES;
              if (onError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                  onError(@"本地网络权限未开启，请在系统「设置 → Orvex → 本地网络」中允许访问，或检查路由器隔离");
                });
              }
              return;
            }
          }
          if (hostIdx % 16 == 0) {
            usleep(1200);
          }
        }
      });
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.5 * NSEC_PER_SEC)), self->_queue, ^{
      OrvexDLNAUnicastDiscovery *owner = weakSelf;
      if (owner && owner->_scanToken == token) {
        [owner teardownSocketOnQueue];
      }
    });
  });
}

- (void)teardownSocketOnQueue
{
  _active = NO;
  if (_readSource) {
    dispatch_source_cancel(_readSource);
    _readSource = nil;
  } else if (_udpSocket >= 0) {
    close(_udpSocket);
  }
  _udpSocket = -1;
}

- (void)stopDiscovery
{
  _scanToken += 1;
  _active = NO;
  dispatch_queue_t q = _queue;
  if (!q) return;
  __weak OrvexDLNAUnicastDiscovery *weakSelf = self;
  dispatch_async(q, ^{
    [weakSelf teardownSocketOnQueue];
  });
}

+ (void)probeManualHost:(NSString *)rawInput
             completion:(void (^)(OrvexDLNADevice * _Nullable device,
                                  NSString * _Nullable errorMessage))completion
{
  NSArray<NSURL *> *candidates = OrvexCandidateDescriptionURLsForManualInput(rawInput);
  if (candidates.count == 0) {
    if (completion) {
      completion(nil, @"请输入有效的电视局域网 IP（例如 192.168.1.50）或完整设备描述 URL");
    }
    return;
  }

  dispatch_group_t group = dispatch_group_create();
  __block OrvexDLNADevice *foundDevice = nil;
  NSObject *lock = [NSObject new];

  // Also try direct unicast M-SEARCH on port 1900 if input resolves to an IP host.
  NSString *firstHost = candidates.firstObject.host;
  if (firstHost.length > 0) {
    dispatch_group_enter(group);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      int fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
      if (fd >= 0) {
        struct timeval tv = {1, 200000};
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        struct sockaddr_in dst;
        memset(&dst, 0, sizeof(dst));
        dst.sin_family = AF_INET;
        dst.sin_port = htons(1900);
        if (inet_pton(AF_INET, firstHost.UTF8String, &dst.sin_addr) == 1) {
          NSString *msg = [NSString stringWithFormat:
                           @"M-SEARCH * HTTP/1.1\r\n"
                            "HOST: %@:1900\r\n"
                            "MAN: \"ssdp:discover\"\r\n"
                            "MX: 1\r\n"
                            "ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n", firstHost];
          NSData *d = [msg dataUsingEncoding:NSUTF8StringEncoding];
          sendto(fd, d.bytes, d.length, 0, (const struct sockaddr *)&dst, sizeof(dst));
          char buf[4096];
          ssize_t n = recvfrom(fd, buf, sizeof(buf) - 1, 0, NULL, NULL);
          if (n > 0) {
            buf[n] = '\0';
            NSString *pkt = [[NSString alloc] initWithBytes:buf length:(NSUInteger)n encoding:NSUTF8StringEncoding];
            NSString *loc = pkt ? [OrvexDLNAUnicastDiscovery extractLocationHeaderFromSSDPResponse:pkt] : nil;
            NSURL *locURL = loc.length > 0 ? [NSURL URLWithString:loc] : nil;
            if (locURL) {
              dispatch_group_enter(group);
              [[OrvexDLNAClient sharedClient] fetchDeviceDescriptionAtURL:locURL completion:^(OrvexDLNADevice *device, NSString * __unused err) {
                if (device) {
                  @synchronized(lock) {
                    if (!foundDevice) foundDevice = device;
                  }
                }
                dispatch_group_leave(group);
              }];
            }
          }
        }
        close(fd);
      }
      dispatch_group_leave(group);
    });
  }

  for (NSURL *url in candidates) {
    dispatch_group_enter(group);
    [[OrvexDLNAClient sharedClient] fetchDeviceDescriptionAtURL:url completion:^(OrvexDLNADevice *device, NSString * __unused err) {
      if (device) {
        @synchronized(lock) {
          if (!foundDevice) foundDevice = device;
        }
      }
      dispatch_group_leave(group);
    }];
  }

  dispatch_group_notify(group, dispatch_get_main_queue(), ^{
    if (foundDevice) {
      [OrvexDLNARecentDevicesStore saveOrPromoteDevice:foundDevice];
      if (completion) completion(foundDevice, nil);
    } else {
      if (completion) {
        completion(nil, @"未在该地址发现支持 DLNA 的电视，请确认电视已开机、开启投屏接收并与手机处于同一 Wi-Fi");
      }
    }
  });
}

@end

@implementation OrvexDLNAMulticastDiscovery

- (NSString *)strategyIdentifier
{
  return @"multicast";
}

- (void)startDiscoveryWithHandler:(void (^)(OrvexDLNADevice *device))__unused onDevice
                     errorHandler:(void (^ _Nullable)(NSString *errorMessage))onError
{
  if (!self.isEntitlementEnabled) {
    return;
  }
  if (onError) {
    onError(@"当前工程未配置 com.apple.developer.networking.multicast 权限，已自动采用单播发现");
  }
}

- (void)stopDiscovery
{
  // No-op until multicast entitlement is explicitly enabled.
}

@end
