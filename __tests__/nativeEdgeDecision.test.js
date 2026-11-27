/* eslint-env node, jest */
const fs = require('fs');
const os = require('os');
const path = require('path');
const {execFileSync} = require('child_process');

const {readNativeComponentsSource} = require('../scripts/readNativeSource');

// Execute the actual pure production predicate, not a JS reimplementation.
// This C harness deliberately does NOT test UIKit recognition/animation or VLC.
test('production native finish predicate covers completion, reversal, flick and vertical rejection', () => {
  const source = readNativeComponentsSource();
  const predicate = source.match(/static BOOL OrvexEdgeShouldFinish\([^]*?\n\}/)?.[0];
  expect(predicate).toBeDefined();
  expect(source).toContain('BOOL finish=OrvexEdgeShouldFinish(progress,_edgePeak,translation.x,translation.y,velocity.x)');
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'orvex-edge-predicate-'));
  const cases = [
    [0, 0, 0, 0, 0, 0],
    [0.2, 0.2, 78, 0, 0, 0], // short slow drag cancels
    [0.4, 0.4, 156, 0, 0, 1], // distance boundary
    [0.6, 0.6, 234, 0, 10, 1],
    [0.45, 0.65, 175, 0, 0, 0], // cross threshold then retreat, even stopped
    [0.65, 0.65, 253, 0, -101, 0], // recent deliberate backward motion
    [0.1, 0.1, 39, 0, 900, 0], // fast touch still needs minimum travel
    [0.11, 0.11, 40, 0, 650, 1],
    [0.11, 0.11, 40, 0, 649, 0],
    [0.5, 0.5, 195, 220, 900, 0], // vertical intent wins
    [0.5, 0.5, 195, -220, 900, 0],
    [0.2, 0.5, 78, 0, 900, 0], // reversal veto wins over fast finish
  ];
  try {
    const file = path.join(temporary, 'decision.c');
    fs.writeFileSync(file, `#include <math.h>\n#include <stdio.h>\ntypedef double CGFloat;\ntypedef int BOOL;\n#define MAX(a,b) ((a)>(b)?(a):(b))\n${predicate}\nint main(void) {\n${cases.map((row, i) => `if (OrvexEdgeShouldFinish(${row.slice(0, 5).join(',')}) != ${row[5]}) { fprintf(stderr,"case ${i} failed\\n"); return 1; }`).join('\n')}\nreturn 0;\n}`);
    const binary = path.join(temporary, 'decision');
    execFileSync('cc', ['-std=c11', '-Wall', '-Wextra', '-Werror', file, '-lm', '-o', binary], {stdio: 'pipe'});
    execFileSync(binary, [], {stdio: 'pipe'});
  } finally {
    // Only our freshly created tiny test harness, never project/device data.
    fs.rmSync(temporary, {recursive: true, force: true});
  }
});
