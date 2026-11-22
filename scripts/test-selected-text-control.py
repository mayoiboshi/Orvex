#!/usr/bin/env python3
"""Actual gate/session host tests plus wiring exclusions; not SPU/media evidence."""
import pathlib, subprocess
r=pathlib.Path(__file__).resolve().parents[1]
for script in ['test-modern-track-adapter.sh','test-modern-session.sh']:
    subprocess.run(['bash',str(r/'scripts'/script)],cwd=r,check=True)
native=(r/'prototypes/modern-rn-dev/ModernNativePlayer.mm').read_text()
js=(r/'prototypes/modern-rn-dev/index.js').read_text()
session=(r/'prototypes/modern-rn-adapter/OrvexModernSession.mm').read_text()
adapter=(r/'prototypes/modern-rn-adapter/OrvexModernTrackAdapter.mm').read_text()
assert 'embeddedTextOnce' not in js
branch=native[native.index('else if([type isEqual:@"embeddedTextOnce"])'):native.index('else if(!_switching){')]
for guard in ['!_closed','!_switching','!_stockMode','!_sampleEligible','!_pip','!_activePicker','!_subtitleScopes.count']:
    assert guard in branch
assert 'requestStart' not in branch and 'Publisher' not in branch
assert 'type==VLCMediaTrackTypeText) [_tracks observeTextSelectionACK:selectedId]' in session
assert '@"rendererReady":@NO' in adapter
assert adapter.index('_textOptIn=YES;') < adapter.index('target.selectedExclusively=YES;')
print('PASS selected-text native wiring exclusions; no UI, renderer permission, or SPU provenance')
