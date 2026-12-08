/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('native OrvexThunderAuth WKWebView contracts', () => {
  test('OrvexThunderAuth.h declares module without @implementation', () => {
    const header = read('ios/OrvexRN/Native/OrvexThunderAuth.h');
    expect(header).toContain('@interface OrvexThunderAuthModule');
    expect(header).not.toContain('@implementation');
  });

  test('OrvexThunderAuth.mm enforces desktop pan.xunlei.com mode, verified drive capture, silentRefresh, WKUIDelegate, and avoids logging secrets', () => {
    const impl = read('ios/OrvexRN/Native/OrvexThunderAuth.mm');
    expect(impl).toContain('RCT_EXPORT_MODULE(OrvexThunderAuth)');
    expect(impl).toContain('https://pan.xunlei.com/');
    expect(impl).toContain('WKContentModeDesktop');
    expect(impl).toContain('verifiedDrive');
    expect(impl).toContain('RCT_EXPORT_METHOD(silentRefresh:');
    expect(impl).toContain('createWebViewWithConfiguration');
    expect(impl).toContain('WKWebsiteDataStore defaultDataStore');
    expect(impl).not.toMatch(/NSLog\s*\(/);
  });

  test('OrvexThunderAuth sources and WebKit.framework are registered in project.pbxproj', () => {
    const pbxproj = read('ios/OrvexRN.xcodeproj/project.pbxproj');
    expect(pbxproj).toContain('OrvexThunderAuth.h');
    expect(pbxproj).toContain('OrvexThunderAuth.mm in Sources');
    expect(pbxproj).toContain('WebKit.framework in Frameworks');
  });
});
