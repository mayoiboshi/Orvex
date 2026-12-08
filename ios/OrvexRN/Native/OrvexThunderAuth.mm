#import "OrvexThunderAuth.h"
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

static NSString *const kOrvexThunderPanURL = @"https://pan.xunlei.com/";
static NSString *const kOrvexThunderHandlerName = @"orvexThunderAuth";
static NSString *const kOrvexThunderDesktopUA =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15";
static const NSTimeInterval kOrvexThunderSilentTimeoutSeconds = 7.0;

static NSString *OrvexThunderNormalizeDeviceId(NSString *raw)
{
  if (![raw isKindOfClass:NSString.class]) return nil;
  NSString *trimmed = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length == 0) return nil;
  if ([trimmed hasPrefix:@"wdi10."]) {
    NSString *rest = [trimmed substringFromIndex:6];
    if (rest.length >= 32) {
      NSString *candidate = [rest substringToIndex:32];
      NSCharacterSet *nonHex =
          [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
      if ([candidate rangeOfCharacterFromSet:nonHex].location == NSNotFound) {
        return candidate;
      }
    }
  }
  return trimmed;
}

static NSString *OrvexThunderStripBearer(NSString *raw)
{
  if (![raw isKindOfClass:NSString.class]) return nil;
  NSString *trimmed = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (trimmed.length == 0) return nil;
  if (trimmed.length > 7 && [[trimmed substringToIndex:7].lowercaseString isEqualToString:@"bearer "]) {
    return [[trimmed substringFromIndex:7]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  }
  return trimmed;
}

static NSString *OrvexThunderExtractApiBaseUrl(NSString *rawUrl)
{
  if (![rawUrl isKindOfClass:NSString.class] || rawUrl.length == 0) return nil;
  NSURLComponents *comps = [NSURLComponents componentsWithString:rawUrl];
  if (!comps.scheme.length || !comps.host.length) return nil;
  NSString *hostLower = comps.host.lowercaseString;
  if (![hostLower containsString:@"xunlei.com"]) return nil;
  if (comps.port != nil) {
    return [NSString stringWithFormat:@"%@://%@:%@", comps.scheme.lowercaseString, comps.host, comps.port];
  }
  return [NSString stringWithFormat:@"%@://%@", comps.scheme.lowercaseString, comps.host];
}

static NSString *OrvexThunderHookScriptSource(void)
{
  return @"(function() {"
         @"  if (window.__orvexThunderHookInstalled) return;"
         @"  window.__orvexThunderHookInstalled = true;"
         @"  function resolveUrl(raw) {"
         @"    try { return new URL(String(raw || ''), window.location.href).href; } catch (_) { return String(raw || ''); }"
         @"  }"
         @"  function isDriveUrl(url) {"
         @"    var lower = String(url || '').toLowerCase();"
         @"    return lower.indexOf('xunlei.com/drive/v1/') !== -1;"
         @"  }"
         @"  function pickCapturedHeaders(hdrs) {"
         @"    var out = {};"
         @"    try {"
         @"      if (!hdrs) return out;"
         @"      Object.keys(hdrs).forEach(function(k) {"
         @"        var kl = String(k).toLowerCase();"
         @"        var v = hdrs[k];"
         @"        if (typeof v === 'string' && v.length > 0 && (kl === 'authorization' || kl.indexOf('x-') === 0)) {"
         @"          out[kl] = v;"
         @"        }"
         @"      });"
         @"    } catch (_) {}"
         @"    return out;"
         @"  }"
         @"  function postCapture(verified, url, hdrs) {"
         @"    try {"
         @"      var picked = pickCapturedHeaders(hdrs);"
         @"      if (Object.keys(picked).length === 0) return;"
         @"      var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.orvexThunderAuth;"
         @"      if (!handler) return;"
         @"      var lower = String(url || '').toLowerCase();"
         @"      handler.postMessage({"
         @"        verifiedDrive: Boolean(verified),"
         @"        isFilesEndpoint: lower.indexOf('/drive/v1/files') !== -1,"
         @"        url: String(url || ''),"
         @"        headers: picked"
         @"      });"
         @"    } catch (_) {}"
         @"  }"
         @"  function normalizeHeaders(input) {"
         @"    var map = {};"
         @"    try {"
         @"      if (!input) return map;"
         @"      if (typeof Headers !== 'undefined' && input instanceof Headers) {"
         @"        input.forEach(function(v, k) { map[String(k).toLowerCase()] = String(v); });"
         @"        return map;"
         @"      }"
         @"      if (Array.isArray(input)) {"
         @"        for (var i = 0; i < input.length; i++) {"
         @"          if (Array.isArray(input[i]) && input[i].length >= 2) {"
         @"            map[String(input[i][0]).toLowerCase()] = String(input[i][1]);"
         @"          }"
         @"        }"
         @"        return map;"
         @"      }"
         @"      if (typeof input === 'object') {"
         @"        Object.keys(input).forEach(function(k) { map[String(k).toLowerCase()] = String(input[k]); });"
         @"      }"
         @"    } catch (_) {}"
         @"    return map;"
         @"  }"
         @"  function bodyIndicatesOk(txt) {"
         @"    try {"
         @"      if (!txt || txt.charAt(0) !== '{') return true;"
         @"      var parsed = JSON.parse(txt);"
         @"      if (parsed && typeof parsed.error_code === 'number' && parsed.error_code !== 0) return false;"
         @"      if (parsed && parsed.error === 'captcha_invalid') return false;"
         @"    } catch (_) {}"
         @"    return true;"
         @"  }"
         @"  var origFetch = window.fetch;"
         @"  if (typeof origFetch === 'function') {"
         @"    window.fetch = function(resource, init) {"
         @"      var url = '';"
         @"      var merged = {};"
         @"      try {"
         @"        url = resolveUrl(typeof resource === 'string' ? resource : (resource && resource.url ? resource.url : ''));"
         @"        if (isDriveUrl(url)) {"
         @"          merged = Object.assign({}, normalizeHeaders(resource && resource.headers), normalizeHeaders(init && init.headers));"
         @"          postCapture(false, url, merged);"
         @"        }"
         @"      } catch (_) {}"
         @"      var promise = origFetch.apply(this, arguments);"
         @"      if (isDriveUrl(url) && promise && typeof promise.then === 'function') {"
         @"        promise.then(function(resp) {"
         @"          try {"
         @"            if (!resp || resp.status < 200 || resp.status >= 300) return;"
         @"            resp.clone().text().then(function(txt) {"
         @"              if (bodyIndicatesOk(txt)) postCapture(true, url, merged);"
         @"            }).catch(function() {});"
         @"          } catch (_) {}"
         @"        }).catch(function() {});"
         @"      }"
         @"      return promise;"
         @"    };"
         @"  }"
         @"  if (typeof XMLHttpRequest !== 'undefined') {"
         @"    var origOpen = XMLHttpRequest.prototype.open;"
         @"    var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;"
         @"    var origSend = XMLHttpRequest.prototype.send;"
         @"    XMLHttpRequest.prototype.open = function(method, url) {"
         @"      try {"
         @"        this.__orvexTargetUrl = resolveUrl(url);"
         @"        this.__orvexHeaders = {};"
         @"      } catch (_) {}"
         @"      return origOpen.apply(this, arguments);"
         @"    };"
         @"    XMLHttpRequest.prototype.setRequestHeader = function(name, value) {"
         @"      try {"
         @"        if (this.__orvexHeaders && name) {"
         @"          this.__orvexHeaders[String(name).toLowerCase()] = String(value || '');"
         @"        }"
         @"      } catch (_) {}"
         @"      return origSetHeader.apply(this, arguments);"
         @"    };"
         @"    XMLHttpRequest.prototype.send = function() {"
         @"      try {"
         @"        var xhr = this;"
         @"        var url = xhr.__orvexTargetUrl || '';"
         @"        if (isDriveUrl(url)) {"
         @"          var hdrs = Object.assign({}, xhr.__orvexHeaders);"
         @"          postCapture(false, url, hdrs);"
         @"          if (!xhr.__orvexLoadHooked) {"
         @"            xhr.__orvexLoadHooked = true;"
         @"            xhr.addEventListener('load', function() {"
         @"              try {"
         @"                if (xhr.status < 200 || xhr.status >= 300) return;"
         @"                var ok = true;"
         @"                if (xhr.responseType === '' || xhr.responseType === 'text') {"
         @"                  ok = bodyIndicatesOk(xhr.responseText);"
         @"                } else if (xhr.responseType === 'json' && xhr.response && typeof xhr.response === 'object') {"
         @"                  if (typeof xhr.response.error_code === 'number' && xhr.response.error_code !== 0) ok = false;"
         @"                }"
         @"                if (ok) postCapture(true, url, hdrs);"
         @"              } catch (_) {}"
         @"            });"
         @"          }"
         @"        }"
         @"      } catch (_) {}"
         @"      return origSend.apply(this, arguments);"
         @"    };"
         @"  }"
         @"})();";
}

static NSString *OrvexThunderLocalStorageScript(void)
{
  return @"(function() {"
         @"  try {"
         @"    var res = {};"
         @"    for (var i = 0; i < window.localStorage.length; i++) {"
         @"      var k = window.localStorage.key(i);"
         @"      if (!k) continue;"
         @"      var v = window.localStorage.getItem(k) || '';"
         @"      if (k.indexOf('credentials_') === 0) {"
         @"        res.clientId = k.slice('credentials_'.length);"
         @"        try {"
         @"          var cred = JSON.parse(v);"
         @"          if (cred && typeof cred === 'object') {"
         @"            if (cred.access_token) res.accessToken = String(cred.access_token);"
         @"            if (cred.refresh_token) res.refreshToken = String(cred.refresh_token);"
         @"            if (cred.token_type) res.tokenType = String(cred.token_type);"
         @"            if (cred.user_id || cred.sub) res.userId = String(cred.user_id || cred.sub);"
         @"          }"
         @"        } catch (_) {}"
         @"      } else if (k.indexOf('captcha_') === 0) {"
         @"        if (!res.clientId) res.clientId = k.slice('captcha_'.length);"
         @"        try {"
         @"          var cap = JSON.parse(v);"
         @"          if (cap && typeof cap === 'object') {"
         @"            if (cap.token || cap.captcha_token) res.captchaToken = String(cap.token || cap.captcha_token);"
         @"          } else if (typeof cap === 'string') {"
         @"            res.captchaToken = cap;"
         @"          }"
         @"        } catch (_) {"
         @"          if (v) res.captchaToken = v;"
         @"        }"
         @"      } else if (k === 'deviceid' || k === 'device_id') {"
         @"        if (v) res.rawDeviceId = String(v);"
         @"      }"
         @"    }"
         @"    return res;"
         @"  } catch (_) { return {}; }"
         @"})();";
}

@interface OrvexThunderSessionCapture : NSObject
@property(nonatomic, readonly) NSMutableDictionary<NSString *, NSString *> *fields;
@property(nonatomic, readonly) NSMutableDictionary<NSString *, NSString *> *extraHeaders;
@property(nonatomic, assign, readonly) BOOL driveVerified;
@property(nonatomic, assign, readonly) BOOL hasPendingNetwork;
- (void)ingestMessageBody:(NSDictionary *)body;
- (void)ingestLocalStorage:(NSDictionary *)dict;
- (nullable NSString *)buildPayloadJSONWithUserAgent:(NSString *)userAgent;
@end

@implementation OrvexThunderSessionCapture {
  BOOL _driveVerified;
  BOOL _hasPendingNetwork;
}

- (instancetype)init
{
  if (self = [super init]) {
    _fields = [NSMutableDictionary dictionary];
    _extraHeaders = [NSMutableDictionary dictionary];
  }
  return self;
}

- (void)ingestMessageBody:(NSDictionary *)body
{
  if (![body isKindOfClass:NSDictionary.class]) return;
  NSDictionary *headers = [body[@"headers"] isKindOfClass:NSDictionary.class] ? body[@"headers"] : nil;
  if (!headers) return;

  BOOL verified = [body[@"verifiedDrive"] boolValue];
  BOOL isFilesEndpoint = [body[@"isFilesEndpoint"] boolValue];
  NSString *rawUrl = [body[@"url"] isKindOfClass:NSString.class] ? body[@"url"] : nil;
  _hasPendingNetwork = YES;

  NSString *auth = headers[@"authorization"];
  if ([auth isKindOfClass:NSString.class] && auth.length > 0) {
    NSString *token = OrvexThunderStripBearer(auth);
    if (token.length > 0 && (verified || _fields[@"accessToken"].length == 0)) {
      _fields[@"accessToken"] = token;
    }
  }
  NSString *captcha = headers[@"x-captcha-token"];
  if ([captcha isKindOfClass:NSString.class] && captcha.length > 0 &&
      (verified || _fields[@"captchaToken"].length == 0)) {
    _fields[@"captchaToken"] = captcha;
  }
  NSString *deviceId = headers[@"x-device-id"];
  if ([deviceId isKindOfClass:NSString.class] && deviceId.length > 0 &&
      (verified || _fields[@"deviceId"].length == 0)) {
    _fields[@"deviceId"] = deviceId;
  }
  NSString *clientId = headers[@"x-client-id"];
  if ([clientId isKindOfClass:NSString.class] && clientId.length > 0 &&
      (verified || _fields[@"clientId"].length == 0)) {
    _fields[@"clientId"] = clientId;
  }

  for (NSString *rawKey in headers) {
    if (![rawKey isKindOfClass:NSString.class]) continue;
    NSString *lowerKey = rawKey.lowercaseString;
    if (![lowerKey hasPrefix:@"x-"] ||
        [lowerKey isEqualToString:@"x-captcha-token"] ||
        [lowerKey isEqualToString:@"x-device-id"] ||
        [lowerKey isEqualToString:@"x-client-id"]) {
      continue;
    }
    NSString *val = headers[rawKey];
    if (![val isKindOfClass:NSString.class] || val.length == 0) continue;
    if (verified || _extraHeaders[lowerKey].length == 0) {
      _extraHeaders[lowerKey] = val;
    }
  }

  if (verified) {
    NSString *apiBase = OrvexThunderExtractApiBaseUrl(rawUrl);
    if (apiBase.length > 0) {
      _fields[@"apiBaseUrl"] = apiBase;
    }
    if (_fields[@"accessToken"].length > 0 && isFilesEndpoint) {
      _driveVerified = YES;
    }
  }
}

- (void)ingestLocalStorage:(NSDictionary *)dict
{
  if (![dict isKindOfClass:NSDictionary.class]) return;
  NSString *accessToken = dict[@"accessToken"];
  if ([accessToken isKindOfClass:NSString.class] && accessToken.length > 0 &&
      _fields[@"accessToken"].length == 0) {
    _fields[@"accessToken"] = accessToken;
  }
  NSString *refreshToken = dict[@"refreshToken"];
  if ([refreshToken isKindOfClass:NSString.class] && refreshToken.length > 0) {
    _fields[@"refreshToken"] = refreshToken;
  }
  NSString *tokenType = dict[@"tokenType"];
  if ([tokenType isKindOfClass:NSString.class] && tokenType.length > 0) {
    _fields[@"tokenType"] = tokenType;
  }
  NSString *userId = dict[@"userId"];
  if ([userId isKindOfClass:NSString.class] && userId.length > 0) {
    _fields[@"userId"] = userId;
  }
  NSString *clientId = dict[@"clientId"];
  if ([clientId isKindOfClass:NSString.class] && clientId.length > 0 &&
      _fields[@"clientId"].length == 0) {
    _fields[@"clientId"] = clientId;
  }
  NSString *captchaToken = dict[@"captchaToken"];
  if ([captchaToken isKindOfClass:NSString.class] && captchaToken.length > 0 &&
      _fields[@"captchaToken"].length == 0) {
    _fields[@"captchaToken"] = captchaToken;
  }
  NSString *rawDeviceId = dict[@"rawDeviceId"];
  NSString *normDevice = OrvexThunderNormalizeDeviceId(rawDeviceId);
  if (normDevice.length > 0 && _fields[@"deviceId"].length == 0) {
    _fields[@"deviceId"] = normDevice;
  }
}

- (nullable NSString *)buildPayloadJSONWithUserAgent:(NSString *)userAgent
{
  NSString *accessToken = _fields[@"accessToken"];
  if (accessToken.length == 0) return nil;

  NSMutableDictionary *payload = [NSMutableDictionary dictionary];
  payload[@"accessToken"] = accessToken;
  if (_fields[@"refreshToken"].length > 0) payload[@"refreshToken"] = _fields[@"refreshToken"];
  payload[@"tokenType"] = _fields[@"tokenType"].length > 0 ? _fields[@"tokenType"] : @"Bearer";
  if (_fields[@"captchaToken"].length > 0) payload[@"captchaToken"] = _fields[@"captchaToken"];
  if (_fields[@"deviceId"].length > 0) payload[@"deviceId"] = _fields[@"deviceId"];
  if (_fields[@"clientId"].length > 0) payload[@"clientId"] = _fields[@"clientId"];
  if (_fields[@"userId"].length > 0) payload[@"userId"] = _fields[@"userId"];
  if (_fields[@"apiBaseUrl"].length > 0) payload[@"apiBaseUrl"] = _fields[@"apiBaseUrl"];
  if (_extraHeaders.count > 0) payload[@"extraHeaders"] = [_extraHeaders copy];
  payload[@"userAgent"] = userAgent.length > 0 ? userAgent : kOrvexThunderDesktopUA;
  payload[@"updatedAtMs"] = @((long long)([[NSDate date] timeIntervalSince1970] * 1000.0));

  NSError *jsonError = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&jsonError];
  if (!data || jsonError != nil) return nil;
  NSString *jsonString = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  return jsonString.length > 0 ? jsonString : nil;
}

