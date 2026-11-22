#!/usr/bin/env python3
"""Pinned one-file replay; preserve older witness, renderer and app artifacts."""
import hashlib
import json
import pathlib
import re
import subprocess

r = pathlib.Path(__file__).resolve().parents[1]
d = r / 'prototypes/modern-compositor/mux-timeline'
old = r / 'build/ass-first-failure'
startup = r / 'build/ass-startup-gate'
out = r / 'build/ass-mux-timeline'
patch = d / '0016-ass-mux-timeline.patch'
manifest = d / 'manifest.json'
m = json.loads(manifest.read_text())
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch) == m['patchSHA256']
n = 'witness/OrvexASSWitness.mm'
source = out / n
source.parent.mkdir(parents=True, exist_ok=True)
assert sha(old / n) == m['baseSHA256']
source.write_bytes((old / n).read_bytes())
subprocess.run(['patch','--batch','--fuzz=0','-p1','-i',str(patch)],cwd=out,check=True)
assert sha(source) == m['patchedSHA256']

# Derive the clock shift directly from the exact fixture's Matroska track
# fields, not ffprobe's display timestamps or a particular device screenshot.
fixture = r / 'build/selected-ass-fixture-v1/final/single-ass-qa.mkv'
assert sha(fixture) == 'e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2'
data = fixture.read_bytes()
def vint(i, keep):
    size = next(k for k in range(1, 9) if data[i] & (1 << (8-k)))
    value = int.from_bytes(data[i:i+size],'big')
    return (value if keep else value & ((1 << (7*size))-1)), i+size
def entries(start,end):
    while start < end:
        key,i = vint(start, True)
        size,i = vint(i, False)
        assert i+size <= end
        yield key,i,i+size
        start=i+size
    assert start==end
def one(start,end,key):
    [(a,b)]=[(a,b) for k,a,b in entries(start,end) if key==k]
    return a,b
track_range=one(*one(0,len(data),0x18538067),0x1654AE6B)
delay={}
for k,a,b in entries(*track_range):
    if k != 0xae:
        continue
    fields={k:data[x:y] for k,x,y in entries(a,b)}
    delay[int.from_bytes(fields[0xd7],'big')]=int.from_bytes(fields.get(0x56aa,b''),'big')
assert delay=={1:0,2:21333333,3:0}
shift=max(delay.values())//1000
assert re.search(r'AssetTickOrigin=1\+'+str(shift)+r';',source.read_text())

old_receipt=old/'receipt.json'
command=next(c for c in json.loads(old_receipt.read_text())['commands'] if str(old/n) in c)
cmd=[str(source) if a==str(old/n) else a for a in command]
obj=out/'OrvexASSWitness.o'
cmd[cmd.index('-o')+1]=str(obj)
subprocess.run(cmd+['-DORVEX_ASS_MUX_TIMELINE=1'],check=True,timeout=60)
off=[x for x in cmd if x!='-c']
i=off.index('-o');del off[i:i+2]
subprocess.run(off+['-DORVEX_ASS_MUX_TIMELINE=0','-fsyntax-only'],check=True,timeout=60)
template=old/'host.mm'
src=template.read_text().split('typedef int64_t vlc_tick_t;')[0]
src='#import <objc/runtime.h>\n'+src.replace('OrvexASSFirstFailure.inc','OrvexASSFirstFailure.h')
# Real CoreVideo-backed test pixels; no IOSurface is required by this witness.
src=src.replace('(__bridge CFDictionaryRef)@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}}','NULL')
src=src.replace('static void send(','static BOOL send(').replace('];drain();}','];drain();return ok;}').replace('[o.publisher submitSample:s','BOOL ok=[o.publisher submitSample:s')
host_input=d/'TimelineHost.inc'
host_file=out/'host.mm'
host_file.write_text(src+'\n'+host_input.read_text())
compositor=r/'prototypes/modern-compositor'
incs=[startup/'publisher',compositor/'diagnostics',compositor/'witness',compositor/'owned-publication',
      compositor/'fallback',r/'prototypes/modern-rn-adapter',r/'prototypes/modern-rn-adapter/renderer']
publisher=startup/'publisher/OrvexComposedPublisher.mm'
owned=compositor/'owned-publication/OrvexOwnedComposition.mm'
host_cmd=['xcrun','clang++','-std=c++17','-fobjc-arc','-O2','-Wall','-Wextra','-Werror','-Wno-incomplete-implementation',
     '-DORVEX_PIP_HOST_TEST=1','-DORVEX_PUBLISHER_HOST=1','-DORVEX_FALLBACK_HOST=1',
     '-DORVEX_ASS_FIXTURE_WITNESS=1','-DORVEX_ASS_FIRST_FAILURE=1','-DORVEX_ASS_MUX_TIMELINE=1']
host_cmd+=['-I'+str(p) for p in incs]+[str(p) for p in (host_file,source,publisher,owned)]
for f in ['Foundation','CoreFoundation','CoreMedia','CoreVideo','CoreGraphics']:
    host_cmd+=['-framework',f]
host_cmd+=['-o',str(out/'host')]
subprocess.run(host_cmd,check=True,timeout=60)
run=subprocess.run([str(out/'host')],capture_output=True,text=True,timeout=60)
print(run.stdout+run.stderr,end='')
run.check_returncode()
files=[patch,manifest,source,fixture,old_receipt,template,host_input,host_file,publisher,owned,pathlib.Path(__file__)]
(out/'receipt.json').write_text(json.dumps({'result':run.stdout,'delayNS':delay,'shiftUS':shift,
    'command':cmd+['-DORVEX_ASS_MUX_TIMELINE=1'],'hostCommand':host_cmd,
    'hashes':{str(p.relative_to(r)):sha(p) for p in files},
    'objects':{obj.name:sha(obj)},'appBuilt':False,'installed':False},indent=2)+'\n')
