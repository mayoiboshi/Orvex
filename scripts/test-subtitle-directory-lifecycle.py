#!/usr/bin/env python3
"""macOS Foundation lifecycle integration; no phone, simulator or real media.
Extracts production Objective-C++ methods verbatim. Mock boundaries are documented
in the template: VLC/parser, authenticated folder resolver, UI/event callbacks.
Run: python3 scripts/test-subtitle-directory-lifecycle.py
"""
import argparse, os, pathlib, re, subprocess, uuid
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--coordinator-denial-only", action="store_true",
                    help="assert fail-closed behavior on a host that denies even synthetic coordination")
args = parser.parse_args()
from native_source import read_native_components_implementations

ROOT = pathlib.Path(__file__).resolve().parents[1]
source = read_native_components_implementations(ROOT)
names = ['loadDirectorySubtitle:', 'confirmDirectorySubtitle:', 'rememberSubtitleTrack:',
         'restoreRememberedSubtitleIfReady', 'importExternalSubtitleAtURL:(NSURL *)url directoryScope:',
         'subtitleExternalActionsAllowed', 'finishExternalSubtitleRequest:', 'releaseCurrentMedia',
         'subtitleInventoryParseCompleted']
methods = []
for name in names:
    starts = [m.start() for m in re.finditer(r'^- \([^\n]+', source, re.M)
              if name in m.group()]
    if len(starts) != 1:
        raise RuntimeError(f'Expected one method: {name}: {starts}')
    start = starts[0]
    end = source.index('\n}', source.index('\n{', start)) + 2
    methods.append(source[start:end])
text = '\n\n'.join(methods)
objects = set(re.findall(r'(?<![\w])(_[A-Za-z]\w*)', text))
scalars = set('''_subtitleInventoryResolved _isFullscreen _subtitleSmartMatching _subtitleManualIntent
_subtitleRestorePending _subtitleDirectoryQuarantined _pendingSubtitleRemember _pendingSubtitleRestore
_pendingSubtitleApplied _pendingSubtitleRegistered _subtitlePlaybackPaused _startPositionApplied
_resumeRestoreFailed _resumeManualAwaitingTime _controlsLocked _subtitleDirectoryScanned _subtitleParseRequested
_naturalEndReached _playbackErrorObserved'''.split())
numbers = set('''_viewGeneration _subtitleIntentRevision _pendingSubtitleGeneration _pendingSubtitleIntent
_pendingSubtitlePreviousTrack _sourceOpenRequest _startPositionMs _resumeManualSubmittedAt _resumeSeekAttempts
_resumeLastAttemptAt _resumePausedAt _subtitleParseAttempts _subtitleParseRetryAfter _subtitleParseStartedAt'''.split())
special = {'_pendingSubtitleRequestId':'NSString *', '_subtitleMemoryKey':'NSString *', '_embeddedSubtitleTracks':'NSArray *', '_seekTargetLabel':'FakeView *', '_player':'FakePlayer *', '_props':'std::shared_ptr<const OrvexVLCPlayerProps>',
           '_subtitleDirectoryTracks':'NSMutableDictionary *','_subtitleTrackFiles':'NSMutableDictionary *',
           '_externalSubtitleURLs':'NSMutableArray *', '_endedReplayPositionMs':'NSInteger'}
declarations = []
for name in sorted(objects):
    kind = special.get(name, 'BOOL' if name in scalars else 'double' if name in numbers else 'id')
    declarations.append(f'  {kind} {name};')
template = (ROOT / '__tests__/native/SubtitleDirectoryLifecycle.template.mm').read_text()
code = template.replace('/* IVARS */', '\n'.join(declarations)).replace('/* PRODUCTION_METHODS */', text)
out = ROOT / 'build/subtitle-directory-lifecycle'
out.mkdir(parents=True, exist_ok=True)
(out / 'probe.mm').write_text(code)
(out / 'extracted-methods.mm').write_text(text)
subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-framework','Foundation',
                '-I',str(ROOT / 'ios/OrvexRN'),str(out/'probe.mm'),'-o',str(out/'probe')],check=True)
home = out / ('home-' + str(uuid.uuid4())); home.mkdir()
env = dict(os.environ, CFFIXED_USER_HOME=str(home))
if args.coordinator_denial_only:
    subprocess.run([str(out/'probe'),str(home),'denial'],env=env,check=True,timeout=15)
    raise SystemExit(0)
for mode in ['lifecycle', 'fresh-process']:
    subprocess.run([str(out/'probe'),str(home),mode],env=env,check=True,timeout=30)
print('PASS production-extracted directory/confirm/remember/release/restore; fake VLC/auth/UI, real Foundation async copy/storage; fresh process read')
