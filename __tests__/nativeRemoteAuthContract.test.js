const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('native remote HTTP auth and UA contract', () => {
  it('exposes non-secret auth key/user and UA props on OrvexVLCPlayer Codegen & TS wrapper', () => {
    const spec = read('specs/OrvexVLCPlayerNativeComponent.ts');
    expect(spec).toContain('sourceHttpAuthKey?: string;');
    expect(spec).toContain('sourceHttpAuthUser?: string;');
    expect(spec).toContain('sourceHttpUserAgent?: string;');
    expect(spec).not.toContain('sourceHttpPassword');

    const wrapper = read('src/native/OrvexVLCPlayer.tsx');
    expect(wrapper).toContain('sourceHttpAuthKey?: string;');
    expect(wrapper).toContain('sourceHttpAuthUser?: string;');
    expect(wrapper).toContain('sourceHttpUserAgent?: string;');
  });

  it('declares OrvexSecureStoreCopySecretForKey in header only and implements in .mm', () => {
    const header = read('ios/OrvexRN/Native/OrvexFolderAccess.h');
    const impl = read('ios/OrvexRN/Native/OrvexFolderAccess.mm');
    expect(header).toContain('OrvexSecureStoreCopySecretForKey');
    expect(header).not.toContain('@implementation');
    expect(impl).toContain('NSString *_Nullable OrvexSecureStoreCopySecretForKey(NSString *_Nullable key)');
    expect(impl).toContain('SecItemCopyMatching');
  });

  it('resolves WebDAV Keychain credentials in memory with same-host check and never persists passwords on player ivars', () => {
    const privHeader = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Private.h');
    expect(privHeader).toContain('NSString *_sourceHttpAuthKey;');
    expect(privHeader).toContain('NSString *_sourceHttpAuthHost;');
    expect(privHeader).not.toContain('_sourceHttpPassword');

    const mm = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    expect(mm).toContain('OrvexBuildAuthorizedRemoteURL');
    expect(mm).toContain('[host isEqualToString:expectedHost.lowercaseString]');
    expect(mm).toContain('OrvexSecureStoreCopySecretForKey(authKey)');
    expect(mm).toContain(':http-reconnect=1');
    expect(mm).toContain(':http-user-agent=%@');
    expect(mm).toContain('NSURL *subUrl = OrvexBuildAuthorizedRemoteURL');
  });
});
