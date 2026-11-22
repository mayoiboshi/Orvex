#!/usr/bin/env python3
"""Bounded two-object formal sample-only backend; no full engine build.
Uses replayed/hashed source and APFS clone of frozen archive; never edits inputs.
Run check-formal-pip-controller.py first. This is not production parity.
"""
import argparse,hashlib,json,pathlib,shutil,subprocess,time
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--vlc',type=pathlib.Path,required=True);a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[1];out=root/'build/modern-rn-dev/controlled-backend';out.mkdir(parents=True,exist_ok=True)
if shutil.disk_usage(root).free<35*1024**3:raise SystemExit('Disk floor')
archive=a.vlc/'build-iphoneos-arm64/static-lib/libvlc-full-static.a';candidate=out/'libvlc-controlled-static.a'
if candidate.exists():raise SystemExit('Candidate archive exists: inspect, do not overwrite')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
originalHash=sha(archive);sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip();build=a.vlc/'build-iphoneos-arm64/build'
base=['xcrun','--sdk','iphoneos','clang','-target','arm64-apple-ios26.0','-isysroot',sdk,'-fobjc-arc','-DHAVE_CONFIG_H','-DORVEX_CONTINUOUS_SYNTHETIC_FIXTURE=0','-DORVEX_VISIBLE_FIXTURE_TEST=0','-DORVEX_FORMAL_PIP_OBSERVER=1','-D_INTL_REDIRECT_MACROS','-fvisibility=hidden','-O2','-g','-c']
for path in [build,build/'include',a.vlc/'include',a.vlc/'modules',a.vlc/'modules/video_output/apple',root/'prototypes/modern-rn-adapter',a.vlc/'contrib/arm64-iphoneos27.2/include',a.vlc/'modules/codec',a.vlc/'compat/stdbit']:base+=['-I',str(path)]
objects=[];commands=[]
for name,stem,manifestName in [('VLCPictureInPictureController','pictureinpicturecontroller','manifest.json'),('VLCSampleBufferDisplay','samplebufferdisplay','sample-manifest.json')]:
 m=json.loads((root/'prototypes/modern-rn-adapter/renderer'/manifestName).read_text())
 if sha(a.vlc/m['sourceFile'])!=m['sourceSHA256']:raise SystemExit('Frozen source changed')
 source=root/'build/formal-pip-controller'/m['sourceFile'];obj=out/('lib'+stem+'_plugin_la-'+name+'.o')
 if sha(source)!=m['patchedSourceSHA256']:raise SystemExit('Replayed source differs from reviewed patch')
 command=base+['-DMODULE_NAME=video_output_apple_lib'+stem,'-DMODULE_STRING="'+stem+'"',str(source),'-o',str(obj)];commands.append(command)
 with (out/(name+'.log')).open('w') as log:subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=60)
 objects.append(obj)
# One copy-on-write candidate archive, not a new source tree/full dependency copy.
subprocess.run(['/bin/cp','-c',str(archive),str(candidate)],check=True,timeout=30)
ar='/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/ar'
oldNames=subprocess.check_output([ar,'-t',str(archive)],text=True).splitlines()
for obj in objects:
 if oldNames.count(obj.name)!=1:raise SystemExit('Archive member is not unique: '+obj.name)
subprocess.run([ar,'-r',str(candidate),*[str(o) for o in objects]],check=True,timeout=60)
newNames=subprocess.check_output([ar,'-t',str(candidate)],text=True).splitlines()
if oldNames!=newNames:raise SystemExit('Unexpected archive membership/order change')
for obj in objects:
 if hashlib.sha256(subprocess.check_output([ar,'-p',str(candidate),obj.name])).hexdigest()!=sha(obj):raise SystemExit('Wrong replacement member')
if sha(archive)!=originalHash:raise SystemExit('Frozen archive changed')
receipt={'originalArchive':str(archive),'originalArchiveSHA256':originalHash,'candidateArchiveSHA256':sha(candidate),'changedMembers':{o.name:sha(o) for o in objects},'commands':commands,'sourceOnlyGate':'fixed bundled sample; user files inline; no subtitles','fullEngineBuild':False,'originalChanged':False}
(out/'receipt.json').write_text(json.dumps(receipt,indent=2));print('PASS two source objects + isolated clone archive; frozen input unchanged')
