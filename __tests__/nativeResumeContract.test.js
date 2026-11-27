/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const commonMm = readNativeFile('Native/OrvexNativeCommon.mm');
const playerMm = readNativeFile('Player/RCTOrvexVLCPlayer.mm');
const restore = source.slice(source.indexOf('- (void)advanceResumeRestoreObservedAt:'), source.indexOf('- (void)beginSeeking\n'));
const method = name => source.slice(source.indexOf(`- (void)${name}`, source.indexOf('@implementation RCTOrvexVLCPlayer'))).split(/\n- \(/)[0];
// Native source contracts, not a real VLC resume reproduction or device acceptance.
test('resume waits for seekable positive-length playing input and is bounded', () => {
  expect(restore).toContain('!_player.isPlaying||!_player.isSeekable||duration<=0');
  expect(restore).toContain('_resumeSeekAttempts>=3');
  expect(restore).toContain('now-_resumeLastAttemptAt<1.0');
  expect(restore).toContain('now-_resumeRestoreStartedAt>=8.0');
  expect(restore).toContain('MIN(_startPositionMs,MAX(0,(int)duration-1))');
  expect(restore).toContain('_player.position=(float)((double)_resumeTargetMs/(double)duration)');
  expect(restore).not.toMatch(/\[_player (?:play|pause|stop)\]/);
});
test('captured real time confirms reached targets without an upper tolerance cutoff', () => {
  expect(restore).toContain('OrvexResumeObservationDecision(_resumeTargetMs');
  expect(restore).toContain('observation == OrvexResumeObservation::Confirmed');
  expect(restore).toContain('if (observation == OrvexResumeObservation::AwaitTime) return;');
  expect(restore).not.toContain('labs(actual-_resumeTargetMs)');
  expect(restore.indexOf('_startPositionApplied=YES')).toBeLessThan(restore.indexOf('_player.position='));
  const state = method('mediaPlayerStateChanged:');
  const stateBody = method('processObservedPlaybackState:');
  expect(state).toContain('[strongSelf processObservedPlaybackState:observedState]');
  expect(stateBody).not.toContain('_startPositionApplied = YES');
  expect(stateBody).toContain('[self advanceResumeRestoreObservedAt:0 position:0]');
  const time = method('mediaPlayerTimeChanged:');
  const timeBody = method('processObservedTimeAt:');
  expect(time).toContain('generation==strongSelf->_viewGeneration');
  expect(time).toContain('[sessionId isEqual:strongSelf->_sessionId]');
  expect(time).toContain('source == strongSelf->_player');
  expect(time).toContain('[strongSelf processObservedTimeAt:observedAt position:observedPosition playing:playingAtCallback]');
  expect(timeBody).toContain('[self advanceResumeRestoreObservedAt:observedAt position:position]');
  expect(time.indexOf('NSInteger observedPosition=MAX(0,source.time.intValue)')).toBeLessThan(time.indexOf('dispatch_async'));
});
test('all emitted checkpoint-bearing frames retain actual position but gate duration', () => {
  for (const name of ['emitEvent:', 'emitControlEvent:', 'emitTrackSnapshot', 'emitFullscreenChanged:', 'emitDisplayLevelChanged:']) {
    const body = method(name);
    expect(body).toContain('NSInteger position = MAX(0, _player.time.intValue)');
    expect(body).toContain('NSInteger duration = [self checkpointDuration]');
    expect(body).not.toContain('position = _startPositionMs');
  }
  expect(source).toContain('if(_resumeManualAwaitingTime || (_startPositionMs>0 && !_startPositionApplied)) return 0');
});
test('pause suspends writes; errors protect checkpoint but definitive EOF completes resume', () => {
  expect(restore.indexOf('_player.state==VLCMediaPlayerStatePaused')).toBeLessThan(restore.indexOf('_player.position='));
  expect(restore).toContain('_resumeRestoreStartedAt+=now-_resumePausedAt');
  const stateBody = method('processObservedPlaybackState:');
  expect(stateBody.match(/_resumeRestoreFailed=!self->_startPositionApplied/g)).toHaveLength(1);
  const ended = stateBody.split('case VLCMediaPlayerStateEnded:')[1].split('case VLCMediaPlayerStateStopped:')[0];
  expect(ended).toContain('[self completeNaturalPlaybackEnd]');
  const naturalEnd = method('completeNaturalPlaybackEnd');
  expect(naturalEnd).toContain('_naturalEndReached=YES');
  expect(naturalEnd).toContain('_startPositionApplied=YES; self->_startPositionMs=0');
  expect(naturalEnd).toContain('_resumeManualAwaitingTime=NO');
  expect(method('releaseCurrentMedia')).toContain('_startPositionApplied=YES; _startPositionMs=0');
});
test('explicit valid user seeking supersedes resume without delayed seek timers', () => {
  expect(method('skipBy:')).toContain('[self cancelPendingResumeForManualSeek]');
  expect(method('seekToValue:')).toContain('[self cancelPendingResumeForManualSeek]');
  expect(source).toContain('recognizer.state == UIGestureRecognizerStateEnded && (_naturalEndReached || _player.isSeekable)');
  expect(source).toMatch(/\[self cancelPendingResumeForManualSeek\];[\s\S]{0,240}_player\.time/);
  expect(restore).not.toMatch(/dispatch_after|scheduledTimer/);
  expect(method('refreshProgress')).toContain('[self advanceResumeRestoreObservedAt:0 position:0]');
});

test('manual override retains protection until a later real playing time event', () => {
  expect(method('cancelPendingResumeForManualSeek')).toContain('_resumeManualAwaitingTime=_resumeManualAwaitingTime ||');
  expect(restore).toContain('observedAt>=_resumeManualSubmittedAt && observedAt>0 && _player.isPlaying');
  for (const body of [method('skipBy:'), method('seekToValue:')]) {
    expect(body.indexOf('_resumeManualSubmittedAt=CACurrentMediaTime()')).toBeGreaterThan(body.indexOf('_player.position ='));
  }
});


test('startup alone treats sub-second bookmarks as from-start without resume retries', () => {
  expect(source).toContain('static constexpr int OrvexMinimumStartupResumeMs = 1000;');
  expect(source).toContain('return requestedPositionMs >= OrvexMinimumStartupResumeMs ? requestedPositionMs : 0;');
  const open = method('openResolvedURL:');
  expect(open).toContain('_startPositionMs = OrvexStartupResumePositionMs(startPositionMs);');
  expect(open).toContain('_startPositionApplied = (_startPositionMs == 0);');
  expect(restore).toContain('if(_startPositionApplied||_resumeRestoreFailed||_startPositionMs<=0');
  // Keep the policy out of user-directed scrubbing and skip commands.
  for (const name of ['skipBy:', 'seekToValue:', 'cancelPendingResumeForManualSeek']) {
    expect(method(name)).not.toContain('OrvexStartupResumePositionMs');
  }
  expect((commonMm + '\n' + playerMm).match(/OrvexStartupResumePositionMs\(/g)).toHaveLength(2);
});


test('actual C++ resume policy handles overshoot, cached observations and retry boundaries', () => {
  const os = require('os');
  const {execFileSync} = require('child_process');
  const enumDecl = source.match(/enum class OrvexResumeObservation[^;]+;/)?.[0];
  const fnImpl = commonMm.match(/OrvexResumeObservation OrvexResumeObservationDecision\([^]*?\n\}/)?.[0];
  const policy = enumDecl && fnImpl ? `${enumDecl}\n${fnImpl}` : undefined;
  expect(policy).toBeDefined();
  // target, tolerance, attempts, observed time, last seek time, captured position,
  // current cached position, expected: Pending=0 / AwaitTime=1 / Confirmed=2.
  const cases = [
    [2000, 150, 1, 11, 10, 3000, 3000, 2], // recorded 2s -> 3s must not rewind
    [2000, 150, 2, 12, 11, 4000, 4000, 2],
    [2000, 150, 1, 11, 10, 1850, 1850, 2],
    [2000, 150, 1, 11, 10, 1849, 1849, 0], // really below target can retry
    [2000, 150, 1, 0, 10, 0, 3000, 1], // timer readback cannot confirm
    [2000, 150, 1, 0, 10, 0, 1850, 1],
    [2000, 150, 1, 0, 10, 0, 1849, 0],
    [2000, 150, 1, 9, 10, 3000, 0, 0], // pre-seek queued event is stale
    [2000, 150, 1, 9, 10, 3000, 3000, 1],
    [2000, 150, 0, 10, 0, 3000, 3000, 2], // already reached before first seek
    [2000, 150, 0, 10, 0, 2000, 2000, 2],
    [2000, 150, 0, 10, 0, 1999, 1999, 0], // initial needs actual target
    [2000, 150, 0, 0, 0, 0, 3000, 1],
    [2000, 150, 1, 11, 10, 1800, 3000, 1], // no confirmation from later cached value
    [60000, 1500, 1, 11, 10, 58500, 58500, 2],
    [60000, 1500, 1, 11, 10, 58499, 58499, 0],
    [2000, 150, 1, 11, 10, 0, 0, 0],
    [0, 150, 0, 11, 0, 1000, 1000, 0],
  ];
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'orvex-resume-policy-'));
  try {
    const file = path.join(temporary, 'policy.cpp');
    const checks = cases.map((row, i) => `if (static_cast<int>(OrvexResumeObservationDecision(${row.slice(0, 7).join(',')})) != ${row[7]}) { fprintf(stderr,"case ${i} failed\\n"); return 1; }`).join('\n');
    fs.writeFileSync(file, `#include <algorithm>\n#include <cstdio>\n${policy}\nint main() {\n${checks}\nreturn 0;\n}`);
    const binary = path.join(temporary, 'policy');
    execFileSync('c++', ['-std=c++17', '-Wall', '-Wextra', '-Werror', file, '-o', binary], {stdio: 'pipe'});
    execFileSync(binary, [], {stdio: 'pipe'});
  } finally {
    fs.rmSync(temporary, {recursive: true, force: true});
  }
});
