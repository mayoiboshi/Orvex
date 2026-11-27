/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const trace = read('ios/OrvexRN/OrvexGlassTrace.h') + '\n' + read('ios/OrvexRN/OrvexGlassTrace.mm');
const helper = read('ios/OrvexRN/OrvexMountedGlassView.h') + '\n' + read('ios/OrvexRN/OrvexMountedGlassView.mm');
const native = readNativeComponentsSource();

function withoutDiagnostics(source) {
  let testDepth = 0;
  let depth = 0;
  return source.split('\n').filter(line => {
    if (/^\s*#if/.test(line)) {
      depth++;
      if (/^\s*#if\s+ORVEX_TEST_DIAGNOSTICS\s*$/.test(line)) testDepth = depth;
      return !testDepth;
    }
    if (/^\s*#endif/.test(line)) {
      const include = !testDepth;
      if (depth === testDepth) testDepth = 0;
      depth--;
      return include;
    }
    return !testDepth;
  }).join('\n');
}

test('all diagnostic implementation and call sites compile out of production', () => {
  expect(withoutDiagnostics(trace)).not.toMatch(/NSFileManager|dispatch_async|OrvexGlassTraceRecords|OrvexGlassTrace.json/);
  for (const source of [helper, native]) {
    const production = withoutDiagnostics(source).replace(/#import "OrvexGlassTrace.h"/, '');
    expect(production).not.toMatch(/traceGlassEvent|tracePlayerGlassEvent|setGlassTraceRole|OrvexTraceManagedGlassDescendants|OrvexGlassTraceFlush/);
  }
});

test('ring and off-main atomic writer are bounded and coalesce pending snapshots', () => {
  expect(trace).toContain('OrvexGlassTraceRecords.count >= 128');
  expect(trace).toContain('[OrvexGlassTraceRecords removeObjectAtIndex:0]');
  expect(trace).toContain('pending = [OrvexGlassTraceRecords copy]');
  expect(trace).toContain('if (!start) return');
  expect(trace).toContain('dispatch_async(queue');
  expect(trace).toContain('DISPATCH_QUEUE_SERIAL');
  expect(trace).toContain('NSCachesDirectory');
  expect(trace).toContain('NSDataWritingAtomic');
  expect(trace).toContain('@"schema": @1, @"build": @49');
  expect(trace).not.toMatch(/NSTimer|CADisplayLink|dispatch_after|NSURLSession|NSLog|printf|DocumentDirectory/);
});

test('six whitelisted roles only, with no labels, frame values or identifiers in schema', () => {
  expect(native).toContain('orvex-glass-playlist-search');
  expect(native).toContain('orvex-glass-playlist-filter');
  for (const role of ['Return', 'More', 'Play', 'Fullscreen', 'Search', 'Filter']) {
    expect(native).toContain(`OrvexGlassTrace${role}`);
  }
  const state = helper.slice(helper.indexOf('NSDictionary *state = @{'), helper.indexOf('OrvexGlassTraceAppend(state'));
  expect(state).not.toMatch(/media|session|title|path|nativeId|frame/i);
  expect(state).toContain('@"boundsReady": @(self.bounds.size.width > 0 && self.bounds.size.height > 0)');
  expect(state).toContain('@"effectClass"');
  expect(state).toContain('@"ownerSnapshot": @(owner != nullptr)');
  expect(helper).not.toContain('_glassTraceOwner');
  expect(trace).toContain('never rendered-pixel proof');
});

test('apply/clear deduplication ignores animated alpha and snapshots after barrier refresh', () => {
  const mutation = helper.slice(helper.indexOf('NSDictionary *mutation ='), helper.indexOf('OrvexGlassTraceOwnerState observedOwner'));
  expect(mutation).toContain('@"wanted"');
  expect(mutation).toContain('@"applied"');
  expect(mutation).not.toMatch(/alphaMin|presentationMin|ownerGeneration/);
  expect(helper.indexOf('isEqualToDictionary:mutation')).toBeLessThan(helper.indexOf('for (UIView *view = self;'));
  expect(native).toContain('[owner refreshVisiblePlayerGlassForGeneration:generation];\n#if ORVEX_TEST_DIAGNOSTICS\n    [owner tracePlayerGlassEvent:OrvexGlassTraceBarrierResult]');
});
