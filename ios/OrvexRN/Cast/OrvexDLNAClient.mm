#import "OrvexDLNAClient.h"

static inline void OrvexRunOnMain(dispatch_block_t block)
{
  if (NSThread.isMainThread) {
    block();
  } else {
    dispatch_async(dispatch_get_main_queue(), block);
  }
}

@interface OrvexDLNADescriptionParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableString *currentText;
@property (nonatomic, copy) NSString *friendlyName;
@property (nonatomic, copy) NSString *udn;
@property (nonatomic, copy) NSString *manufacturer;
@property (nonatomic, copy) NSString *modelName;
@property (nonatomic, assign) BOOL insideService;
@property (nonatomic, copy) NSString *currentServiceType;
@property (nonatomic, copy) NSString *currentControlURL;
@property (nonatomic, copy) NSString *avTransportControlURL;
@property (nonatomic, copy) NSString *renderingControlURL;
@end

@implementation OrvexDLNADescriptionParser

- (void)parser:(NSXMLParser *)__unused parser
didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)__unused namespaceURI
 qualifiedName:(NSString *)__unused qName
    attributes:(NSDictionary<NSString *, NSString *> *)__unused attributeDict
{
  _currentText = [NSMutableString new];
  NSString *local = [elementName componentsSeparatedByString:@":"].lastObject ?: elementName;
  if ([local isEqualToString:@"service"]) {
    _insideService = YES;
    _currentServiceType = @"";
    _currentControlURL = @"";
  }
}

- (void)parser:(NSXMLParser *)__unused parser foundCharacters:(NSString *)string
{
  [_currentText appendString:string];
}

- (void)parser:(NSXMLParser *)__unused parser
 didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)__unused namespaceURI
 qualifiedName:(NSString *)__unused qName
{
  NSString *local = [elementName componentsSeparatedByString:@":"].lastObject ?: elementName;
  NSString *val = [_currentText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (_insideService) {
    if ([local isEqualToString:@"serviceType"]) {
      _currentServiceType = val;
    } else if ([local isEqualToString:@"controlURL"]) {
      _currentControlURL = val;
    } else if ([local isEqualToString:@"service"]) {
      if ([_currentServiceType containsString:@"AVTransport"] && _currentControlURL.length > 0 && _avTransportControlURL.length == 0) {
        _avTransportControlURL = _currentControlURL;
      } else if ([_currentServiceType containsString:@"RenderingControl"] && _currentControlURL.length > 0 && _renderingControlURL.length == 0) {
        _renderingControlURL = _currentControlURL;
      }
      _insideService = NO;
    }
  } else {
    if ([local isEqualToString:@"friendlyName"] && _friendlyName.length == 0) {
      _friendlyName = val;
    } else if ([local isEqualToString:@"UDN"] && _udn.length == 0) {
      _udn = val;
    } else if ([local isEqualToString:@"manufacturer"] && _manufacturer.length == 0) {
      _manufacturer = val;
    } else if ([local isEqualToString:@"modelName"] && _modelName.length == 0) {
      _modelName = val;
    }
  }
  _currentText = nil;
}

@end

@interface OrvexDLNASOAPFieldsParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *fields;
@property (nonatomic, strong) NSMutableString *buffer;
@end

@implementation OrvexDLNASOAPFieldsParser

- (instancetype)init
{
  if (self = [super init]) {
    _fields = [NSMutableDictionary new];
  }
  return self;
}

- (void)parser:(NSXMLParser *)__unused parser
didStartElement:(NSString *)__unused elementName
  namespaceURI:(NSString *)__unused namespaceURI
 qualifiedName:(NSString *)__unused qName
    attributes:(NSDictionary<NSString *, NSString *> *)__unused attributeDict
{
  _buffer = [NSMutableString new];
}

- (void)parser:(NSXMLParser *)__unused parser foundCharacters:(NSString *)string
{
  [_buffer appendString:string];
}

- (void)parser:(NSXMLParser *)__unused parser
 didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)__unused namespaceURI
 qualifiedName:(NSString *)__unused qName
{
  NSString *local = [elementName componentsSeparatedByString:@":"].lastObject ?: elementName;
  NSString *val = [_buffer stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (val.length > 0) {
    _fields[local] = val;
  }
  _buffer = nil;
}

@end

@implementation OrvexDLNAClient {
  NSURLSession *_session;
}

+ (instancetype)sharedClient
{
  static OrvexDLNAClient *instance = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    instance = [[OrvexDLNAClient alloc] init];
  });
  return instance;
}

