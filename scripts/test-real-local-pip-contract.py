#!/usr/bin/env python3
"""Verify the actual candidate control eligibility and identity checks in Node."""
import pathlib,subprocess
r=pathlib.Path(__file__).resolve().parents[1]
dev=r/'prototypes/modern-rn-dev'
s=(dev/'index-real-local.js').read_text()
native=(dev/'ModernNativePlayer.mm').read_text()
setup=native.split('// ORVEX_ASS_MEDIA_SETUP_BEGIN')[1].split('// ORVEX_ASS_MEDIA_SETUP_END')[0]
assert setup.index('if(!_stockMode)_player.media=media;') < setup.index(':no-spu')
assert setup.index(':no-spu') < setup.index('_player.media=media;',setup.index(':no-spu'))
start=native.split('if([type isEqual:@"pictureInPicture"] && _stockMode)')[1].split('#else')[0]
assert 'requestStartForSession:_session generation:_generation' in start
assert '[c[@"value"] isEqual:@"stop"]' in start
assert 'starting",@"active",@"stopping' in start
assert 'loadASSFixture' not in start and 'pickSubtitle' not in start
assert s.index('Second row, right-aligned') < s.index('<Player style=')
assert "'pickSourceNoSubs'" in s and 'assFixture' not in s
actual=s.split('  const signal = ',1)[1].split('  const sends = ',1)[0]
test="""const assert=require('node:assert/strict');
const identity=(session,event,tracks)=>{const generation=Number(event.generation);const signal = """+actual+"""
return [pipAction,cannotReplace];};
const base={schemaVersion:1,backend:'modern-vlckit',subtitleOutput:'none',sessionId:'s',generation:1,phase:'idle',available:true};
const ev={generation:'1',mediaId:'local-1'};
const get=(p=base,e=ev)=>identity('s',e,{pictureInPicture:p});
assert.deepEqual(get(),['start',false]);
assert.deepEqual(get({...base,available:false}),[null,false]);
assert.deepEqual(get({...base,phase:'active',confirmedActive:true}),['stop',true]);
assert.deepEqual(get({...base,phase:'active',confirmedActive:false}),[null,true]);
assert.deepEqual(get({...base,phase:'starting'}),[null,true]);
assert.deepEqual(get({...base,phase:'stopping'}),[null,true]);
for (const patch of [{sessionId:'wrong'},{generation:2},{backend:'mobilevlckit-3.7.5'},{subtitleOutput:'ass'}, {schemaVersion:0}])
 assert.deepEqual(get({...base,...patch}),[null,false]);
assert.deepEqual(get(undefined,{...ev,mediaId:'local-2'}),[null,false]);
assert.deepEqual(get(undefined,{...ev,generation:'NaN'}),[null,false]);"""
subprocess.run(['/opt/homebrew/bin/node','-e',test],check=True,timeout=20)
print('PASS actual candidate JS gating/identity and native source/command/placement contracts')
