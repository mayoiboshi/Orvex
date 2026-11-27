/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const root = path.join(__dirname, '..');
const native = readNativeComponentsSource();
const helper = native.match(/void OrvexConfigureASSFallback\(VLCMedia \*media\)\s*\{([\s\S]*?)\n\}/)?.[1];

test('ASS fallback uses readable bundled font defaults without subtitle or playback mutation', () => {
  expect(helper).toBeDefined();
  for (const token of ['pathForResource:@"NotoSansCJKsc-Regular"', 'ofType:@"otf"', 'inDirectory:@"Fonts"', 'isReadableFileAtPath:fontPath', ':ssa-fontsdir=', ':ssa-fallback-family=Noto Sans CJK SC', ':ssa-fallback-file=']) {
    expect(helper).toContain(token);
  }
  expect(helper).toMatch(/if\s*\(fontPath.length == 0 \|\| !\[NSFileManager.defaultManager isReadableFileAtPath:fontPath\]\) return;/);
  expect(helper).not.toMatch(/addPlaybackSlave|currentVideoSubTitleIndex|force-style|freetype-font|\bseek\b|\bplay\b|\bpause\b|writeTo/);
});

test('fallback is configured once for actual player media before assignment, not thumbnails', () => {
  expect(native.match(/OrvexConfigureASSFallback\(media\);/g)).toHaveLength(1);
  const open = native.slice(native.indexOf('- (void)openResolvedURL:')).split(/\n- \(/)[0];
  expect(open.indexOf('OrvexConfigureASSFallback(media);')).toBeGreaterThan(open.indexOf('VLCMedia *media = [VLCMedia mediaWithURL:url];'));
  expect(open.indexOf('OrvexConfigureASSFallback(media);')).toBeLessThan(open.indexOf('_player.media = media;'));
});

test('bundled Noto and OFL retain exact approved bytes and copyright notice', () => {
  const fontDir = path.join(root, 'ios/OrvexRN/Fonts');
  const hash = name => crypto.createHash('sha256').update(fs.readFileSync(path.join(fontDir, name))).digest('hex');
  expect(hash('NotoSansCJKsc-Regular.otf')).toBe('2c76254f6fc379fddfce0a7e84fb5385bb135d3e399294f6eeb6680d0365b74b');
  expect(hash('NotoSansCJK-OFL.txt')).toBe('6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2');
  expect(fs.readFileSync(path.join(fontDir, 'NOTICE.txt'), 'utf8')).toContain('Copyright 2014-2021 Adobe');
});
