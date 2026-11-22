#!/usr/bin/env python3
"""Assemble isolated no-subtitle dev archive from the reviewed 0005 replay."""
import argparse
import hashlib
import json
import pathlib
import shutil
import subprocess

def sha(path):
    digest = hashlib.sha256()
    with path.open('rb') as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()

def matched(path, want):
    if sha(path) != want:
        raise SystemExit(f'Unexpected bytes: {path.name}')

def read(path):
    return json.loads(path.read_text())

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--vlc', type=pathlib.Path, required=True)
args = p.parse_args()
root = pathlib.Path(__file__).resolve().parents[1]
if shutil.disk_usage(root).free < 35 * 1024**3:
    raise SystemExit('Disk floor')
out = root / 'build/modern-rn-stock-dev/backend'
replay = root / 'build/stock-evidence'
controlled = root / 'build/modern-rn-dev/controlled-backend'
adapter = root / 'prototypes/modern-rn-adapter'
renderer = adapter / 'renderer'
compiled = read(replay / 'compile-receipt.json')
manifest = renderer / 'stock-evidence-manifest.json'
patch = read(manifest)
old = read(controlled / 'receipt.json')
frozen = args.vlc.resolve() / 'build-iphoneos-arm64/static-lib/libvlc-full-static.a'
matched(frozen, old['originalArchiveSHA256'])
matched(renderer / '0005-stock-frame-evidence.patch', patch['patchSHA256'])
if set(compiled['sources']) != set(patch['sources']):
    raise SystemExit('Incorrect replay source set')
for rel, h in compiled['sources'].items():
    if h != patch['sources'][rel]['patchedSHA256']:
        raise SystemExit('Unpinned replay')
    matched(replay / rel, h)
matched(manifest, compiled['manifestSHA256'])
matched(adapter / 'OrvexPiPAVKitEvents.h', compiled['sharedHeaderSHA256'])
if set(compiled['helpers']) != {'OrvexStockEvidenceToken.inc', 'OrvexStockFramePredicate.h'}:
    raise SystemExit('Missing exact helper hashes')
for helper, h in compiled['helpers'].items():
    matched(renderer / helper, h)
members = {
    'pictureinpicturecontroller.o': 'libpictureinpicturecontroller_plugin_la-VLCPictureInPictureController.o',
    'samplebufferdisplay.o': 'libsamplebufferdisplay_plugin_la-VLCSampleBufferDisplay.o',
}
if set(members) != set(compiled['objects']):
    raise SystemExit('Incorrect object set')
for name, h in compiled['objects'].items():
    matched(replay / name, h)
out.mkdir(parents=True, exist_ok=False)
staged = [out / member for member in members.values()]
for (src, _), dest in zip(members.items(), staged):
    shutil.copyfile(replay / src, dest)
ar = subprocess.check_output(['xcrun', '--find', 'ar'], text=True).strip()
table = lambda a: subprocess.check_output([ar, '-t', str(a)], text=True, timeout=30).splitlines()
old_table = table(frozen)
if any(old_table.count(obj.name) != 1 for obj in staged):
    raise SystemExit('Archived replacement must be unique')
candidate = out / 'libvlc-stock-static.a'
subprocess.run(['/bin/cp', '-c', str(frozen), str(candidate)], check=True, timeout=40)
subprocess.run([ar, '-r', str(candidate), *(str(path) for path in staged)], check=True, timeout=60)
if table(candidate) != old_table:
    raise SystemExit('Archive membership/order changed')
for obj in staged:
    data = subprocess.check_output([ar, '-p', str(candidate), obj.name], timeout=30)
    if hashlib.sha256(data).hexdigest() != sha(obj):
        raise SystemExit('Incorrect archive member')
matched(frozen, old['originalArchiveSHA256'])
receipt = {
    'frozenArchiveSHA256': old['originalArchiveSHA256'],
    'compileReceiptSHA256': sha(replay / 'compile-receipt.json'),
    'outputArchiveSHA256': sha(candidate),
    'replacedMembersSHA256': {p.name:sha(p) for p in staged},
    'archiveMemberCount': len(old_table),
    'signing': False, 'install': False, 'fullEngineBuild': False,
}
(out / 'receipt.json').write_text(json.dumps(receipt, indent=2))
print('PASS exact two-member stock development archive, frozen base unchanged')
