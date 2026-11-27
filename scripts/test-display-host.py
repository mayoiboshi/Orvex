#!/usr/bin/env python3
"""Extract production display-host/brightness methods into a Foundation harness.
Run: python3 scripts/test-display-host.py
Mocks UIKit attachment, scene/application state, screen and brightness property.
No real display adjustment, UI, simulator, phone or player engine is exercised.
"""
import pathlib
import re
import subprocess

from native_source import read_native_components_implementations

ROOT = pathlib.Path(__file__).resolve().parents[1]
source = read_native_components_implementations(ROOT)
methods = []
for selector in ['activePlaybackDisplayHost', 'currentDisplayScreen', 'setDisplayBrightnessPercent:', 'restoreBrightness']:
    pattern = r'^- \([^\n]+\)' + re.escape(selector) + r'[^\n]*\n\{'
    matches = list(re.finditer(pattern, source, re.M))
    if len(matches) != 1:
        raise RuntimeError(f'Expected exactly one production implementation of {selector}')
    start = matches[0].start()
    end = source.index('\n}', matches[0].end()) + 2
    methods.append(source[start:end])
extracted = '\n\n'.join(methods)
template = (ROOT / '__tests__/native/DisplayHost.template.m').read_text()
assert template.count('/* PRODUCTION_METHODS */') == 1
out = ROOT / 'build/display-host'
out.mkdir(parents=True, exist_ok=True)
(out / 'production-methods.m').write_text(extracted)
(out / 'probe.m').write_text(template.replace('/* PRODUCTION_METHODS */', extracted))
subprocess.run(['xcrun', 'clang', '-fobjc-arc', '-framework', 'Foundation', str(out / 'probe.m'), '-o', str(out / 'probe')], check=True)
subprocess.run([str(out / 'probe')], check=True)
