#!/usr/bin/env python3
"""Offline ASS fixture backend: two exact replacements + seven owned helpers.
No Xcode/framework/App/signing/device action. Never writes frozen inputs.
"""
import pathlib,json,hashlib,subprocess,shutil,collections
r=pathlib.Path(__file__).resolve().parents[1]
out=r/'build/modern-rn-ass-dev/backend'
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
inputs={}
def match(p,h):
 p=p if p.is_absolute() else r/p
 assert sha(p)==h,('hash mismatch',str(p));inputs[str(p)]=h
 return p
def read(p):return json.loads(p.read_text())
def mapping(m):
 for p,h in m.items():match(pathlib.Path(p),h)
if shutil.disk_usage(r).free<35*1024**3:raise SystemExit('Disk floor 35 GiB')
if out.exists():raise SystemExit('Refuse existing backend: preserve prior candidate')
# Reviewed source/compile records, not arbitrary files merely sharing a name.
for name,h in {
 'ass-witness':'caceb194e85c9b05711f952369dd510d14f838bf501a228a2bcfaa57275c778a',
 'visual-fallback':'57f61368ebc0398fcba8a11012a0d6b30f5303282c7c225b93da889ddc152742',
}.items():
 p=match(r/'build'/name/'final-review.json',h);mapping(read(p))
ass=read(r/'build/ass-witness/receipt.json');fallback=read(r/'build/visual-fallback/receipt.json')
for rec in [ass,fallback]:mapping(rec['hashes'])
typedFinal=read(match(r/'build/pip-drain-typed/final-review.json','6369fa900bca0f5445cb815cbd099fafe38fe4a128afe65f312665070ee9e1b3'))
mapping(typedFinal['files']);typed=read(match(r/'build/pip-drain-typed/compile-receipt.json',typedFinal['compileReceiptSHA256']))
match(r/'build/pip-drain-typed/modules/video_output/apple/VLCPictureInPictureController.m',typed['sourceSHA256'])
shadowFinal=read(match(r/'build/vout-shadow/420-final-review.json','ff2b4d0a82b578e21d3a411e9e14ba86fc13557e7c4f174845e66cf887d073eb'))
mapping(shadowFinal['sources'])
for p,h in shadowFinal['receipts'].items():match(r/'build/vout-shadow'/p,h)
shadow=read(r/'build/vout-shadow/compile-receipt.json')
mapping(read(r/'build/vout-shadow/host420-receipt.json')['sourceSHA256'])
base=r.parent/'Orvex_RN_pip_p0/build/final-isolated-build-20261118/vlc/build-iphoneos-arm64/static-lib/libvlc-full-static.a'
match(base,'c9b8442836a9a0ac4e498edad5d0f273c7afec2d2a6a144a19bc34ee7c76f953')
replace={
 'libpictureinpicturecontroller_plugin_la-VLCPictureInPictureController.o':match(r/'build/pip-drain-typed/controller.o',typed['objectSHA256']),
 'libsamplebufferdisplay_plugin_la-VLCSampleBufferDisplay.o':match(r/'build/ass-witness/samplebufferdisplay-ass.o',ass['objects']['samplebufferdisplay-ass.o']),
}
added={}
for name,folder,record in [
 ('OrvexComposedPublisher.o','ass-witness',ass),('OrvexASSWitness.o','ass-witness',ass),
 ('OrvexOwnedComposition.o','visual-fallback',fallback),('OrvexVisualFallback.o','visual-fallback',fallback),
 ('OrvexFixedCompositor.o','vout-shadow',shadow),('OrvexEffective709Bridge.o','vout-shadow',shadow),('OrvexVoutShadowAdapter.o','vout-shadow',shadow)]:
 added[name]=match(r/'build'/folder/name,record['objects'][name])
ar=subprocess.check_output(['xcrun','--find','ar'],text=True).strip()
def table(p):return subprocess.check_output([ar,'-t',str(p)],text=True,timeout=60).splitlines()
def symbols(p):
 text=subprocess.check_output(['xcrun','nm','-gUj',str(p)],text=True,stderr=subprocess.DEVNULL,timeout=120)
 return collections.Counter(x.strip() for x in text.splitlines() if x.strip() and not x.endswith(':'))
oldTable=table(base)
for n in replace:assert oldTable.count(n)==1,n
for n in added:assert n not in oldTable,n
# Existing archive may contain unrelated symbols repeatedly; only new owned
# class definitions and the two replaced module entry points are constrained.
newSymbols=set()
for p in added.values():
 for symbol,count in symbols(p).items():
  if symbol.startswith('_OBJC_CLASS_$_Orvex'):
   assert count==1 and symbol not in newSymbols,symbol;newSymbols.add(symbol)
oldSymbols=symbols(base)
for symbol in newSymbols:assert oldSymbols[symbol]==0,symbol
out.mkdir(parents=True,exist_ok=False)
staged=[]
for name,source in {**replace,**added}.items():
 dest=out/name;shutil.copyfile(source,dest);match(dest,sha(source));staged.append(dest)
candidate=out/'libvlc-ass-static.a'
subprocess.run(['/bin/cp','-c',str(base),str(candidate)],check=True,timeout=45)
subprocess.run([ar,'-r',str(candidate),*[str(p) for p in staged]],check=True,timeout=90)
assert table(candidate)==oldTable+list(added), 'archive order/membership changed unexpectedly'
for p in staged:
 data=subprocess.check_output([ar,'-p',str(candidate),p.name],timeout=30)
 assert hashlib.sha256(data).hexdigest()==sha(p),p.name
resultSymbols=symbols(candidate)
for symbol in newSymbols:assert resultSymbols[symbol]==1,(symbol,resultSymbols[symbol])
moduleSymbols={s for p in replace.values() for s in symbols(p) if s.startswith('_vlc_entry__')}
assert len(moduleSymbols)==2,moduleSymbols
for symbol in moduleSymbols:assert resultSymbols[symbol]==1,(symbol,resultSymbols[symbol])
# Read-only inputs must still match after assembly. No untested output substitutes.
for p,h in list(inputs.items()):match(pathlib.Path(p),h)
receipt={'frozenArchiveSHA256':sha(base),'archive':str(candidate),'archiveSHA256':sha(candidate),
 'replacedMembers':{n:sha(p) for n,p in replace.items()},'addedMembers':{n:sha(p) for n,p in added.items()},
 'inputHashes':inputs,'singleDefinitions':{s:resultSymbols[s] for s in sorted(newSymbols|moduleSymbols)},
 'originalMemberCount':len(oldTable),'outputMemberCount':len(table(candidate)),
 'memberOrderSHA256':hashlib.sha256(('\n'.join(table(candidate))+'\n').encode()).hexdigest(),
 'assCompileCommands':ass['compileCommands'],'controllerCompileCommands':typed['commands'],
 'frameworkLinked':False,'appBuilt':False,'signed':False,'installed':False,'fullEngineBuild':False}
(out/'receipt.json').write_text(json.dumps(receipt,indent=2))
print('PASS two replacements, seven helpers; exact membership/order, bytes, owned classes and module definitions')
print(candidate);print('receipt SHA256',sha(out/'receipt.json'))
