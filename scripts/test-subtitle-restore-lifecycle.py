#!/usr/bin/env python3
"""Compile actual native methods against injected Foundation/VLC stand-ins. No device."""
import pathlib, subprocess
from native_source import read_native_components_implementations
root=pathlib.Path(__file__).resolve().parents[1]
source=read_native_components_implementations(root)
methods=[]
for name in ['- (void)observeSubtitleTransportState:', '- (void)settleAppliedManualSubtitleBeforeDismiss', '- (BOOL)subtitleInventoryParseCompleted', '- (void)requestSubtitleInventoryParseIfNeeded', '- (void)refreshEmbeddedSubtitleInventory', '- (void)restoreRememberedSubtitleIfReady', '- (void)confirmDirectorySubtitle:']:
    start=source.index(name)
    end=source.index('\n}', source.index('\n{', start)) + 2
    methods.append(source[start:end])
out=root/'build/subtitle-restore-lifecycle';out.mkdir(parents=True,exist_ok=True)
text=(root/'__tests__/native/SubtitleRestoreLifecycle.template.m').read_text().replace('// PRODUCTION_METHODS','\n\n'.join(methods))
(out/'probe.m').write_text(text)
subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation','-I'+str(root/'ios/OrvexRN'),str(out/'probe.m'),'-o',str(out/'probe')],check=True)
subprocess.run([str(out/'probe')],check=True,timeout=10)
