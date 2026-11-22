#!/usr/bin/env python3
"""Validate and replay two-file wrapper patch into ignored build output only.
Never edits input wrapper/framework, links a binary, or downloads dependencies.
"""
import argparse, hashlib, json, pathlib, subprocess
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--wrapper',type=pathlib.Path,required=True)
p.add_argument('--framework',type=pathlib.Path,required=True)
a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[1]
patchdir=root/'prototypes/modern-rn-adapter/wrapper'
manifest=json.loads((patchdir/'manifest.json').read_text())
patch=patchdir/'0001-stopping-reason-delegate.patch'
if hashlib.sha256(patch.read_bytes()).hexdigest()!=manifest['patchSHA256']:
    raise SystemExit('Unreviewed patch bytes')
out=root/'build/modern-stopping-patch'
original=a.framework/'Headers/VLCMediaPlayer.h'
if hashlib.sha256(original.read_bytes()).hexdigest()!=manifest['sourceSHA256']['Headers/Public/Playback/VLCMediaPlayer.h']:
    raise SystemExit('Unreviewed framework public header')
# Validate all inputs BEFORE writing a reviewed source-only scratch copy.
for rel,sha in manifest['sourceSHA256'].items():
    if hashlib.sha256((a.wrapper/rel).read_bytes()).hexdigest()!=sha:
        raise SystemExit('Unreviewed wrapper source: '+rel)
for rel in manifest['sourceSHA256']:
    dest=out/rel; dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes((a.wrapper/rel).read_bytes())
subprocess.run(['patch','--batch','--forward','-p1','-i',str(patch)],cwd=out,check=True)
patched=out/'Headers/Public/Playback/VLCMediaPlayer.h'
# clang overlay substitutes one public header without copying/altering framework.
overlay={'version':0,'roots':[{'type':'file','name':str(original.resolve()),'external-contents':str(patched)}]}
(out/'headers-overlay.json').write_text(json.dumps(overlay))
print(out/'headers-overlay.json')