- (instancetype)init
{
  if (self = [super init]) {
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = 6.0;
    cfg.timeoutIntervalForResource = 8.0;
    cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    _session = [NSURLSession sessionWithConfiguration:cfg];
  }
  return self;
}

+ (NSString *)humanReadableErrorForNSError:(NSError *)error
{
  if (!error) return @"投屏设备通信失败";
  if ([error.domain isEqualToString:NSURLErrorDomain]) {
    if (error.code == NSURLErrorTimedOut) return @"连接投屏设备超时，请确认电视仍在同一局域网并开启接收";
    if (error.code == NSURLErrorCannotConnectToHost || error.code == NSURLErrorNetworkConnectionLost) {
      return @"无法连接电视控制端口，可能已关机或被路由器隔离";
    }
    if (error.code == NSURLErrorNotConnectedToInternet) return @"当前未连接局域网 Wi-Fi";
  }
  return error.localizedDescription ?: @"投屏设备通信失败";
}

+ (nullable NSURL *)resolveControlURL:(NSString *)rawControl againstBaseURL:(NSURL *)baseURL
{
  if (rawControl.length == 0 || !baseURL) return nil;
  NSString *trimmed = [rawControl stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  NSURL *resolved = nil;
  if ([trimmed.lowercaseString hasPrefix:@"http://"] || [trimmed.lowercaseString hasPrefix:@"https://"]) {
    resolved = [NSURL URLWithString:trimmed];
  } else {
    resolved = [NSURL URLWithString:trimmed relativeToURL:baseURL].absoluteURL;
  }
  NSString *scheme = resolved.scheme.lowercaseString;
  if (!resolved || (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])) {
    return nil;
  }
  NSString *resolvedHost = resolved.host.lowercaseString;
  NSString *baseHost = baseURL.host.lowercaseString;
  if (resolvedHost.length == 0 || baseHost.length == 0 || ![resolvedHost isEqualToString:baseHost]) {
    return nil;
  }
  return resolved;
}

- (void)fetchDeviceDescriptionAtURL:(NSURL *)locationURL
                         completion:(void (^)(OrvexDLNADevice * _Nullable device,
                                              NSString * _Nullable errorMessage))completion
{
  if (!locationURL) {
    if (completion) OrvexRunOnMain(^{ completion(nil, @"无效的设备描述地址"); });
    return;
  }
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:locationURL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:3.5];
  NSURLSessionDataTask *task = [_session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    if (error || !data || data.length == 0) {
      NSString *msg = [OrvexDLNAClient humanReadableErrorForNSError:error];
      if (completion) OrvexRunOnMain(^{ completion(nil, msg); });
      return;
    }
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
    if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
      NSString *msg = [NSString stringWithFormat:@"设备描述返回 HTTP %ld", (long)http.statusCode];
      if (completion) OrvexRunOnMain(^{ completion(nil, msg); });
      return;
    }

    OrvexDLNADescriptionParser *parserDelegate = [OrvexDLNADescriptionParser new];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.delegate = parserDelegate;
    if (![parser parse] || parserDelegate.avTransportControlURL.length == 0) {
      if (completion) OrvexRunOnMain(^{ completion(nil, @"设备不支持 DLNA AVTransport 投屏协议"); });
      return;
    }

    NSURL *avURL = [OrvexDLNAClient resolveControlURL:parserDelegate.avTransportControlURL againstBaseURL:locationURL];
    if (!avURL) {
      if (completion) OrvexRunOnMain(^{ completion(nil, @"设备 AVTransport 控制地址无效"); });
      return;
    }
    NSURL *rcURL = [OrvexDLNAClient resolveControlURL:parserDelegate.renderingControlURL againstBaseURL:locationURL];

    OrvexDLNADevice *device = [OrvexDLNADevice new];
    device.udn = parserDelegate.udn ?: @"";
    device.friendlyName = parserDelegate.friendlyName.length > 0 ? parserDelegate.friendlyName : (locationURL.host ?: @"DLNA 设备");
    device.manufacturer = parserDelegate.manufacturer ?: @"";
    device.modelName = parserDelegate.modelName ?: @"";
    device.host = locationURL.host ?: @"";
    device.port = locationURL.port ? locationURL.port.integerValue : 80;
    device.locationURL = locationURL.absoluteString ?: @"";
    device.avTransportControlURL = avURL.absoluteString ?: @"";
    device.renderingControlURL = rcURL.absoluteString;
    device.lastSeenMs = (int64_t)(NSDate.date.timeIntervalSince1970 * 1000.0);
    if (completion) OrvexRunOnMain(^{ completion(device, nil); });
  }];
  [task resume];
}

