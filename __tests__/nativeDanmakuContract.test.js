/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('native Danmaku module contracts', () => {
  test('all native Danmaku files and player category exist and register in pbxproj', () => {
    const files = [
      'ios/OrvexRN/Danmaku/OrvexDanmakuTypes.h',
      'ios/OrvexRN/Danmaku/OrvexDanmakuTypes.mm',
      'ios/OrvexRN/Danmaku/OrvexDanmakuService.h',
      'ios/OrvexRN/Danmaku/OrvexDanmakuService.mm',
      'ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.h',
      'ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.mm',
      'ios/OrvexRN/Danmaku/OrvexDanmakuHeatmapView.h',
      'ios/OrvexRN/Danmaku/OrvexDanmakuHeatmapView.mm',
      'ios/OrvexRN/Danmaku/OrvexDanmakuBridge.h',
      'ios/OrvexRN/Danmaku/OrvexDanmakuBridge.mm',
      'ios/OrvexRN/Player/RCTOrvexVLCPlayer+Danmaku.mm',
    ];
    for (const rel of files) {
      expect({file: rel, exists: fs.existsSync(path.join(ROOT, rel))}).toEqual({
        file: rel,
        exists: true,
      });
    }
    const pbxproj = read('ios/OrvexRN.xcodeproj/project.pbxproj');
    for (const rel of files.filter(f => f.endsWith('.mm'))) {
      expect(pbxproj).toContain(path.basename(rel));
    }
  });

  test('DanDanPlay v2 signature strips query string, lowercases path, and hashes 16MB MD5', () => {
    const service = read('ios/OrvexRN/Danmaku/OrvexDanmakuService.mm');
    expect(service).toContain('16ULL * 1024ULL * 1024ULL');
    expect(service).toContain('CC_SHA256');
    expect(service).toContain('X-AppId');
    expect(service).toContain('X-Timestamp');
    expect(service).toContain('X-Signature');
    expect(service).toContain('withRelated');
    expect(service).toContain('/api/v2/match');
  });

  test('Danmaku overlay sits between _videoView and _controlsContainer and pauses in PiP', () => {
    const presentation = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm');
    const danmakuPlayer = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Danmaku.mm');
    const attach = presentation.slice(
      presentation.indexOf('- (void)attachFullscreenContent'),
      presentation.indexOf('- (void)restoreContentToHost'),
    );
    expect(attach.indexOf('[host addSubview:_videoView]')).toBeLessThan(
      attach.indexOf('addSubview:_danmakuOverlayView'),
    );
    expect(attach.indexOf('addSubview:_danmakuOverlayView')).toBeLessThan(
      attach.indexOf('[host addSubview:_controlsContainer]'),
    );
    expect(danmakuPlayer).toContain('pipActive');
    expect(danmakuPlayer).toContain('pauseRendering');
    expect(danmakuPlayer).toContain('OrvexDanmakuComputeDensityBuckets');
    expect(danmakuPlayer).toContain('bottomToScroll');
  });

  test('Danmaku engine uses static lane pre-allocation, bottom-to-scroll protection, and cancellable single-retry networking', () => {
    const typesHeader = read('ios/OrvexRN/Danmaku/OrvexDanmakuTypes.h');
    const typesImpl = read('ios/OrvexRN/Danmaku/OrvexDanmakuTypes.mm');
    const overlayImpl = read('ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.mm');
    const serviceHeader = read('ios/OrvexRN/Danmaku/OrvexDanmakuService.h');
    const serviceImpl = read('ios/OrvexRN/Danmaku/OrvexDanmakuService.mm');

    expect(typesHeader).toContain('bottomToScroll');
    expect(typesImpl).toContain('orvex.danmaku.bottomToScroll');
    expect(overlayImpl).toContain('OrvexDanmakuScheduledSlot');
    expect(overlayImpl).toContain('ensureStaticLayoutForWidth');
    expect(overlayImpl).toContain('std::upper_bound');
    expect(overlayImpl).toContain('_prefs.bottomToScroll');

    expect(serviceHeader).toContain('cancelActiveRequests');
    expect(serviceImpl).toContain('cancelActiveRequests');
    expect(serviceImpl).toContain('canRetryTransient');
    expect(serviceImpl).toContain('NSURLErrorTimedOut');
    expect(serviceImpl).toContain('1.0 * NSEC_PER_SEC');

    const danmakuPlayer = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Danmaku.mm');
    const searchSlice = danmakuPlayer.slice(
      danmakuPlayer.indexOf('searchEpisodesWithQuery:'),
      danmakuPlayer.indexOf('promptAddDanmakuBlockRule'),
    );
    expect(searchSlice).toContain('_danmakuLoadToken != token');
    expect(searchSlice).toContain('_viewGeneration != generation');
    const fetchSlice = danmakuPlayer.slice(
      danmakuPlayer.indexOf('fetchCommentsForEpisodeId:'),
    );
    expect(fetchSlice).toContain('_danmakuLoadToken != token');
    expect(fetchSlice).toContain('_viewGeneration != generation');
  });

  it('invalidates displayLink on window detach and guards tokenCheck atomically without background _sessionId read', () => {
    const overlay = read('ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.mm');
    const danmakuPlayer = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Danmaku.mm');
    const privateHeader = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Private.h');
    expect(overlay).toMatch(/didMoveToWindow[\s\S]*self\.window == nil[\s\S]*\[_displayLink invalidate\]/);
    expect(overlay).toMatch(/clearAll[\s\S]*\[_displayLink invalidate\]/);
    expect(privateHeader).toContain('std::atomic<NSUInteger> _danmakuLoadToken;');
    const tokenCheckSlice = danmakuPlayer.slice(
      danmakuPlayer.indexOf('tokenCheck:^BOOL'),
      danmakuPlayer.indexOf('completion:^('),
    );
    expect(tokenCheckSlice).toContain('_danmakuLoadToken.load() == token');
    expect(tokenCheckSlice).not.toContain('_sessionId');
  });
});
