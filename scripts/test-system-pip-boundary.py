#!/usr/bin/env python3
"""Compile actual stable PiP capability + command admission/rejection on macOS.
Foundation stand-ins only; no decoder, media files, UIKit, AVKit or device."""
import pathlib, subprocess
from native_source import read_native_components_implementations, read_native_components_source
root = pathlib.Path(__file__).resolve().parents[1]
source = read_native_components_source(root)
impl = read_native_components_implementations(root)
start = impl.index('NSDictionary<NSString *, id> *OrvexSystemPiPCapabilities(void)')
end = impl.index('\n}', start) + 2
capability = impl[start:end]
start = impl.index('- (void)applyControlCommand:')
end = impl.index('    if ([type isEqualToString:@"subtitleDirectoryInvalidate"])', start)
command = impl[start:end] + '  });\n}'
assert '@"pictureInPicture": OrvexSystemPiPCapabilities()' in source
assert 'startPictureInPicture' not in source
assert 'AVPlayer alloc' not in source
template = (root / '__tests__/native/SystemPiPBoundary.template.mm').read_text()
out = root / 'build/system-pip-boundary'
out.mkdir(parents=True, exist_ok=True)
probe = out / 'probe.mm'
probe.write_text(template.replace('// CAPABILITY', capability).replace('// COMMAND', command))
subprocess.run(['xcrun', 'clang++', '-std=c++17', '-fobjc-arc', '-Wall', '-Wextra', '-Werror', '-Wno-unused-variable', '-Wno-sign-compare',
                '-framework', 'Foundation', str(probe), '-o', str(out / 'probe')], check=True)
subprocess.run([str(out / 'probe')], check=True, timeout=10)
