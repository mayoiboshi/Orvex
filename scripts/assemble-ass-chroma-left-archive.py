#!/usr/bin/env python3
"""Verify the reviewed, isolated ASS chroma-pair objects against frozen Build 4."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
build = root / 'build'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--receipt-sha', required=True)
args = parser.parse_args()
assert shutil.disk_usage(root).free >= 45 * 1024**3
source = build / 'modern-rn-ass-dev-b4/backend/libvlc-ass-startup.a'
source_sha = '54c7e675b14fed8c254ea343e434206f281a99dacb2d0d94545376828c382bb5'
proof = build / 'ass-chroma-left-pair'
receipt = proof / 'receipt.json'
out = build / 'modern-rn-ass-dev-b5/backend'
objects = {
    'samplebufferdisplay-ass.o': 'libsamplebufferdisplay_plugin_la-VLCSampleBufferDisplay.o',
    'OrvexEffective709Bridge.o': 'OrvexEffective709Bridge.o',
    'OrvexVoutShadowAdapter.o': 'OrvexVoutShadowAdapter.o',
}
def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for data in iter(lambda: f.read(1 << 20), b''):
            h.update(data)
    return h.hexdigest()

def run(*args):
    return subprocess.check_output(args, timeout=90)

assert sha(source) == source_sha
assert sha(receipt) == args.receipt_sha
r = json.loads(receipt.read_text())
assert r['appBuilt'] is False and r['installed'] is False
assert r['objects'].keys() == objects.keys()
for file, digest in r['hashes'].items():
    path = (root / file).resolve()
    assert path.is_relative_to(root) and sha(path) == digest, file
table = run('xcrun', 'ar', '-t', source).splitlines()
assert len(table) == 5664
for obj, member in objects.items():
    assert table.count(member.encode()) == 1
    assert sha(proof / obj) == r['objects'][obj]
    assert run('xcrun', 'lipo', '-archs', proof / obj).strip() == b'arm64'
    assert hashlib.sha256(run('xcrun', 'ar', '-p', source, member)).hexdigest() != r['objects'][obj]
out.mkdir(parents=True, exist_ok=False)
archive = out / 'libvlc-ass-chroma-left.a'
run('/bin/cp', '-c', source, archive)
for obj, member in objects.items():
    shutil.copyfile(proof / obj, out / member)
run('xcrun', 'ar', '-r', archive, *(out / member for member in objects.values()))
assert run('xcrun', 'ar', '-t', archive).splitlines() == table
for obj, member in objects.items():
    assert hashlib.sha256(run('xcrun', 'ar', '-p', archive, member)).hexdigest() == r['objects'][obj]
assert sha(source) == source_sha
summary = {'archiveSHA256': sha(archive), 'baseArchiveSHA256': source_sha,
           'chromaReceiptSHA256': args.receipt_sha, 'memberCount': len(table),
           'replacements': {member: r['objects'][obj] for obj, member in objects.items()},
           'fullEngineBuild': False, 'frameworkLinked': False, 'installed': False}
(out / 'receipt.json').write_text(json.dumps(summary, indent=2) + '\n')
print(summary)
