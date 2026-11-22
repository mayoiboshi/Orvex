#!/usr/bin/env python3
"""Host check for the isolated Build 2 ASS display and observation state."""
import pathlib
import re
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
dev = root / 'prototypes/modern-rn-dev'
native = (dev / 'ModernNativePlayer.mm').read_text()
ui = (dev / 'index-ass.js').read_text()
policy = re.search(r'struct OrvexASSDevObservation \{.*?\n\};', native, re.S)[0]

# The test app's exact 16:9 layout avoids VLC's integer fit rounding on
# 1x/2x/3x displays, without relaxing strict compositor geometry for any file.
width, height = map(int, re.search(r'<Player style=\{\{width:(\d+),height:(\d+),alignSelf:\'center\'\}\}', ui).groups())
for scale in (1, 2, 3):
    display_w, display_h = width * scale, height * scale
    fitted_h = 288 * display_w // 512
    assert fitted_h == display_h
    assert display_w * 288 == fitted_h * 512
assert 1320 * 288 != (1320 * 288 // 512) * 512

# Assert the real wiring: terminal records before dropping the witness and
# excludes cleanup-generated adapter revoke/default availability from history.
terminal = native.split('owner.terminal=^', 1)[1].split('[owner start]', 1)[0]
assert terminal.index('rememberStage(view->_assEvidence.stage)') < terminal.index('view->_assEvidence=nil')
assert terminal.index('view->_assEvidence=nil') < terminal.index('view emit:')
assert terminal.index('view->_assFinishedFailure=[view->_assContext firstFailureSnapshot]') < terminal.index('view->_assContext revoke')
assert 'tracks[@"assFirstFailure"]=[_assContext firstFailureSnapshot] ?: _assFinishedFailure;' in native
assert '_assFinishedFailure=nil;' in native and '诊断 ASS-' in ui
assert 'if(!tracks[@"assFirstFailure"] && _assObservation.witnessRevoked)' in native
assert 'tracks[@"assBuild"]=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"];' in native
assert 'Build ${tracks.assBuild}' in ui
live = native.split('- (BOOL)assObservationLive {', 1)[1].split('- (void)emit:', 1)[0]
assert all(f'state==VLCMediaPlayerState{state}' in live for state in ('Opening', 'Playing', 'Paused'))
assert 'Stopped' not in live and 'Stopping' not in live and '_switching' in live
assert 'if([self assObservationLive]) {\n   _assObservation.rememberControl(control);\n   _assObservation.rememberOutput' in native
assert 'if(live)_assObservation.rememberControl(control);' in native and 'recordLiveFailure:live' in native
assert native.count('_assObservation={};') == 2
assert 'view->_assObservation.renderer=YES;' in native
# No fallback to historic availability for the live control.
assert "(pip.available||['starting','active','stopping'].includes(pip.phase))" in ui
assert '不代表小窗已开启' in ui

harness = r'''
int main() {@autoreleasepool {
 OrvexASSDevObservation o;
 assert(o.stage==0 && ![o.snapshot()[@"renderer"] boolValue]);
 o.renderer=YES;
 o.rememberControl(@{@"acknowledged":@YES}); o.rememberOutput(@{@"available":@NO}, NO);
 assert([o.snapshot()[@"renderer"] boolValue] && [o.snapshot()[@"trackACK"] boolValue]);
 assert(o.stage==0 && ![o.snapshot()[@"available"] boolValue]); // ACK is not sufficient.
 o.rememberStage(1); o.rememberStage(2);
 assert(o.stage==2 && ![o.snapshot()[@"available"] boolValue]); // Neither is stage > 0.
 o.rememberOutput(@{@"available":@YES}, NO);
 o.rememberStage(3);
 o.rememberControl(@{@"revoked":@YES}); o.rememberOutput(@{@"available":@NO}, YES);
 o.rememberStage(0);
 assert(o.stage==3 && [o.snapshot()[@"available"] boolValue]);
 assert([o.snapshot()[@"trackACK"] boolValue] && [o.snapshot()[@"trackRevoked"] boolValue] && [o.snapshot()[@"witnessRevoked"] boolValue]);
 o={};
 assert(o.stage==0 && ![o.snapshot()[@"renderer"] boolValue] && ![o.snapshot()[@"trackACK"] boolValue]);
 assert(![o.snapshot()[@"available"] boolValue] && ![o.snapshot()[@"trackRevoked"] boolValue] && ![o.snapshot()[@"witnessRevoked"] boolValue]);
}}
'''

with tempfile.TemporaryDirectory(prefix='orvex-ass-dev-observation-') as tmp:
    src, binary = pathlib.Path(tmp) / 'observation.mm', pathlib.Path(tmp) / 'observation'
    src.write_text('#import <Foundation/Foundation.h>\n' + policy + '\n' + harness)
    subprocess.run(['xcrun', 'clang++', '-std=c++17', '-fobjc-arc', '-Wall', '-Wextra', '-Werror',
                    '-framework', 'Foundation', str(src), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
print('PASS fixed viewport arithmetic, actual native observation accumulation, terminal wiring and live UI gate')
