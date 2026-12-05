/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('native remote stream & external subtitle contracts', () => {
  test('RCTOrvexVLCPlayer opens http/https direct streams safely with network caching', () => {
    const player = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    expect(player).toContain('hasPrefix:@"http://"');
    expect(player).toContain('hasPrefix:@"https://"');
    expect(player).toContain('if (url.isFileURL)');
    expect(player).toContain(':network-caching=1500');
  });

  test('RCTOrvexVLCPlayer accepts addRemoteSubtitles command and mounts HTTP subtitle slaves', () => {
    const player = read('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    expect(player).toContain('addRemoteSubtitles');
    expect(player).toContain('addPlaybackSlave:subUrl type:VLCMediaPlaybackSlaveTypeSubtitle');
  });
});