@end

@interface OrvexThunderScriptMessageProxy : NSObject <WKScriptMessageHandler>
@property(nonatomic, weak) id<WKScriptMessageHandler> target;
@end

@implementation OrvexThunderScriptMessageProxy
- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message
{
  [self.target userContentController:userContentController didReceiveScriptMessage:message];
}
@end

static WKWebViewConfiguration *OrvexThunderCreateWebViewConfig(id<WKScriptMessageHandler> handler,
                                                               WKUserContentController **outUCC)
{
  WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
  config.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
  config.defaultWebpagePreferences.preferredContentMode = WKContentModeDesktop;

  WKUserContentController *ucc = [[WKUserContentController alloc] init];
  WKUserScript *hookScript = [[WKUserScript alloc] initWithSource:OrvexThunderHookScriptSource()
                                                    injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                                 forMainFrameOnly:NO];
  [ucc addUserScript:hookScript];

  OrvexThunderScriptMessageProxy *proxy = [[OrvexThunderScriptMessageProxy alloc] init];
  proxy.target = handler;
  [ucc addScriptMessageHandler:proxy name:kOrvexThunderHandlerName];
  config.userContentController = ucc;
  if (outUCC) *outUCC = ucc;
  return config;
}

@interface OrvexThunderAuthViewController
    : UIViewController <WKNavigationDelegate,
                        WKUIDelegate,
                        WKScriptMessageHandler,
                        UIAdaptivePresentationControllerDelegate>