- (void)sendSOAPAction:(NSString *)action
               service:(NSString *)serviceType
            controlURL:(NSString *)controlURLString
            parameters:(NSString *)parametersXML
         rawCompletion:(void (^)(NSDictionary<NSString *, NSString *> * _Nullable fields,
                                 BOOL hadHTTPResponse,
                                 NSString * _Nullable errorMessage))completion
{
  NSURL *url = controlURLString.length > 0 ? [NSURL URLWithString:controlURLString] : nil;
  if (!url) {
    if (completion) OrvexRunOnMain(^{ completion(nil, NO, @"投屏控制地址不可用"); });
    return;
  }

  NSString *soapEnvelope = [NSString stringWithFormat:
                            @"<?xml version=\"1.0\" encoding=\"utf-8\"?>"
                             "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" "
                             "s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\">"
                             "<s:Body>"
                             "<u:%@ xmlns:u=\"%@\">%@</u:%@>"
                             "</s:Body>"
                             "</s:Envelope>",
                            action, serviceType, parametersXML ?: @"", action];

  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:6.0];
  req.HTTPMethod = @"POST";
  [req setValue:@"text/xml; charset=\"utf-8\"" forHTTPHeaderField:@"Content-Type"];
  [req setValue:[NSString stringWithFormat:@"\"%@#%@\"", serviceType, action] forHTTPHeaderField:@"SOAPAction"];
  req.HTTPBody = [soapEnvelope dataUsingEncoding:NSUTF8StringEncoding];

  NSURLSessionDataTask *task = [_session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    if (error) {
      NSString *msg = [OrvexDLNAClient humanReadableErrorForNSError:error];
      if (completion) OrvexRunOnMain(^{ completion(nil, NO, msg); });
      return;
    }
    OrvexDLNASOAPFieldsParser *fieldsParser = [OrvexDLNASOAPFieldsParser new];
    if (data.length > 0) {
      NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
      parser.delegate = fieldsParser;
      [parser parse];
    }
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
    if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
      NSString *errDesc = fieldsParser.fields[@"errorDescription"]
          ?: fieldsParser.fields[@"faultstring"]
          ?: [NSString stringWithFormat:@"设备拒绝指令（HTTP %ld）", (long)http.statusCode];
      if (completion) OrvexRunOnMain(^{ completion(nil, YES, errDesc); });
      return;
    }
    NSDictionary<NSString *, NSString *> *fields = fieldsParser.fields;
    if (completion) OrvexRunOnMain(^{ completion(fields, YES, nil); });
  }];
  [task resume];
}

