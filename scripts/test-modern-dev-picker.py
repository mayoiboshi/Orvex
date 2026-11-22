#!/usr/bin/env python3
import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
s=(root/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
a=s.index('- (void)documentPicker:');b=s.index('{',a)+1;depth=1
while depth:
    if s[b]=='{':depth+=1
    elif s[b]=='}':depth-=1
    b+=1
t=(root/'prototypes/modern-rn-dev/PickerHost.template.mm').read_text()
out=root/'build/modern-rn-dev';out.mkdir(parents=True,exist_ok=True)
(out/'picker-host.mm').write_text(t.replace('// PICKER',s[a:b]))
subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-Wall','-Wextra','-Werror','-framework','Foundation',str(out/'picker-host.mm'),'-o',str(out/'picker-host')],check=True)
subprocess.run([str(out/'picker-host')],check=True,timeout=10)
