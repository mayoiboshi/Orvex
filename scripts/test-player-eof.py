#!/usr/bin/env python3
"""Production-extracted native EOF/resume control flow, fake VLC/UI only. No device."""
import pathlib,re,subprocess
from native_source import read_native_components_implementations, read_native_components_source, read_native_file
root=pathlib.Path(__file__).resolve().parents[1]
full_source=read_native_components_source(root)
s=read_native_components_implementations(root)
names=['mediaPlayerStateChanged:', 'mediaPlayerTimeChanged:', 'completeNaturalPlaybackEnd', 'processObservedPlaybackState:', 'processObservedTimeAt:', 'advanceResumeRestoreObservedAt:', 'checkpointDuration', 'refreshProgress', 'togglePlaybackWithRequestedAction', 'stageEndedReplayPosition:', 'skipBy:']
methods=[]
for name in names:
 m=list(re.finditer(r'^- \([^\n]+\)'+re.escape(name)+r'[^\n]*\n\{',s,re.M));assert len(m)==1,name
 a=m[0].start();b=s.index('\n}',m[0].end())+2;methods.append(s[a:b])
# Preserve actual command JSON/admission/queued dispatch and playPause branch;
# unrelated subtitle/volume commands are excluded from this focused host harness.
command_start=s.index('- (void)applyControlCommand:')
command_prefix=s[command_start:s.index('    if ([type isEqualToString:@"subtitleDirectoryInvalidate"])',command_start)]
branch_start=s.index('    if ([type isEqualToString:@"playPause"])',command_start)
branch_end=s.index('    if ([type isEqualToString:@"systemVolume"]',branch_start)
methods.append(command_prefix+s[branch_start:branch_end]+'  });\n}')
text='\n\n'.join(methods)
common_mm=read_native_file(root,'Native/OrvexNativeCommon.mm')
fn_start=common_mm.index('OrvexResumeObservation OrvexResumeObservationDecision(')
fn_end=common_mm.index('\n}',fn_start)+2
policy='enum class OrvexResumeObservation { Pending, AwaitTime, Confirmed };\n'+common_mm[fn_start:fn_end]
bools=set('''_naturalEndReached _playbackErrorObserved _startPositionApplied _resumeRestoreFailed _resumeManualAwaitingTime _isSeeking _isFullscreen _gestureTemporaryRateActive _phonePauseRequested'''.split())
nums=set('''_lastControlRequestId _viewGeneration _endedReplayPositionMs _startPositionMs _resumeSeekAttempts _resumeTargetMs _gestureAxis'''.split())
times=set('''_resumeManualSubmittedAt _resumeRestoreStartedAt _resumeLastAttemptAt _resumePausedAt _lastProgressEvent _preferredRate'''.split())
objects=set(re.findall(r'(?<![\w])(_[A-Za-z]\w*)',text))
special={'_player':'VLCMediaPlayer *','_tapFeedbackPolicy':'FakeTapPolicy','_sessionId':'NSString *', '_pausedSeekTargetMs':'NSNumber *'}
for x in ['_timeLabel','_durationLabel','_seekTargetLabel','_titleLabel','_timeline']:special[x]='FakeControl *'
vars='\n'.join(' '+special.get(x,'BOOL' if x in bools else 'NSInteger' if x in nums else 'double' if x in times else 'id')+' '+x+';' for x in sorted(objects))
template=(root/'__tests__/native/PlayerEOF.template.mm').read_text()
out=root/'build/player-eof';out.mkdir(parents=True,exist_ok=True)
(out/'probe.mm').write_text(template.replace('// POLICY',policy).replace('// IVARS',vars).replace('// METHODS',text))
# Supplemental source wiring checks: terminal guard, latch reset only at session boundaries.
assert 'if (_naturalEndReached && ![type isEqualToString:@"ended"]) return;' in s
assert 'if ((_naturalEndReached || _player.isSeekable) && _player.media.length.intValue > 0) {' in s
assert s.count('_naturalEndReached = NO; _playbackErrorObserved = NO; _endedReplayPositionMs = 0;')==2
subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-framework','Foundation',str(out/'probe.mm'),'-o',str(out/'probe')],check=True)
subprocess.run([str(out/'probe')],check=True,timeout=10)