- (void)sendSOAPAction:(NSString *)action
               service:(NSString *)serviceType
            controlURL:(NSString *)controlURLString
            parameters:(NSString *)parametersXML
            completion:(void (^)(NSDictionary<NSString *, NSString *> * _Nullable fields,
                                 NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:action
               service:serviceType
            controlURL:controlURLString
            parameters:parametersXML
         rawCompletion:^(NSDictionary<NSString *, NSString *> *fields, BOOL __unused hadHTTPResponse, NSString *errorMessage) {
    if (completion) completion(fields, errorMessage);
  }];
}

- (void)sendSetAVTransportURIOnDevice:(OrvexDLNADevice *)device
                             mediaURL:(NSURL *)mediaURL
                                 didl:(NSString * _Nullable)didl
                           completion:(void (^)(BOOL ok, BOOL hadHTTPResponse, NSString * _Nullable errorMessage))completion
{
  NSString *params = [NSString stringWithFormat:
                      @"<InstanceID>0</InstanceID>"
                       "<CurrentURI>%@</CurrentURI>"
                       "<CurrentURIMetaData>%@</CurrentURIMetaData>",
                      OrvexEscapeXML(mediaURL.absoluteString ?: @""),
                      OrvexEscapeXML(didl ?: @"")];
  [self sendSOAPAction:@"SetAVTransportURI"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:params
         rawCompletion:^(NSDictionary<NSString *, NSString *> *fields, BOOL hadHTTPResponse, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, hadHTTPResponse, errorMessage);
  }];
}

- (void)setAVTransportURIOnDevice:(OrvexDLNADevice *)device
                         mediaURL:(NSURL *)mediaURL
                            title:(NSString *)title
                         mimeType:(NSString *)mimeType
                         fileSize:(uint64_t)fileSize
                      subtitleURL:(NSURL * _Nullable)subtitleURL
                       completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  NSString *safeMedia = mediaURL.absoluteString ?: @"";
  NSString *safeTitle = title ?: @"";
  NSString *safeMime = mimeType ?: @"video/mp4";
  NSString *didlWithSub = OrvexBuildDIDLLiteMetadata(safeMedia, safeTitle, safeMime, fileSize, subtitleURL.absoluteString);
  __weak OrvexDLNAClient *weakSelf = self;
  [self sendSetAVTransportURIOnDevice:device mediaURL:mediaURL didl:didlWithSub
                           completion:^(BOOL ok, BOOL hadHTTPResponse, NSString *errorMessage) {
    if (ok || !hadHTTPResponse) {
      if (completion) completion(ok, errorMessage);
      return;
    }
    OrvexDLNAClient *owner = weakSelf;
    if (!owner) {
      if (completion) completion(NO, errorMessage);
      return;
    }
    if (subtitleURL != nil) {
      NSString *videoOnlyDIDL = OrvexBuildDIDLLiteMetadata(safeMedia, safeTitle, safeMime, fileSize, nil);
      [owner sendSetAVTransportURIOnDevice:device mediaURL:mediaURL didl:videoOnlyDIDL
                                completion:^(BOOL videoOK, BOOL videoHTTP, NSString *videoErr) {
        if (videoOK || !videoHTTP) {
          if (completion) completion(videoOK, videoErr);
          return;
        }
        [owner sendSetAVTransportURIOnDevice:device mediaURL:mediaURL didl:@""
                                  completion:^(BOOL emptyOK, BOOL __unused emptyHTTP, NSString *emptyErr) {
          if (completion) completion(emptyOK, emptyOK ? nil : (videoErr ?: emptyErr ?: errorMessage));
        }];
      }];
      return;
    }
    [owner sendSetAVTransportURIOnDevice:device mediaURL:mediaURL didl:@""
                              completion:^(BOOL emptyOK, BOOL __unused emptyHTTP, NSString *emptyErr) {
      if (completion) completion(emptyOK, emptyOK ? nil : (errorMessage ?: emptyErr));
    }];
  }];
}

- (void)playOnDevice:(OrvexDLNADevice *)device
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:@"Play"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:@"<InstanceID>0</InstanceID><Speed>1</Speed>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, errorMessage);
  }];
}

