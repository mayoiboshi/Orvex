#!/usr/bin/env python3
"""Compile actual stable PiP capability + command admission/rejection on macOS.
Foundation stand-ins only; no decoder, media files, UIKit, AVKit or device."""
import pathlib, subprocess
root = pathlib.Path(__file__).resolve().parents[1]
source = (root / 'ios/OrvexRN/NativeComponents.mm').read_text()
start = source.index('static NSDictionary<NSString *, id> *OrvexSystemPiPCapabilities(void)')
end = source.index('\n}', start) + 2
capability = source[start:end]
start = source.index('- (void)applyControlCommand:')
end = source.index('    if ([type isEqualToString:@"subtitleDirectoryInvalidate"])', start)
command = source[start:end] + '  });\n}'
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
