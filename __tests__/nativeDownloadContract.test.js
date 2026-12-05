/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const repoRoot = path.resolve(__dirname, '..');

function readRepoFile(relativePath) {
  return fs.readFileSync(path.join(repoRoot, relativePath), 'utf8');
}

describe('Native LibTorrent & Downloader architecture contracts', () => {
  it('isolates LibTorrent C ABI symbols in build script and Podspec without GPL-3.0 code', () => {
    const podspec = readRepoFile('local_pods/LibTorrent/LibTorrent.podspec');
    const buildScript = readRepoFile('scripts/build-libtorrent-ios.sh');
    const bridgeHeader = readRepoFile('local_pods/LibTorrent/bridge/orvex_libtorrent.h');

    expect(podspec).toContain("spec.name = 'LibTorrent'");
    expect(podspec).toContain('orvex_libtorrent.xcframework');
    expect(buildScript).toContain("-exported_symbol,'_orvex_lt_*'");
    expect(bridgeHeader).toContain('ORVEX_LT_API');
    expect(bridgeHeader).not.toContain('libtorrent/');
    expect(bridgeHeader).not.toContain('boost/');
  });

  it('keeps zero @implementation blocks inside Downloads headers and registers all .mm files in Xcode project', () => {
    const dlDir = path.join(repoRoot, 'ios/OrvexRN/Downloads');
    const headers = fs.readdirSync(dlDir).filter(file => file.endsWith('.h'));
    expect(headers.length).toBeGreaterThanOrEqual(6);
    for (const h of headers) {
      const content = fs.readFileSync(path.join(dlDir, h), 'utf8');
      expect(content).not.toContain('@implementation');
      expect(content).not.toContain('orvex_libtorrent.h');
    }

    const pbxproj = readRepoFile('ios/OrvexRN.xcodeproj/project.pbxproj');
    for (const src of [
      'OrvexDownloadTypes.mm',
      'OrvexDiskTruthStore.mm',
      'OrvexLibTorrentEngine.mm',
      'OrvexHTTPDownloadEngine.mm',
      'OrvexHLSDownloadEngine.mm',
      'OrvexDownloadManager.mm',
      'OrvexDownloadBridge.mm',
    ]) {
      expect(pbxproj).toContain(`${src} in Sources`);
    }
  });

  it('enforces O_EXCL disk placeholders, multi-segment work-stealing HTTP, and AES-128 HLS decryption', () => {
    const store = readRepoFile('ios/OrvexRN/Downloads/OrvexDiskTruthStore.mm');
    const manager = readRepoFile('ios/OrvexRN/Downloads/OrvexDownloadManager.mm');
    const http = readRepoFile('ios/OrvexRN/Downloads/OrvexHTTPDownloadEngine.mm');
    const hls = readRepoFile('ios/OrvexRN/Downloads/OrvexHLSDownloadEngine.mm');
    const engineProto = readRepoFile('ios/OrvexRN/Downloads/OrvexDownloadEngine.h');

    expect(store).toContain('O_EXCL');
    expect(store).toContain('.orvexpart');
    expect(store).toContain('.resume');
    expect(manager).toContain('dev.orvex.downloads.authority');
    expect(manager).toContain('dispatch_get_main_queue()');
    expect(manager).toContain('idleTimerDisabled');
    expect(http).toContain('Accept-Encoding');
    expect(http).toContain('maybeStealWorkForTransferLocked');
    expect(http).toContain('relinkTask:');
    expect(hls).toContain('<CommonCrypto/CommonCryptor.h>');
    expect(hls).toContain('#EXT-X-STREAM-INF:');
    expect(hls).toContain('AES-128');
    expect(engineProto).toContain('@protocol OrvexDownloadEngine');
  });

  it('supports up to 5 tabs in native RCTOrvexSystemTabs without 4-tab hardcode', () => {
    const shell = readRepoFile('ios/OrvexRN/Native/OrvexShellComponents.mm');
    expect(shell).toContain('[decoded count] <= 5');
    expect(shell).toContain('controllers.count == [decoded count]');
    expect(shell).not.toContain('[decoded count] == 4');
    expect(shell).not.toContain('controllers.count == 4');
  });

  it('enables multi-tracker announce, TCP preference, and avoids noisy piece_progress alert flood', () => {
    const cpp = readRepoFile('local_pods/LibTorrent/bridge/orvex_libtorrent.cpp');
    expect(cpp).toContain('announce_to_all_trackers');
    expect(cpp).toContain('prefer_tcp');
    expect(cpp).not.toContain('alert_category::piece_progress');
  });

  it('fails HTTP transfer on pwrite errors, avoids self-cancelling HTTP 200 fallback, and rejects AES-128 HLS without valid key', () => {
    const http = readRepoFile('ios/OrvexRN/Downloads/OrvexHTTPDownloadEngine.mm');
    const hls = readRepoFile('ios/OrvexRN/Downloads/OrvexHLSDownloadEngine.mm');
    expect(http).toContain('if (errno == EINTR) continue;');
    expect(http).toContain('写入磁盘失败');
    expect(http).toContain('if (other != seg && other.dataTask != nil && other.dataTask != dataTask)');
    expect(hls).toContain('HLS AES-128 密钥地址无效或缺失');
    expect(hls).toContain('HLS 分片缺少有效的 AES-128 解密密钥');
  });

  it('settles HTTP completion on final byte, protects completed output on removal, strips cross-origin auth, and enforces rate limit', () => {
    const http = readRepoFile('ios/OrvexRN/Downloads/OrvexHTTPDownloadEngine.mm');
    const hls = readRepoFile('ios/OrvexRN/Downloads/OrvexHLSDownloadEngine.mm');
    const store = readRepoFile('ios/OrvexRN/Downloads/OrvexDiskTruthStore.mm');
    const types = readRepoFile('ios/OrvexRN/Downloads/OrvexDownloadTypes.mm');
    const manager = readRepoFile('ios/OrvexRN/Downloads/OrvexDownloadManager.mm');

    expect(http).toContain('allSegmentsCompleteLocked:');
    expect(http).toContain('OrvexHTTPParseContentRange');
    expect(http).toContain('OrvexHTTPSameOrigin');
    expect(http).toContain('_relinkProbesByTaskId');
    expect(http).toContain('_throttledTasks');
    expect(hls).toContain('OrvexHLSSameOrigin');
    expect(store).toContain('taskCompleted:(BOOL)taskCompleted');
    expect(store).toContain('relativizeManagedPath:');
    expect(types).toContain('toPublicDictionary');
    expect(manager).toContain('OrvexDownloadKindTorrentFile');
  });
});
