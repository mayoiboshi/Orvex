#!/usr/bin/env python3
"""Run after prepare-modern-stopping-patch.py. Actual patched callback, fake SDK."""
import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'build/modern-stopping-patch'
s=(out/'Sources/Playback/VLCMediaPlayer.m').read_text()
start=s.index('static void HandleMediaPlayerStopping(')
end=s.index('static void HandleMediaInstanceStateChanged(',start)
assert '.on_media_stopping = HandleMediaPlayerStopping,' in s
assert '.on_state_changed = HandleMediaInstanceStateChanged,' in s
playStart=s.index('- (void)playWithCompletion:')
playEnd=s.index('- (void)play\n{',playStart)
h=(root/'prototypes/modern-rn-adapter/wrapper/StoppingCallbackHost.template.mm').read_text()
(out/'callback-host.mm').write_text(h.replace('// CALLBACK',s[start:end]).replace('// PLAY',s[playStart:playEnd]))
subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation','-framework','CoreFoundation',str(out/'callback-host.mm'),'-o',str(out/'callback-host')],check=True)
subprocess.run([str(out/'callback-host')],check=True,timeout=10)
