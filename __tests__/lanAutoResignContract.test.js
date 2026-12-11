/* eslint-env node, jest */
const {execFileSync} = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');

function read(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

describe('dual-app bundle identifiers & LAN auto-resign contracts', () => {
  test('Xcode Test uses dev.orvex.orvex.rn.test while Debug/Release keep dev.orvex.orvex.rn', () => {
    const pbx = read('ios/OrvexRN.xcodeproj/project.pbxproj');
    const testBlock = pbx.match(/00E356ED1AD99517003FC891 \/\* Test \*\/ = \{[\s\S]*?name = Test;\s*\};/);
    const releaseBlock = pbx.match(/13B07F951A680F5B00A75B9A \/\* Release \*\/ = \{[\s\S]*?name = Release;\s*\};/);
    expect(testBlock).not.toBeNull();
    expect(releaseBlock).not.toBeNull();
    expect(testBlock[0]).toContain('PRODUCT_BUNDLE_IDENTIFIER = dev.orvex.orvex.rn.test;');
    expect(releaseBlock[0]).toContain('PRODUCT_BUNDLE_IDENTIFIER = dev.orvex.orvex.rn;');
  });

  test('Makefile separates BUNDLE_ID_TEST/BUNDLE_ID_PROD and excludes unavailable devices', () => {
    const mk = read('Makefile');
    expect(mk).toContain('BUNDLE_ID_PROD := dev.orvex.orvex.rn');
    expect(mk).toContain('BUNDLE_ID_TEST := dev.orvex.orvex.rn.test');
    expect(mk).toContain('!/unavailable/');
    expect(mk).toContain('PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_TEST)');
    expect(mk).toContain('PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_PROD)');
    expect(mk).toContain('--save-snapshot test');
    expect(mk).toContain('--save-snapshot prod');
  });

  test('resign-lan.sh and install-lan-resign-agent.sh are executable and pass bash -n', () => {
    for (const rel of ['scripts/resign-lan.sh', 'scripts/install-lan-resign-agent.sh']) {
      const full = path.join(ROOT, rel);
      expect(fs.existsSync(full)).toBe(true);
      fs.accessSync(full, fs.constants.X_OK);
      execFileSync('bash', ['-n', full], {stdio: 'pipe'});
    }
  });

  test('resign scripts brace variables before non-ASCII characters for macOS Bash 3.2', () => {
    const unbracedBeforeNonAscii = /\$[A-Za-z_][A-Za-z0-9_]*[^\x20-\x7e\t\r\n]/;
    for (const rel of ['scripts/resign-lan.sh', 'scripts/install-lan-resign-agent.sh']) {
      expect(read(rel)).not.toMatch(unbracedBeforeNonAscii);
    }
  });

  test('resign-lan.sh prefixes daemon logs with timestamps and displays recent logs in status', () => {
    const script = read('scripts/resign-lan.sh');
    expect(script).toContain("date '+%Y-%m-%d %H:%M:%S'");
    expect(script).toContain('最近巡检日志');
  });
});
