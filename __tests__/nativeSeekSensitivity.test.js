/* eslint-env node, jest */
const fs = require('fs');
const os = require('os');
const path = require('path');
const {execFileSync} = require('child_process');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');

test('native iPhone horizontal distance maps to 20% per width in both orientations, preserving other devices', () => {
  const source = readNativeComponentsSource();
  const commonMm = readNativeFile('Native/OrvexNativeCommon.mm');
  const target = commonMm.match(/int OrvexGestureSeekTargetMs\([^]*?\n\}/)?.[0];
  expect(target).toBeDefined();
  expect(source).toContain('translation.x, width, UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone);');
  expect(source).toContain('recognizer.state == UIGestureRecognizerStateEnded && (_naturalEndReached || _player.isSeekable)');
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'orvex-seek-sensitivity-'));
  const cases = [
    [720000, 1440000, 400, 400, true, 1008000],
    [720000, 1440000, -400, 400, true, 432000],
    [720000, 1440000, 200, 400, true, 864000],
    [720000, 1440000, 800, 400, true, 1008000],
    [1000, 1440000, -400, 400, true, 0],
    [1439000, 1440000, 400, 400, true, 1440000],
    [720000, 1440000, 850, 850, true, 1008000],
    [720000, 1440000, -850, 850, true, 432000],
    [720000, 1440000, 425, 850, true, 864000],
    [720000, 1440000, 400, 400, false, 810000],
    [720000, 1440000, -400, 400, false, 630000],
    [1000, 0, 400, 400, true, 0],
  ];
  try {
    const cpp = path.join(temp, 'test.cc');
    const binary = path.join(temp, 'test');
    const assertions = cases.map(row => `assert(OrvexGestureSeekTargetMs(${row.slice(0, 5).join(',')}) == ${row[5]});`).join('\n');
    fs.writeFileSync(cpp, `#include <algorithm>\n#include <cmath>\n#include <cassert>\n${target}\nint main(){\n${assertions}\n}\n`);
    execFileSync('c++', ['-std=c++17', '-Wall', '-Wextra', '-Werror', cpp, '-o', binary], {stdio: 'pipe'});
    execFileSync(binary, [], {stdio: 'pipe'});
  } finally {
    fs.rmSync(temp, {recursive: true, force: true});
  }
});
