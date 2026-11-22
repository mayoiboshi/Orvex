#!/usr/bin/env python3
"""Hash and verify the isolated unsigned package without accessing any device."""
import hashlib
import json
import pathlib
import plistlib
import subprocess

r=pathlib.Path(__file__).resolve().parents[1]
o=r/'build/modern-rn-real-local'
product=o/'RNDerivedData/Build/Products/Release-iphoneos'
app=product/'OrvexModernDev.app'
stock=r/'build/modern-rn-stock-dev'
backend=stock/'WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework'
audit=o/'final-source-package-manifest.json'
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def table(folder):
    return {p.relative_to(folder).as_posix():sha(p) for p in sorted(folder.rglob('*')) if p.is_file()}
def run(*args):
    return subprocess.check_output(args,text=True)
frozen=stock/'final-source-package-manifest.json'
assert sha(frozen)=='a7a88f174450bc663c75dfa31beeeca373404f1da0d355c58031c42337119f51'
assert sha(backend/'VLCKit')=='18e37a44380beb1e679e8fc9313b380ebdb900c53f0336427076188fbcdeae6e'
assert '** BUILD SUCCEEDED **' in (o/'rn-build.log').read_text()
package=table(app)
info=plistlib.loads((app/'Info.plist').read_bytes())
assert info['CFBundleIdentifier']=='dev.orvex.orvex.rn.real-local-pip-dev'
assert info['CFBundleVersion']=='1'
assert info['UIApplicationSceneManifest']['UISceneConfigurations']['UIWindowSceneSessionRoleApplication'][0]['UISceneDelegateClassName']=='ASSSceneDelegate'
assert package['main.jsbundle']==sha(o/'main.jsbundle')
assert not any('MobileVLCKit' in k or 'embedded.mobileprovision' in k or '_CodeSignature/' in k for k in package)
assert not any(p.suffix.lower() in ('.mkv','.mp4','.m4v','.mov','.ipa') for p in app.rglob('*'))
engines={p.name for p in (app/'Frameworks').iterdir() if 'vlc' in p.name.lower()}
assert engines=={'VLCKit.framework'}, engines
embedded={p.relative_to(app/'Frameworks/VLCKit.framework').as_posix():sha(p)
          for p in (app/'Frameworks/VLCKit.framework').rglob('*') if p.is_file()}
oldtree=table(backend)
assert all(oldtree.get(k)==v for k,v in embedded.items())
frozenpack=json.loads(frozen.read_text())['packageFiles']
assert embedded=={k.removeprefix('Frameworks/VLCKit.framework/'):v for k,v in frozenpack.items()
                  if k.startswith('Frameworks/VLCKit.framework/')}
for bundle in (app,app/'Frameworks/VLCKit.framework'):
    signature=subprocess.run(['codesign','--display','--verbose=2',str(bundle)],capture_output=True,text=True)
    assert signature.returncode!=0 and 'code object is not signed at all' in signature.stderr
appbin=app/'OrvexModernDev'
links=run('xcrun','otool','-L',str(appbin))
assert links.count('/VLCKit.framework/VLCKit')==1 and 'MobileVLCKit' not in links
uuidexe=run('xcrun','dwarfdump','--uuid',str(appbin)).split()[1]
uuiddsym=run('xcrun','dwarfdump','--uuid',str(product/'OrvexModernDev.app.dSYM/Contents/Resources/DWARF/OrvexModernDev')).split()[1]
assert uuidexe==uuiddsym
keys=['real-local/Info.plist','ModernNativePlayer.mm','index-real-local.js','generate-project.rb','wire-controlled-pip.rb',
      'ass-fixture/SceneAppDelegate.mm']
inputs=[r/'prototypes/modern-rn-dev'/k for k in keys]
inputs += [r/'prototypes/modern-rn-adapter'/k for k in
           ['OrvexModernSession.h','OrvexModernSession.mm','OrvexModernTrackAdapter.h','OrvexModernTrackAdapter.mm',
            'OrvexPiPAVKitEvents.h','OrvexPiPDrainCompletion.h','OrvexPiPPresentation.h','OrvexPiPPresentation.mm']]
inputs += [r/'specs/OrvexVLCPlayerNativeComponent.ts',r/'scripts/bundle-modern-dev-offline.py',pathlib.Path(__file__)]
receipt={'sourceCommit':run('git','-C',str(r),'rev-parse','HEAD').strip(),
         'sourceFiles':{p.relative_to(r).as_posix():sha(p) for p in inputs},
         'bundleId':info['CFBundleIdentifier'],'displayName':info['CFBundleDisplayName'],
         'version':info['CFBundleVersion'],'backendFrozenManifestSHA256':sha(frozen),
         'backendMachOSHA256':sha(backend/'VLCKit'),'appUUID':uuidexe,
         'bundleReceiptSHA256':sha(o/'bundle-receipt.json'),'packageFiles':package,
         'signing':False,'installation':False,'runtimeVerified':False,
         'outputScope':'isolated local video only; zero known subtitle tracks; not formal production UI or subtitle PiP'}
audit.write_text(json.dumps(receipt,indent=2,ensure_ascii=False)+'\n')
print('PASS',len(package),'packaged files; inner wrapper matches frozen stock package; ARM64 App/dSYM:',uuidexe)
print('Manifest SHA256:',sha(audit))