@property(nonatomic, copy) void (^onComplete)(NSString *_Nullable payloadJson, NSString *_Nullable cancelReason);
- (instancetype)initWithRequireFreshCapture:(BOOL)requireFreshCapture
                                 onComplete:(void (^)(NSString *_Nullable, NSString *_Nullable))onComplete;
- (void)finishWithPayload:(nullable NSString *)payloadJson cancelReason:(nullable NSString *)cancelReason;
- (void)evaluateStorageAndTryCompleteForced:(BOOL)forced;
@end

@implementation OrvexThunderAuthViewController {
  WKWebView *_webView;
  WKUserContentController *_contentController;
  NSTimer *_pollTimer;
  UILabel *_bannerLabel;
  UIActivityIndicatorView *_spinner;
  OrvexThunderSessionCapture *_capture;
  BOOL _settled;
}

- (instancetype)initWithRequireFreshCapture:(BOOL)requireFreshCapture
                                 onComplete:(void (^)(NSString *_Nullable, NSString *_Nullable))onComplete
{
  if (self = [super initWithNibName:nil bundle:nil]) {
    (void)requireFreshCapture;
    _onComplete = [onComplete copy];
    _capture = [[OrvexThunderSessionCapture alloc] init];
  }
  return self;
}

- (void)dealloc
{
  [self stopPollingAndHandlers];
}

