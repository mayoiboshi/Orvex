#!/usr/bin/env python3
"""Assemble diagnostic-only VLCKit input from the frozen Build 1/2 archive."""
import argparse
import hashlib
import json
import pathlib
import shutil
import subprocess

r = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--objects', type=pathlib.Path, required=True)
args = parser.parse_args()
objects = args.objects.resolve()
assert objects.is_relative_to(r / 'build' / 'ass-first-failure'), objects
base = r / 'build/modern-rn-ass-dev/backend/libvlc-ass-static.a'
out = r / 'build/modern-rn-ass-dev-b3/backend'
old_digest = 'cf74b56640a1386701f9f078584f0b67f66b98f9e20159962a6f3d5710b29524'
assert shutil.disk_usage(r).free >= 45 * 1024**3, 'disk floor'
def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as fd:
        for block in iter(lambda: fd.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()
def run(*argv):
    return subprocess.check_output(list(argv), timeout=90)
def members(path):
    return run('xcrun', 'ar', '-t', path).decode().splitlines()
assert sha(base) == old_digest
table = members(base)
objects_receipt = objects / 'receipt.json'
source = json.loads(objects_receipt.read_text())
assert source['oldReceiptSHA256'] == '57e4e1fd6d934d03358ea9a7d2fc9afe23cc5a8b16031c3a4873b600a2439e68'
for path, digest in source['hashes'].items():
    assert sha(r / path) == digest, path
names = {
    'libsamplebufferdisplay_plugin_la-VLCSampleBufferDisplay.o': 'samplebufferdisplay-ass.o',
    'OrvexASSWitness.o': 'OrvexASSWitness.o',
    'OrvexComposedPublisher.o': 'OrvexComposedPublisher.o',
}
for n, from_name in names.items():
    p = objects / from_name
    assert sha(p) == source['objects'][from_name], from_name
    assert table.count(n) == 1 and p.is_file(), n
    assert run('xcrun', 'lipo', '-archs', p).strip() == b'arm64', n
    assert hashlib.sha256(run('xcrun', 'ar', '-p', base, n)).hexdigest() != sha(p), n
out.mkdir(parents=True, exist_ok=False)
candidate = out / 'libvlc-ass-diagnostic.a'
run('/bin/cp', '-c', base, candidate)
paths = [out / n for n in names]
for p in paths:
    shutil.copyfile(objects / names[p.name], p)
run('xcrun', 'ar', '-r', candidate, *paths)
assert members(candidate) == table
for p in paths:
    assert hashlib.sha256(run('xcrun', 'ar', '-p', candidate, p.name)).hexdigest() == sha(p)
assert sha(base) == old_digest
receipt = {
    'baseArchiveSHA256': old_digest,
    'diagnosticsReceiptSHA256': sha(objects_receipt),
    'archiveSHA256': sha(candidate),
    'replacements': {p.name: sha(p) for p in paths},
    'memberCount': len(table),
    'memberOrderSHA256': hashlib.sha256(('\n'.join(table) + '\n').encode()).hexdigest(),
    'fullEngineBuild': False, 'frameworkLinked': False, 'installed': False,
}
(out / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(receipt)
