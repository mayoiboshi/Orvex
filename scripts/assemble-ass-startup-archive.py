#!/usr/bin/env python3
"""Replace only the reviewed ASS startup and typed controller archive modules."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
build = root / 'build'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--startup-receipt', type=Path, required=True)
parser.add_argument('--startup-receipt-sha', required=True)
args = parser.parse_args()
assert shutil.disk_usage(root).free >= 45 * 1024**3
old = build / 'modern-rn-ass-dev-b3/backend/libvlc-ass-diagnostic.a'
old_hash = '1d45cb057a322d3c3c7873a01409ccab2030203ffe58726b12c52ce28478fd58'
out = build / 'modern-rn-ass-dev-b4/backend'
controller = build / 'controller-runtime-conformance'
startup_receipt = args.startup_receipt.resolve()

def sha(path):
    with path.open('rb') as f:
        h = hashlib.sha256()
        for block in iter(lambda: f.read(1024*1024), b''):
            h.update(block)
        return h.hexdigest()

def run(*argv):
    return subprocess.check_output(list(argv), timeout=90)

assert sha(old) == old_hash
assert startup_receipt.parent.is_relative_to(build)
assert sha(startup_receipt) == args.startup_receipt_sha
s = json.loads(startup_receipt.read_text())
for path, digest in s['hashes'].items():
    assert sha(root / path) == digest, path
ctl_receipt = controller / 'receipt.json'
assert sha(ctl_receipt)=='da705cefbce2c00ffde968630886b415f9ca2094bba58d90599ca48917d4570f'
c = json.loads(ctl_receipt.read_text())
assert c['hostOldTyped'] is False and c['hostFixedTyped'] is True
assert all('OrvexPiPDrainPreparing' not in c['classProtocols'][k] for k in ['old', 'gate0'])
assert 'OrvexPiPDrainPreparing' in c['classProtocols']['gate1']
assert sha(controller/'modules/video_output/apple/VLCPictureInPictureController.m') == c['sourceSHA256']
paths = {
    'libpictureinpicturecontroller_plugin_la-VLCPictureInPictureController.o': (controller/'controller-gate1.o', c['objectSHA256']),
}
allowed = {
    'samplebufferdisplay-ass.o': 'libsamplebufferdisplay_plugin_la-VLCSampleBufferDisplay.o',
    'OrvexComposedPublisher.o': 'OrvexComposedPublisher.o',
    'OrvexASSWitness.o': 'OrvexASSWitness.o',
}
assert {'samplebufferdisplay-ass.o','OrvexComposedPublisher.o'} <= s['objects'].keys() <= allowed.keys()
for name, digest in s['objects'].items():
    p = startup_receipt.parent / name
    paths[allowed[name]] = (p,digest)
table = run('xcrun','ar','-t',old).splitlines()
assert len(table)==5664
for member,(p,digest) in paths.items():
    assert table.count(member.encode()) == 1 and sha(p)==digest
    assert run('xcrun','lipo','-archs',p).strip() == b'arm64'
    assert hashlib.sha256(run('xcrun','ar','-p',old,member)).hexdigest()!=digest

out.mkdir(parents=True, exist_ok=False)
archive = out/'libvlc-ass-startup.a'
run('/bin/cp','-c',old,archive)
for member,(p,_) in paths.items():
    shutil.copyfile(p,out/member)
run('xcrun','ar','-r',archive,*(out/member for member in paths))
assert run('xcrun','ar','-t',archive).splitlines() == table
for member,(_,digest) in paths.items():
    assert hashlib.sha256(run('xcrun','ar','-p',archive,member)).hexdigest()==digest
assert sha(old)==old_hash
receipt = {'archiveSHA256':sha(archive),'baseArchiveSHA256':old_hash,
           'controllerReceiptSHA256':sha(ctl_receipt), 'startupReceiptSHA256':sha(startup_receipt),
           'memberCount':len(table),'replacements':{m:h for m,(_,h) in paths.items()},
           'fullEngineBuild':False,'frameworkLinked':False,'installed':False}
(out/'receipt.json').write_text(json.dumps(receipt,indent=2)+'\n')
print(receipt)
