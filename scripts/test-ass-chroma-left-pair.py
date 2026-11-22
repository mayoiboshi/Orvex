#!/usr/bin/env python3
"""Replay 0015, test exact gate with real CV metadata, emit three isolated ARM64 objects."""
import hashlib
import json
import pathlib
import subprocess

r = pathlib.Path(__file__).resolve().parents[1]
base = r / 'prototypes/modern-compositor'
d = base / 'chroma-pair'
old = r / 'build/ass-startup-gate'
out = r / 'build/ass-chroma-left-pair'
patch = d / '0015-ass-chroma-left-pair.patch'
manifest = d / 'manifest.json'
m = json.loads(manifest.read_text())
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(patch) == m['patchSHA256']
for n, h in m['base'].items():
    origin = old / n if n.startswith('modules/') else base / n
    assert sha(origin) == h, str(origin)
    fresh = out / n
    fresh.parent.mkdir(parents=True, exist_ok=True)
    fresh.write_bytes(origin.read_bytes())
subprocess.run(['patch', '--batch', '--fuzz=0', '-p1', '-i', str(patch)], cwd=out, check=True)
for n, h in m['patched'].items():
    assert sha(out / n) == h, n

renderer = 'modules/video_output/apple/VLCSampleBufferDisplay.m'
bridge = 'OrvexEffective709Bridge.mm'
adapter = 'OrvexVoutShadowAdapter.mm'
startup_receipt = old / 'receipt.json'
vout_receipt = r / 'build/vout-shadow/compile-receipt.json'
startup = json.loads(startup_receipt.read_text())
vout = json.loads(vout_receipt.read_text())
cmds = []
render_cmd = next(c for c in startup['commands'] if str(old / renderer) in c)
render_cmd = [str(out / renderer) if a == str(old / renderer) else a for a in render_cmd]
render_cmd[render_cmd.index('-o') + 1] = str(out / 'samplebufferdisplay-ass.o')
render_cmd[render_cmd.index('-fobjc-arc') + 1:render_cmd.index('-fobjc-arc') + 1] = ['-I' + str(out)]
cmds.append(render_cmd + ['-DORVEX_ASS_CHROMA_LEFT_PAIR=1'])
for source in (bridge, adapter):
    cmd = next(c for c in vout['commands'] if str(base / source) in c)
    cmd = [str(out / source) if a == str(base / source) else a for a in cmd]
    cmd[cmd.index('-o') + 1] = str(out / source.replace('.mm', '.o'))
    cmds.append(cmd + ['-I' + str(out), '-I' + str(base), '-Wall', '-Wextra', '-Werror'])
for cmd in cmds:
    log = out / (pathlib.Path(cmd[cmd.index('-o') + 1]).stem + '.log')
    run = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
    log.write_text(run.stderr)
    if run.returncode:
        print(run.stderr)
        run.check_returncode()
off = [a for a in render_cmd if a != '-c']
i = off.index('-o')
del off[i:i + 2]
subprocess.run(off + ['-fsyntax-only', '-DORVEX_ASS_CHROMA_LEFT_PAIR=0'], check=True, timeout=90)

s = (out / bridge).read_text()
inspect = s[s.index(' if(!ExactString(input,'):s.index(' CFTypeRef attached=')]
types = s[s.index('static BOOL ExactString('):s.index('@implementation OrvexEffective709Bridge')]
scope = (out / renderer).read_text().split('// ORVEX_LEFT_SCOPE_BEGIN\n')[1].split('// ORVEX_LEFT_SCOPE_END')[0]
a = (out / adapter).read_text()
assert 'directCVPX:directCVPX fixedASSLeftPair:NO status:status' in a
assert '(!effective709 || !directCVPX || w!=512 || h!=288)' in a
assert 'fixedASSLeftPair:NO status:status' in s
assert '(_width!=512 || _height!=288)' in s
assert 'copySRGBFor420v:input fixedASSLeftPair:fixedASSLeftPair' in a
assert 'CVBufferRemoveAttachment(input,' not in s and 'CVBufferRemoveAllAttachments(input)' not in s
host = d / 'ChromaPairHost.mm'
generated = out / 'actual-host.mm'
generated.write_text(host.read_text().replace('// ACTUAL_FILTER', inspect).replace('// ACTUAL_SCOPE', scope).replace('// ACTUAL_TAG_TYPES', types))
host_cmd = ['xcrun', 'clang++', '-std=c++17', '-fobjc-arc', '-Wall', '-Wextra', '-Werror',
            '-framework', 'Foundation', '-framework', 'CoreVideo', str(generated), '-o', str(out / 'host')]
subprocess.run(host_cmd, check=True, timeout=45)
host_run = subprocess.run([str(out / 'host')], text=True, capture_output=True, timeout=30)
print(host_run.stdout, end='')
if host_run.returncode:
    print(host_run.stderr)
    host_run.check_returncode()
receipt = {
    'result': host_run.stdout, 'commands': cmds, 'hostCommand': host_cmd,
    'hashes': {str(p.relative_to(r)): sha(p) for p in [manifest, patch, host, pathlib.Path(__file__),
                  startup_receipt, vout_receipt, *[out / n for n in m['patched']]]},
    'objects': {p.name: sha(p) for p in out.glob('*.o')},
    'hostCoverage': 'actual extracted bridge allowlist, known CV metadata, type/scope/unchanged checks; no Metal/AVKit',
    'appBuilt': False, 'installed': False
}
(out / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