- (void)pauseOnDevice:(OrvexDLNADevice *)device
           completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:@"Pause"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:@"<InstanceID>0</InstanceID>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, errorMessage);
  }];
}

- (void)stopOnDevice:(OrvexDLNADevice *)device
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:@"Stop"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:@"<InstanceID>0</InstanceID>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, errorMessage);
  }];
}

- (void)seekOnDevice:(OrvexDLNADevice *)device
           toSeconds:(double)seconds
          completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  NSString *target = OrvexFormatDLNATimeSeconds(seconds);
  NSString *params = [NSString stringWithFormat:@"<InstanceID>0</InstanceID><Unit>REL_TIME</Unit><Target>%@</Target>", target];
  [self sendSOAPAction:@"Seek"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:params
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, errorMessage);
  }];
}

- (void)getPositionInfoOnDevice:(OrvexDLNADevice *)device
                     completion:(void (^)(OrvexDLNAPositionInfo * _Nullable info,
                                          NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:@"GetPositionInfo"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:@"<InstanceID>0</InstanceID>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (!fields || errorMessage) {
      if (completion) completion(nil, errorMessage);
      return;
    }
    OrvexDLNAPositionInfo *info = [OrvexDLNAPositionInfo new];
    info.positionSec = OrvexParseDLNATimeString(fields[@"RelTime"] ?: fields[@"AbsTime"]);
    info.durationSec = OrvexParseDLNATimeString(fields[@"TrackDuration"]);
    info.transportState = @"";
    if (completion) completion(info, nil);
  }];
}

- (void)getTransportInfoOnDevice:(OrvexDLNADevice *)device
                      completion:(void (^)(NSString * _Nullable transportState,
                                           NSString * _Nullable errorMessage))completion
{
  [self sendSOAPAction:@"GetTransportInfo"
               service:@"urn:schemas-upnp-org:service:AVTransport:1"
            controlURL:device.avTransportControlURL
            parameters:@"<InstanceID>0</InstanceID>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (!fields || errorMessage) {
      if (completion) completion(nil, errorMessage);
      return;
    }
    if (completion) completion(fields[@"CurrentTransportState"] ?: @"", nil);
  }];
}

- (void)getVolumeOnDevice:(OrvexDLNADevice *)device
               completion:(void (^)(NSInteger volume, NSString * _Nullable errorMessage))completion
{
  if (device.renderingControlURL.length == 0) {
    if (completion) completion(50, @"当前设备不支持远端音量查询");
    return;
  }
  [self sendSOAPAction:@"GetVolume"
               service:@"urn:schemas-upnp-org:service:RenderingControl:1"
            controlURL:device.renderingControlURL
            parameters:@"<InstanceID>0</InstanceID><Channel>Master</Channel>"
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (!fields || errorMessage) {
      if (completion) completion(50, errorMessage);
      return;
    }
    NSInteger vol = [fields[@"CurrentVolume"] integerValue];
    if (completion) completion(MAX(0, MIN(100, vol)), nil);
  }];
}

- (void)setVolumeOnDevice:(OrvexDLNADevice *)device
                   volume:(NSInteger)volume
               completion:(void (^)(BOOL ok, NSString * _Nullable errorMessage))completion
{
  if (device.renderingControlURL.length == 0) {
    if (completion) completion(NO, @"当前设备不支持远端音量调节");
    return;
  }
  NSInteger clamped = MAX(0, MIN(100, volume));
  NSString *params = [NSString stringWithFormat:@"<InstanceID>0</InstanceID><Channel>Master</Channel><DesiredVolume>%ld</DesiredVolume>", (long)clamped];
  [self sendSOAPAction:@"SetVolume"
               service:@"urn:schemas-upnp-org:service:RenderingControl:1"
            controlURL:device.renderingControlURL
            parameters:params
            completion:^(NSDictionary<NSString *, NSString *> *fields, NSString *errorMessage) {
    if (completion) completion(fields != nil && !errorMessage, errorMessage);
  }];
}

@end
