#!/usr/bin/env python3
"""Bundle the isolated RN dev entry using an existing installation only.
Explicit --load-config avoids RN bundle.js's default npx config/install path.
"""
import argparse,hashlib,json,os,pathlib,subprocess
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--node-modules',type=pathlib.Path,required=True);p.add_argument('--variant',choices=('sample','stock-no-sub','ass-fixture','real-local'),default='sample');a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[1];modules=a.node_modules.resolve();rn=modules/'react-native'
if json.loads((rn/'package.json').read_text())['version']!='0.88.1':raise SystemExit('Unreviewed RN version')
ass_build=os.environ.get('ORVEX_ASS_DEV_BUILD','1')
if ass_build not in ('1','2','3','4','5','6','7','8','9','10') or (ass_build!='1' and a.variant!='ass-fixture'):raise SystemExit('Unsupported ASS dev build')
out_name={'sample':'modern-rn-dev','stock-no-sub':'modern-rn-stock-dev','ass-fixture':'modern-rn-ass-dev','real-local':'modern-rn-real-local'}[a.variant]
if ass_build!='1':out_name+=f'-b{ass_build}'
out=root/'build'/out_name;out.mkdir(parents=True,exist_ok=True)
if a.variant in ('stock-no-sub','ass-fixture','real-local') and (out/'main.jsbundle').exists():raise SystemExit('Isolated bundle already exists: use a fresh or verified output')
config={'root':str(root),'reactNativePath':str(rn),'platforms':{'ios':{},'android':{}}}
entry='prototypes/modern-rn-dev/index-ass.js' if a.variant=='ass-fixture' else ('prototypes/modern-rn-dev/index-real-local.js' if a.variant=='real-local' else 'prototypes/modern-rn-dev/index.js')
command=['/opt/homebrew/bin/node',str(rn/'scripts/bundle.js'),'bundle','--load-config',json.dumps(config),'--entry-file',entry,'--platform','ios','--dev','false','--bundle-output',str(out/'main.jsbundle'),'--assets-dest',str(out/'assets'),'--config','prototypes/modern-rn-dev/metro.config.js']
env=dict(os.environ,NODE_PATH=str(modules),ORVEX_EXISTING_NODE_MODULES=str(modules),npm_config_offline='true',npm_config_yes='false')
with (out/'metro-offline.log').open('w') as log:subprocess.run(command,cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=120,check=True)
receipt={'variant':a.variant,'entry':entry,'command':command,'npxInvoked':False,'networkAllowed':False,'entrySHA256':hashlib.sha256((root/entry).read_bytes()).hexdigest(),'bundleSHA256':hashlib.sha256((out/'main.jsbundle').read_bytes()).hexdigest()}
(out/'bundle-receipt.json').write_text(json.dumps(receipt,indent=2));print('Offline current-entry JS bundle PASS')
