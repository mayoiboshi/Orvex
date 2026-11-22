#!/usr/bin/env python3
"""Replay the Test 50 mixer on pinned modern VLC without touching the frozen tree."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PORT = ROOT / 'prototypes/modern-compositor/audio-parity'
P0 = ROOT.parent / 'Orvex_RN_pip_p0/build/final-isolated-build-20261118/vlc'
SOURCE = Path('modules/audio_filter/channel_mixer/simple.c')
MEMBER = 'libsimple_channel_mixer_plugin_la-simple.o'
TARGET = f'audio_filter/channel_mixer/{MEMBER[:-2]}.lo'
ENVPREFIX = {'LC_ALL': 'C', 'PATH': '/usr/bin:/bin:/usr/sbin:/sbin'}


def run(args, cwd=None, data=None):
    env = {k: v for k, v in os.environ.items()
           if k not in {'MAKEFLAGS', 'MFLAGS', 'GNUMAKEFLAGS', 'MAKEFILES'}}
    return subprocess.check_output(args, cwd=cwd, input=data, timeout=60,
                                   env={**env, **ENVPREFIX})


def checked(path, want):
    got = hashlib.sha256(path.read_bytes()).hexdigest()
    if got != want:
        raise SystemExit(f'source identity mismatch: {path}: {got} != {want}')
    return path


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def dispatch(source, name):
    start = source.index('static int OpenFilter( vlc_object_t *p_this )')
    end = source.index('\n}', start) + 2
    return source[start:end].replace('OpenFilter', name, 1)


def build_recipe(vlc, modules, source, object_path):
    output = run(['/usr/bin/make', '-n', '-o', 'Makefile', '-W',
                  str(vlc / SOURCE), 'V=1', TARGET], cwd=modules).decode()
    recipes = [line for line in output.splitlines() if '--mode=compile ' in line]
    if len(recipes) != 1:
        raise SystemExit('expected one simple mixer production compile recipe')
    recipe = recipes[0].split('--mode=compile ', 1)[1].split('`test -f ', 1)[0]
    # The pinned Makefile computes these two literal module names from TARGET.
    recipe, replacements = re.subn(r'-DMODULE_STRING=\\\"\$\(p=.*?echo "\$p"\)\\\"',
                                   shlex.quote('-DMODULE_STRING="simple_channel_mixer"'), recipe)
    recipe, name_count = re.subn(r'-DMODULE_NAME=\$\(p=.*?echo "\$p"\)',
                                '-DMODULE_NAME=audio_filter_channel_mixer_libsimple_channel_mixer',
                                recipe)
    if replacements != 1 or name_count != 1 or '$' in recipe:
        raise SystemExit('unexpected production recipe module expansion')
    cmd = shlex.split(recipe)
    if cmd[0] != '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang':
        raise SystemExit(f'unexpected production compiler {cmd[0]}')
    if cmd[cmd.index('-o') + 1] != TARGET:
        raise SystemExit('unexpected production object name')
    # doltcompile only rewrites .lo to .o and emits a .lo stub. We need the
    # native object, with production flags and dependency outputs in scratch.
    cmd[cmd.index('-o') + 1] = str(object_path)
    cmd[cmd.index('-MF') + 1] = str(object_path.with_suffix('.d'))
    cmd[cmd.index('-MT') + 1] = str(object_path)
    return cmd + [str(source)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--vlc-root', type=Path, default=P0,
                        help='exact preexisting frozen local P0 VLC source/build')
    parser.add_argument('--output', type=Path,
                        help='fresh output directory for verified object and receipt (default: temporary)')
    args = parser.parse_args()
    vlc = args.vlc_root.resolve()
    build = vlc / 'build-iphoneos-arm64/build'
    modules = build / 'modules'
    pins = json.loads((PORT / 'manifest.json').read_text())
    digests = {}
    for base, key in [(PORT, 'portInputs'), (vlc, 'frozenInputs')]:
        for name, want in pins[key].items():
            path = checked(base / name, want)
            digests[str(path)] = want

    with tempfile.TemporaryDirectory(prefix='orvex-quad-port-') as td:
        scratch = Path(td)
        source = scratch / SOURCE
        source.parent.mkdir(parents=True)
        shutil.copyfile(vlc / SOURCE, source)
        patch = PORT / '0001-exact-quad-stereo.patch'
        run(['/usr/bin/patch', '--batch', '--fuzz=0', '-p1'], cwd=scratch, data=patch.read_bytes())
        checked(source, pins['patchedSourceSHA256'])
        before = (vlc / SOURCE).read_text()
        after = source.read_text()
        begin = after.index('static void DoWork_')
        end = after.index('#if defined (CAN_COMPILE_NEON)', begin)
        fixture = scratch / 'host.c'
        fixture.write_text('''#include <vlc_common.h>
#include <vlc_aout.h>
#include <vlc_filter.h>
#include <vlc_block.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
static block_t *Filter(filter_t *f, block_t *b) { (void)f; return b; }
#define GET_WORK(in,out) DoWork_##in##_to_##out
''' + after[begin:end] + dispatch(before, 'OldOpenFilter') + '\n'
                           + dispatch(after, 'OpenFilter') + '\n'
                           + (PORT / 'quad-assertions.inc').read_text())
        host_commands = []
        for mode, options in [('asan-ubsan', ['-O1', '-g', '-fsanitize=address,undefined']),
                              ('optimized', ['-O2'])]:
            target = scratch / mode
            cmd = ['xcrun', 'clang', *options, '-I', str(vlc / 'include'),
                   str(fixture), '-o', str(target)]
            run(cmd)
            print(mode, run([str(target)]).decode().strip())
            host_commands.append(cmd)
        object_path = scratch / MEMBER
        compile_cmd = build_recipe(vlc, modules, source, object_path)
        run(compile_cmd, cwd=modules)
        filetype = run(['/usr/bin/file', '-b', str(object_path)]).decode()
        if 'Mach-O 64-bit object arm64' not in filetype:
            raise SystemExit(f'incorrect architecture: {filetype}')
        original_object = modules / 'audio_filter/channel_mixer' / MEMBER
        nm = lambda p: run(['xcrun', 'nm', '-gUj', str(p)]).decode().splitlines()
        exported = sorted(nm(object_path))
        if exported != sorted(nm(original_object)) or len(exported) != 4:
            raise SystemExit(f'module exports changed: {exported}')
        object_symbols = run(['xcrun', 'nm', str(object_path)]).decode()
        if not re.search(r' t _DoWork_quad_to_stereo$', object_symbols, re.MULTILINE):
            raise SystemExit('quad mixer is absent in the object')
        for path, want in digests.items():
            checked(Path(path), want)
        receipt = {
            'inputs': digests, 'sourceSHA256': digest(source),
            'member': MEMBER, 'objectSHA256': digest(object_path),
            'globalDefinitions': exported, 'hostCompileCommands': host_commands,
            'objectCompileCommand': compile_cmd, 'objectCompileCwd': str(modules),
            'emitsAudioModuleOnly': True, 'archiveLinked': False,
            'wrapperLinked': False, 'appBuilt': False, 'deviceTested': False,
        }
        if args.output:
            out = args.output.resolve()
            allowed = [(ROOT / 'build').resolve(), Path(tempfile.gettempdir()).resolve()]
            if not any(top in out.parents for top in allowed):
                raise SystemExit('outputs must be inside the feature build directory or scratch')
            if vlc in out.parents:
                raise SystemExit('cannot write into the frozen VLC tree')
            out.mkdir(parents=False, exist_ok=False)
            shutil.copyfile(object_path, out / MEMBER)
            checked(out / MEMBER, receipt['objectSHA256'])
            (out / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
        print('PASS iOS arm64 production object; same static module exports; no relink')


if __name__ == '__main__':
    main()
