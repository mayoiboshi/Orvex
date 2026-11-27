#!/usr/bin/env python3
"""Read-only F2 API audit; no compiler, binary loading, media or dependency edits.
Supply existing stable/modern VLCMediaPlayer.h paths. PASS is header evidence,
not an adapter, ABI compatibility, complete API inventory or runtime acceptance.
"""
import argparse
import hashlib
import json
import pathlib

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--stable-header', type=pathlib.Path, required=True)
p.add_argument('--modern-header', type=pathlib.Path, required=True)
a = p.parse_args()
expected = ['320ef15ca0e2eb45f659f23c52a6f2c2aae84069bd8fe6d6b50d477eabed32e6',
            '7010c45daa767a997c0e52539a2e40bd61cbb2eed03f0516e7dd55b8a4ab51a8']
texts = []
for path, digest in zip([a.stable_header, a.modern_header], expected):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise SystemExit('FAIL: unreviewed header bytes: ' + str(path))
    texts.append(data.decode())
s, m = texts
checks = [
 ('state callback payload changes', 'mediaPlayerStateChanged:(NSNotification *)' in s and 'mediaPlayerStateChanged:(VLCMediaPlayerState)' in m),
 ('Ended is not modern Stopped', 'VLCMediaPlayerStateEnded' in s and 'VLCMediaPlayerStateEnded' not in m),
 ('buffering moves out of state enum', 'VLCMediaPlayerStateBuffering' in s and 'VLCMediaPlayerStateBuffering' not in m and 'mediaPlayerBufferingChanged:' in m),
 ('modern asynchronous stopping state', 'VLCMediaPlayerStateStopping' in m),
 ('aspect ratio ownership/type changes', 'char *videoAspectRatio' in s and 'NSString *videoAspectRatio' in m),
 ('crop setter needs conversion', 'char *videoCropGeometry' in s and 'videoCropGeometry' not in m and 'setCropRatioWithNumerator:' in m),
 ('numeric audio selection removed', 'currentAudioTrackIndex' in s and 'currentAudioTrackIndex' not in m and '*audioTracks' in m),
 ('numeric subtitle selection removed', 'currentVideoSubTitleIndex' in s and 'currentVideoSubTitleIndex' not in m and '*textTracks' in m),
 ('explicit modern subtitle off', 'deselectAllTextTracks' in m),
 ('subtitle delay remains microseconds', all('currentVideoSubTitleDelay' in t and 'microseconds' in t for t in texts)),
 ('modern seek completion reports acceptance', '- (BOOL)jumpWithOffset:(int)interval completion:' in m),
 ('modern track events carry string identities', 'mediaPlayerTrackSelected:' in m and 'selectedId:(NSString *)' in m),
]
from native_source import read_native_components_source

root = pathlib.Path(__file__).resolve().parents[1]
source = read_native_components_source(root)
# Tie migration findings to actual stable consumers, not just unrelated APIs.
for symbol in ['VLCMediaPlayerStateEnded', 'videoCropGeometry', 'videoAspectRatio',
               'currentAudioTrackIndex', 'currentVideoSubTitleIndex', 'currentVideoSubTitleDelay']:
    checks.append(('stable consumer: ' + symbol, symbol in source))
failed = [name for name, ok in checks if not ok]
if failed:
    raise SystemExit('FAIL: ' + ', '.join(failed))
print(json.dumps({'status': 'PASS', 'checks': len(checks), 'headerSHA256': expected,
                  'findings': [name for name, _ in checks],
                  'notTested': ['compilation/linking', 'complete adapter coverage', 'playback', 'PiP', 'codec parity']}, indent=2))
