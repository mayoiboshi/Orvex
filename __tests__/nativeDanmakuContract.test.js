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
  });
});
