#!/usr/bin/env python3
"""Replay fixture-only diagnostic sources. Compile only with explicit --compile."""
import argparse
import hashlib
import json
import pathlib
import re
import shlex
import subprocess

p=argparse.ArgumentParser()
p.add_argument('--compile',action='store_true')
args=p.parse_args()
r=pathlib.Path(__file__).resolve().parents[1]
d=r/'prototypes/modern-compositor/fixture-trace'
old=r/'build/ass-chroma-left-pair'
out=r/'build/ass-fixture-trace'
vlc=r.parent/'Orvex_RN_pip_p0/build/final-isolated-build-20261118/vlc'
engine=vlc/'build-iphoneos-arm64/build'
renderer='modules/video_output/apple/VLCSampleBufferDisplay.m'
decoder='modules/codec/libass.c'
patch=d/'0017-ass-fixture-trace.patch'
manifest=d/'manifest.json'
m=json.loads(manifest.read_text())
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(patch)==m['patchSHA256']
for src,path in ((renderer,old/renderer),(decoder,vlc/decoder)):
    assert sha(path)==m['base'][src]
    q=out/src
    q.parent.mkdir(parents=True,exist_ok=True)
    q.write_bytes(path.read_bytes())
subprocess.run(['patch','--batch','--fuzz=0','-p1','-i',str(patch)],cwd=out,check=True)
for n,h in m['patched'].items():
    assert sha(out/n)==h
ss=(out/decoder).read_text(); rr=(out/renderer).read_text()
assert '#define ORVEX_ASS_FIXTURE_TRACE 0' in ss
assert 'add_integer(ORVEX_ASS_TRACE_OPTION, 0,' in ss
assert 'var_InheritInteger( p_dec, ORVEX_ASS_TRACE_OPTION )' in ss
assert 'p_sys->p_track->n_events-trace_before' in ss
assert len(re.findall(r'vlc_mutex_unlock\( &p_sys->lock \);\s*#if ORVEX_ASS_FIXTURE_TRACE\s*OrvexASSNoteTrace\(trace_token, OrvexASSTraceASSImages',ss))==3
prep=rr[rr.index('static void Prepare ('):].split('static void Display(')[0]
assert prep.index('OrvexASSNoteTrace') < prep.index('RenderPicture')
assert 'conformsToProtocol:@protocol(OrvexASSFixtureTraceContextToken)' in rr
assert 'traceSys->_orvexASSTraceToken' in prep and 'isRevoked' not in prep
assert all(k in prep for k in ['TracePrepareNull','TracePrepareEmpty','TracePrepareNonempty'])
assert not any(k in patch.read_text() for k in ['+        msg_Dbg','LLog','pathForResource'])
print('PASS exact patched diagnostic source contract; original sources untouched')
if not args.compile:
    raise SystemExit(0)

base_receipt=old/'receipt.json'
receipt=json.loads(base_receipt.read_text())
renderer_base=next(x for x in receipt['commands'] if str(old/renderer) in x)
render_cmd=[str(out/renderer) if x==str(old/renderer) else x for x in renderer_base]
renderer_obj=out/'samplebufferdisplay-ass.o'
render_cmd[render_cmd.index('-o')+1]=str(renderer_obj)
render_cmd+=['-I'+str(d),'-DORVEX_ASS_FIXTURE_TRACE=1']
# Use the exact known module identifiers and frozen compilation flags; avoid
# running make/libtool or touching the original object/dependency outputs.
makefile=engine/'modules/Makefile'
make=makefile.read_text()
def field(key):
    return re.search('^'+re.escape(key)+r' = (.*)$',make,re.M)[1].strip()
def macflags(key):
    value=field(key).replace('$(top_srcdir)',str(vlc)).replace('$(top_builddir)',str(engine))
    assert '$(' not in value,(key,value)
    return shlex.split(value)
assert 'am__append_3 = -DMODULE_NAME=$(MODULE_FULLNAME)' in make
assert '#am__append_2 = -DVLC_DYNAMIC_PLUGIN' in make
assert '#am__append_4 = -DVLC_PARTIAL_LINKING' in make
assert not field('CPPFLAGS_libass') and not field('AM_CFLAGS')
base_obj=engine/'modules/codec/liblibass_plugin_la-libass.o'
assert sha(base_obj)=='d654958eb922a49362e21e85cede8021131c668b5d77c0023e440082483a2b68'
decoder_obj=out/base_obj.name
decoder_cmd=[field('CC'),*macflags('DEFS'),'-I'+str(engine/'modules'),'-I'+str(vlc/'modules'),
    '-I'+str(engine),'-DMODULE_STRING="libass"','-DMODULE_NAME=codec_liblibass',
    '-I'+str(vlc/'modules/access'),'-I'+str(vlc/'modules/codec'),*macflags('CPPFLAGS'),
    *macflags('LIBASS_CFLAGS'),*macflags('CFLAGS'),'-I'+str(d),'-DORVEX_ASS_FIXTURE_TRACE=1',
    '-c',str(out/decoder),'-o',str(decoder_obj)]
for cmd,obj in ((render_cmd,renderer_obj),(decoder_cmd,decoder_obj)):
    run=subprocess.run(cmd,capture_output=True,text=True,timeout=90)
    (out/(obj.name+'.log')).write_text(run.stdout+run.stderr)
    if run.returncode:
        print(run.stderr)
        run.check_returncode()
    off=[a for a in cmd if a!='-c' and a!='-DORVEX_ASS_FIXTURE_TRACE=1']
    i=off.index('-o');del off[i:i+2]
    off+=['-DORVEX_ASS_FIXTURE_TRACE=0','-fsyntax-only']
    subprocess.run(off,check=True,timeout=90,capture_output=True)
dec_nm=subprocess.check_output(['xcrun','nm',str(decoder_obj)],text=True)
ren_nm=subprocess.check_output(['xcrun','nm',str(renderer_obj)],text=True)
assert ' T _vlc_entry__codec_liblibass\n' in dec_nm
assert ' U _OrvexASSNoteTrace\n' in dec_nm
assert ' T _OrvexASSNoteTrace\n' in ren_nm
assert '_OBJC_CLASS_$_OrvexASSFixtureTraceRegistry' in ren_nm
host=d/'TraceHost.m'
host_cmd=['xcrun','clang','-fobjc-arc','-Wall','-Wextra','-Werror','-I'+str(d),
    '-framework','Foundation',str(host),'-o',str(out/'host')]
subprocess.run(host_cmd,check=True,timeout=30)
result=subprocess.check_output([str(out/'host')],text=True,timeout=40)
print(result,end='')
files=[patch,manifest,d/'OrvexASSFixtureTrace.h',d/'OrvexASSFixtureTrace.inc',
    host,base_receipt,base_obj,makefile,out/decoder,out/renderer,pathlib.Path(__file__)]
(out/'receipt.json').write_text(json.dumps({'result':result,'commands':[render_cmd,decoder_cmd],
    'hostCommand':host_cmd,'hashes':{str(path):sha(path) for path in files},
    'objects':{o.name:sha(o) for o in (renderer_obj,decoder_obj)},
    'appBuilt':False,'installed':False},indent=2)+'\n')