- (void)stopPollingAndHandlers
{
  [_pollTimer invalidate];
  _pollTimer = nil;
  [_contentController removeScriptMessageHandlerForName:kOrvexThunderHandlerName];
  _webView.navigationDelegate = nil;
  _webView.UIDelegate = nil;
}

- (void)viewDidLoad
{
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.systemBackgroundColor;
  self.title = @"登录迅雷云盘";

  self.navigationItem.leftBarButtonItem =
      [[UIBarButtonItem alloc] initWithTitle:@"取消"
                                       style:UIBarButtonItemStylePlain
                                      target:self
                                      action:@selector(handleCancelTap)];
  self.navigationItem.rightBarButtonItem =
      [[UIBarButtonItem alloc] initWithTitle:@"完成提取"
                                       style:UIBarButtonItemStylePlain
                                      target:self
                                      action:@selector(handleManualExtractTap)];

  UILabel *banner = [[UILabel alloc] init];
  banner.translatesAutoresizingMaskIntoConstraints = NO;
  banner.numberOfLines = 0;
  banner.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
  banner.textColor = UIColor.secondaryLabelColor;
  banner.textAlignment = NSTextAlignmentCenter;
  banner.text = @"请在下方登录迅雷账号；等待网盘文件列表加载完成后将自动保存授权";
  _bannerLabel = banner;

  UIActivityIndicatorView *spinner =
      [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
  spinner.translatesAutoresizingMaskIntoConstraints = NO;
  spinner.hidesWhenStopped = YES;
  [spinner startAnimating];
  _spinner = spinner;

  WKUserContentController *ucc = nil;
  WKWebViewConfiguration *config = OrvexThunderCreateWebViewConfig(self, &ucc);
  _contentController = ucc;

  WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
  webView.translatesAutoresizingMaskIntoConstraints = NO;
  webView.navigationDelegate = self;
  webView.UIDelegate = self;
  webView.customUserAgent = kOrvexThunderDesktopUA;
  _webView = webView;

  [self.view addSubview:banner];
  [self.view addSubview:spinner];
  [self.view addSubview:webView];

  UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
  [NSLayoutConstraint activateConstraints:@[
    [banner.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
    [banner.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
    [banner.trailingAnchor constraintEqualToAnchor:spinner.leadingAnchor constant:-8],
    [spinner.centerYAnchor constraintEqualToAnchor:banner.centerYAnchor],
    [spinner.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
    [webView.topAnchor constraintEqualToAnchor:banner.bottomAnchor constant:8],
    [webView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [webView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [webView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
  ]];

  NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:kOrvexThunderPanURL]];
  [webView loadRequest:request];

  __weak OrvexThunderAuthViewController *weakSelf = self;
  _pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.8
                                               repeats:YES
                                                 block:^(__unused NSTimer *timer) {
    [weakSelf evaluateStorageAndTryCompleteForced:NO];
  }];
}

- (void)finishWithPayload:(nullable NSString *)payloadJson cancelReason:(nullable NSString *)cancelReason
{
  if (_settled) return;
  _settled = YES;
  [self stopPollingAndHandlers];
  void (^cb)(NSString *_Nullable, NSString *_Nullable) = self.onComplete;
  self.onComplete = nil;
  if (self.presentingViewController != nil) {
    [self dismissViewControllerAnimated:YES completion:^{
      if (cb) cb(payloadJson, cancelReason);
    }];
  } else if (cb) {
    cb(payloadJson, cancelReason);
  }
}

- (void)handleCancelTap
{
  [self finishWithPayload:nil cancelReason:@"已取消迅雷登录授权"];
}

- (void)handleManualExtractTap
{
  [self evaluateStorageAndTryCompleteForced:YES];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController
{
  (void)presentationController;
  if (_settled) return;
  _settled = YES;
  [self stopPollingAndHandlers];
  void (^cb)(NSString *_Nullable, NSString *_Nullable) = self.onComplete;
  self.onComplete = nil;
  if (cb) cb(nil, @"已取消迅雷登录授权");
}

- (WKWebView *)webView:(WKWebView *)webView
    createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
               forNavigationAction:(WKNavigationAction *)navigationAction
                     windowFeatures:(WKWindowFeatures *)windowFeatures
{
  (void)configuration;
  (void)windowFeatures;
  if (!navigationAction.targetFrame.isMainFrame && navigationAction.request.URL != nil) {
    [webView loadRequest:navigationAction.request];
  }
  return nil;
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation
{
  (void)webView;
  (void)navigation;
  [_spinner startAnimating];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
  (void)webView;
  (void)navigation;
  [_spinner stopAnimating];
  [self evaluateStorageAndTryCompleteForced:NO];
}

- (void)webView:(WKWebView *)webView
    didFailProvisionalNavigation:(WKNavigation *)navigation
                       withError:(NSError *)error
{
  (void)webView;
  (void)navigation;
  [_spinner stopAnimating];
  if (error.code != NSURLErrorCancelled) {
    _bannerLabel.text = [NSString stringWithFormat:@"页面加载异常：%@", error.localizedDescription ?: @"请检查网络"];
  }
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message
{
  (void)userContentController;
  if (![message.name isEqualToString:kOrvexThunderHandlerName]) return;
  if (![message.body isKindOfClass:NSDictionary.class]) return;

  [_capture ingestMessageBody:(NSDictionary *)message.body];
  if (!_capture.driveVerified && (_capture.hasPendingNetwork || _capture.fields[@"accessToken"].length > 0)) {
    _bannerLabel.text = @"已检测到登录，正在等待网盘列表与风控凭证就绪…";
  }
  [self evaluateStorageAndTryCompleteForced:NO];
}

- (void)evaluateStorageAndTryCompleteForced:(BOOL)forced
{
  if (_settled || _webView == nil) return;
  if (!forced && !_capture.driveVerified) {
    return;
  }
  __weak OrvexThunderAuthViewController *weakSelf = self;
  [_webView evaluateJavaScript:OrvexThunderLocalStorageScript()
             completionHandler:^(id result, NSError *error) {
    OrvexThunderAuthViewController *strongSelf = weakSelf;
    if (!strongSelf || strongSelf->_settled) return;
    if (!error && [result isKindOfClass:NSDictionary.class]) {
      [strongSelf->_capture ingestLocalStorage:(NSDictionary *)result];
    }
    [strongSelf maybeCompleteForced:forced];
  }];
}

- (void)maybeCompleteForced:(BOOL)forced
{
  if (_settled) return;
  if (_capture.fields[@"accessToken"].length == 0) {
    if (forced) {
      _bannerLabel.text = @"尚未检测到迅雷登录信息，请先完成账号登录并等待网盘文件列表显示";
    }
    return;
  }
  if (!forced && !_capture.driveVerified) {
    _bannerLabel.text = @"已检测到登录，正在等待网盘列表与风控凭证就绪…";
    return;
  }

  NSString *jsonString = [_capture buildPayloadJSONWithUserAgent:kOrvexThunderDesktopUA];
  if (jsonString.length == 0) return;

  [self finishWithPayload:jsonString cancelReason:nil];
}

@end

@interface OrvexThunderSilentRefresher : NSObject <WKNavigationDelegate, WKScriptMessageHandler>
- (instancetype)initInWindow:(UIWindow *)window
                  onComplete:(void (^)(NSString *_Nullable payloadJson, NSString *_Nullable failReason))onComplete;
- (void)cancelWithReason:(NSString *)reason;
@end

@implementation OrvexThunderSilentRefresher {
  WKWebView *_webView;
  WKUserContentController *_contentController;
  NSTimer *_timeoutTimer;
  OrvexThunderSessionCapture *_capture;
  void (^_onComplete)(NSString *_Nullable, NSString *_Nullable);
  BOOL _settled;
}

- (instancetype)initInWindow:(UIWindow *)window
                  onComplete:(void (^)(NSString *_Nullable, NSString *_Nullable))onComplete
{
  if (self = [super init]) {
    _onComplete = [onComplete copy];
    _capture = [[OrvexThunderSessionCapture alloc] init];

    WKUserContentController *ucc = nil;
    WKWebViewConfiguration *config = OrvexThunderCreateWebViewConfig(self, &ucc);
    _contentController = ucc;

    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, 1, 1) configuration:config];
    webView.alpha = 0.01;
    webView.userInteractionEnabled = NO;
    webView.navigationDelegate = self;
    webView.customUserAgent = kOrvexThunderDesktopUA;
    _webView = webView;
    [window addSubview:webView];

    [webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kOrvexThunderPanURL]]];

    __weak OrvexThunderSilentRefresher *weakSelf = self;
    _timeoutTimer = [NSTimer scheduledTimerWithTimeInterval:kOrvexThunderSilentTimeoutSeconds
                                                    repeats:NO
                                                      block:^(__unused NSTimer *timer) {
      [weakSelf finishWithPayload:nil failReason:@"迅雷风控凭证静默刷新超时，请手动重新验证"];
    }];
  }
  return self;
}

- (void)dealloc
{
  [self cleanup];
}

- (void)cleanup
{
  [_timeoutTimer invalidate];
  _timeoutTimer = nil;
  [_contentController removeScriptMessageHandlerForName:kOrvexThunderHandlerName];
  _webView.navigationDelegate = nil;
  [_webView removeFromSuperview];
  _webView = nil;
}

- (void)cancelWithReason:(NSString *)reason
{
  [self finishWithPayload:nil failReason:reason ?: @"已取消静默刷新"];
}

- (void)finishWithPayload:(nullable NSString *)payloadJson failReason:(nullable NSString *)failReason
{
  if (_settled) return;
  _settled = YES;
  [self cleanup];
  void (^cb)(NSString *_Nullable, NSString *_Nullable) = _onComplete;
  _onComplete = nil;
  if (cb) cb(payloadJson, failReason);
}

- (void)webView:(WKWebView *)webView
    didFailProvisionalNavigation:(WKNavigation *)navigation
                       withError:(NSError *)error
{
  (void)webView;
  (void)navigation;
  if (error.code != NSURLErrorCancelled) {
    [self finishWithPayload:nil failReason:@"静默刷新网络不可用"];
  }
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message
{
  (void)userContentController;
  if (_settled) return;
  if (![message.name isEqualToString:kOrvexThunderHandlerName]) return;
  if (![message.body isKindOfClass:NSDictionary.class]) return;

  [_capture ingestMessageBody:(NSDictionary *)message.body];
  if (!_capture.driveVerified || _webView == nil) return;

  __weak OrvexThunderSilentRefresher *weakSelf = self;
  [_webView evaluateJavaScript:OrvexThunderLocalStorageScript()
             completionHandler:^(id result, NSError *error) {
    OrvexThunderSilentRefresher *strongSelf = weakSelf;
    if (!strongSelf || strongSelf->_settled) return;
    if (!error && [result isKindOfClass:NSDictionary.class]) {
      [strongSelf->_capture ingestLocalStorage:(NSDictionary *)result];
    }
    NSString *jsonString = [strongSelf->_capture buildPayloadJSONWithUserAgent:kOrvexThunderDesktopUA];
    if (jsonString.length > 0) {
      [strongSelf finishWithPayload:jsonString failReason:nil];
    }
  }];
}

@end

@implementation OrvexThunderAuthModule {
  __weak OrvexThunderAuthViewController *_activeController;
  OrvexThunderSilentRefresher *_activeSilentRefresher;
  RCTPromiseResolveBlock _pendingResolve;
  RCTPromiseRejectBlock _pendingReject;
  RCTPromiseResolveBlock _pendingSilentResolve;
  RCTPromiseRejectBlock _pendingSilentReject;
}

RCT_EXPORT_MODULE(OrvexThunderAuth)

+ (BOOL)requiresMainQueueSetup { return NO; }

- (void)invalidate
{
  dispatch_async(dispatch_get_main_queue(), ^{
    OrvexThunderAuthViewController *vc = self->_activeController;
    self->_activeController = nil;
    if (vc != nil) {
      [vc finishWithPayload:nil cancelReason:@"模块已重置"];
    }
    OrvexThunderSilentRefresher *refresher = self->_activeSilentRefresher;
    self->_activeSilentRefresher = nil;
    if (refresher != nil) {
      [refresher cancelWithReason:@"模块已重置"];
    }
  });
}

- (UIWindow *)activeKeyWindow
{
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (![scene isKindOfClass:UIWindowScene.class] ||
        scene.activationState != UISceneActivationStateForegroundActive) {
      continue;
    }
    UIWindow *window = nil;
    for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
      if (candidate.isKeyWindow) {
        window = candidate;
        break;
      }
    }
    if (window == nil) window = ((UIWindowScene *)scene).windows.firstObject;
    if (window != nil) return window;
  }
  return nil;
}

- (UIViewController *)topPresenter
{
  UIWindow *window = [self activeKeyWindow];
  if (window == nil) return nil;
  UIViewController *controller = window.rootViewController;
  while (controller.presentedViewController != nil) controller = controller.presentedViewController;
  if ([controller isKindOfClass:UINavigationController.class]) {
    controller = ((UINavigationController *)controller).visibleViewController ?: controller;
  }
  if ([controller isKindOfClass:UITabBarController.class]) {
    controller = ((UITabBarController *)controller).selectedViewController ?: controller;
  }
  return controller;
}

RCT_EXPORT_METHOD(authorize:(NSDictionary *)options
                   resolver:(RCTPromiseResolveBlock)resolve
                   rejecter:(RCTPromiseRejectBlock)reject)
{
  BOOL requireFresh = [options isKindOfClass:NSDictionary.class] && [options[@"requireFreshCapture"] boolValue];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_activeSilentRefresher != nil) {
      [self->_activeSilentRefresher cancelWithReason:@"已切换至手动重新登录"];
      self->_activeSilentRefresher = nil;
    }
    if (self->_pendingResolve != nil || self->_activeController != nil) {
      reject(@"busy", @"迅雷登录窗口已打开", nil);
      return;
    }
    UIViewController *presenter = [self topPresenter];
    if (presenter == nil || presenter.presentedViewController != nil) {
      reject(@"no_window", @"无法打开迅雷登录窗口", nil);
      return;
    }

    self->_pendingResolve = [resolve copy];
    self->_pendingReject = [reject copy];

    __weak OrvexThunderAuthModule *weakSelf = self;
    OrvexThunderAuthViewController *vc = [[OrvexThunderAuthViewController alloc]
        initWithRequireFreshCapture:requireFresh
                         onComplete:^(NSString *payloadJson, NSString *cancelReason) {
      OrvexThunderAuthModule *strongSelf = weakSelf;
      if (!strongSelf) return;
      RCTPromiseResolveBlock res = strongSelf->_pendingResolve;
      RCTPromiseRejectBlock rej = strongSelf->_pendingReject;
      strongSelf->_pendingResolve = nil;
      strongSelf->_pendingReject = nil;
      strongSelf->_activeController = nil;
      if (payloadJson.length > 0) {
        if (res) res(payloadJson);
      } else {
        if (rej) rej(@"cancelled", cancelReason ?: @"已取消迅雷登录授权", nil);
      }
    }];
    self->_activeController = vc;

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.presentationController.delegate = vc;
    [presenter presentViewController:nav animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(silentRefresh:(NSDictionary *)options
                       resolver:(RCTPromiseResolveBlock)resolve
                       rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)options;
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_pendingResolve != nil || self->_activeController != nil ||
        self->_pendingSilentResolve != nil || self->_activeSilentRefresher != nil) {
      reject(@"busy", @"迅雷授权窗口正在运行", nil);
      return;
    }
    UIWindow *window = [self activeKeyWindow];
    if (window == nil) {
      reject(@"no_window", @"无法获取当前应用窗口", nil);
      return;
    }

    self->_pendingSilentResolve = [resolve copy];
    self->_pendingSilentReject = [reject copy];

    __weak OrvexThunderAuthModule *weakSelf = self;
    self->_activeSilentRefresher = [[OrvexThunderSilentRefresher alloc]
        initInWindow:window
          onComplete:^(NSString *payloadJson, NSString *failReason) {
      OrvexThunderAuthModule *strongSelf = weakSelf;
      if (!strongSelf) return;
      RCTPromiseResolveBlock res = strongSelf->_pendingSilentResolve;
      RCTPromiseRejectBlock rej = strongSelf->_pendingSilentReject;
      strongSelf->_pendingSilentResolve = nil;
      strongSelf->_pendingSilentReject = nil;
      strongSelf->_activeSilentRefresher = nil;
      if (payloadJson.length > 0) {
        if (res) res(payloadJson);
      } else {
        if (rej) rej(@"silent_refresh_failed", failReason ?: @"迅雷风控凭证静默刷新失败", nil);
      }
    }];
  });
}

RCT_EXPORT_METHOD(clearSession:(RCTPromiseResolveBlock)resolve
                      rejecter:(RCTPromiseRejectBlock)reject)
{
  (void)reject;
  dispatch_async(dispatch_get_main_queue(), ^{
    WKWebsiteDataStore *store = [WKWebsiteDataStore defaultDataStore];
    NSSet<NSString *> *types = [WKWebsiteDataStore allWebsiteDataTypes];
    [store fetchDataRecordsOfTypes:types
                 completionHandler:^(NSArray<WKWebsiteDataRecord *> *records) {
      NSMutableArray<WKWebsiteDataRecord *> *xunleiRecords = [NSMutableArray array];
      for (WKWebsiteDataRecord *record in records) {
        if ([record.displayName.lowercaseString containsString:@"xunlei"]) {
          [xunleiRecords addObject:record];
        }
      }
      if (xunleiRecords.count == 0) {
        resolve(@YES);
        return;
      }
      [store removeDataOfTypes:types
                forDataRecords:xunleiRecords
             completionHandler:^{
        resolve(@YES);
      }];
    }];
  });
}

@end
