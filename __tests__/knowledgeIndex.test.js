/* eslint-env node, jest */
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const {execFileSync, spawnSync} = require('child_process');

const REPO_ROOT = path.resolve(__dirname, '..');
const CLI_PATH = path.join(REPO_ROOT, 'scripts', 'knowledge-index.cjs');

function git(cwd, args) {
  return execFileSync('git', ['-C', cwd, ...args], {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
  }).trim();
}

function runCli(repoDir, subArgs) {
  const res = spawnSync(process.execPath, [CLI_PATH, ...subArgs, '--root', repoDir], {
    encoding: 'utf8',
  });
  return {
    status: res.status,
    stdout: res.stdout || '',
    stderr: res.stderr || '',
  };
}

function makeTempFixture() {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), 'orvex-kidx-'));
  const repo = path.join(base, 'repo');
  const outside = path.join(base, 'outside');
  fs.mkdirSync(repo, {recursive: true});
  fs.mkdirSync(outside, {recursive: true});
  fs.writeFileSync(path.join(outside, 'secret.txt'), 'OUTSIDE_SECRET_DO_NOT_READ\n', 'utf8');

  git(repo, ['init']);
  git(repo, ['config', 'user.email', 'test@orvex.local']);
  git(repo, ['config', 'user.name', 'Orvex Test']);

  const files = {
    'docs/cap.md': '# 能力文档\n\n## 正常章节\n正文内容。\n',
    'docs/dup.md': '# 重复标题文档\n\n## 重复节\n第一段。\n\n## 重复节\n第二段。\n',
    'docs/history.md': '# 历史实验\n\n旧候选。\n',
    'src/media/alpha.ts': "export const MEDIA_KEY = '@orvex/media/v1';\nexport function runMedia() { return 'ok'; }\nexport function markX() {}\n",
    'src/metadata/beta.ts': "export const META_KEY = '@orvex/meta/v1';\n// 注释里的 '@orvex/comment-only/v1' 不应被提取\nexport const dyn = (id: string) => `@orvex/dyn/${id}`;\n",
    'src/shared.ts': "export const sharedToken = 'literalTarget';\nconst second = 'literalTarget';\nexport {second};\n",
    'src/unrelated.ts': 'export const unrelated = 1;\n',
    'specs/OrvexSampleNativeComponent.ts': [
      "import type {HostComponent, ViewProps} from 'react-native';",
      "import type {CodegenTypes} from 'react-native';",
      "import {codegenNativeComponent} from 'react-native';",
      'export type SampleEvent = Readonly<{ok: boolean}>;',
      'export interface NativeProps extends ViewProps {',
      '  enabled?: boolean;',
      '  onSample?: CodegenTypes.DirectEventHandler<SampleEvent>;',
      '}',
      "export default codegenNativeComponent<NativeProps>('OrvexSample') as HostComponent<NativeProps>;",
      '',
    ].join('\n'),
    'specs/OrvexDynNativeComponent.ts': [
      "import {codegenNativeComponent} from 'react-native';",
      'import type {ExternalProps} from "./other";',
      'const compName = "Dyn";',
      'export default codegenNativeComponent<ExternalProps>(compName);',
      '',
    ].join('\n'),
    'ios/OrvexRN/SampleModule.mm': [
      '@implementation SampleObjCModule',
      'RCT_EXPORT_MODULE()',
      'RCT_EXPORT_METHOD(doWork:(NSString *)arg',
      '                  resolver:(RCTPromiseResolveBlock)resolve',
      '                  rejecter:(RCTPromiseRejectBlock)reject) {}',
      'RCT_REMAP_METHOD(aliasMethod, realMethod:(NSString *)name) {}',
      '- (void)emit {',
      '  [self sendEventWithName:@"onStaticSample" body:@{}];',
      '  NSString *dynName = @"dyn";',
      '  [self sendEventWithName:dynName body:@{}];',
      '}',
      '@end',
      '',
    ].join('\n'),
  };

  for (const [rel, content] of Object.entries(files)) {
    const abs = path.join(repo, rel);
    fs.mkdirSync(path.dirname(abs), {recursive: true});
    fs.writeFileSync(abs, content, 'utf8');
  }

  const manifest = {
    schema_version: 1,
    repository: 'mayoiboshi/orvex_rn',
    entries: [
      {
        id: 'capability.media-part',
        kind: 'capability',
        title: '媒体示例',
        summary: '覆盖 src/media 与共享文件。',
        aliases: ['同名词', '媒体'],
        lifecycle: 'active',
        path: 'docs/cap.md',
        heading: '正常章节',
        refs: ['capability.meta-part'],
        sources: [
          {
            kind: 'code',
            path: 'src/media/alpha.ts',
            locator: {kind: 'literal', value: 'runMedia'},
            purpose: '媒体入口',
          },
          {
            kind: 'code',
            path: 'src/shared.ts',
            locator: {kind: 'literal', value: 'literalTarget'},
            purpose: '共享工具（允许 literal 多次命中）',
          },
        ],
        watch: [{path: 'src/media', scope: 'tree'}],
        review: null,
      },
      {
        id: 'capability.meta-part',
        kind: 'capability',
        title: '元数据示例',
        summary: '覆盖 src/metadata 与共享文件，避免与 src/media 混淆。',
        aliases: ['同名词', '资料'],
        lifecycle: 'active',
        path: 'docs/cap.md',
        refs: ['capability.media-part'],
        sources: [
          {
            kind: 'code',
            path: 'src/metadata/beta.ts',
            purpose: '元数据入口',
          },
          {
            kind: 'code',
            path: 'src/shared.ts',
            purpose: '共享文件多条目命中验证',
          },
        ],
        watch: [
          {path: 'src/metadata', scope: 'tree'},
          {path: 'docs/knowledge', scope: 'tree'},
        ],
        review: null,
      },
      {
        id: 'capability.legacy-candidate',
        kind: 'capability',
        title: '历史候选实现',
        summary: '旧候选实现保留历史上下文。',
        aliases: ['同名词', '旧候选'],
        lifecycle: 'historical',
        path: 'docs/history.md',
        refs: [],
        sources: [
          {
            kind: 'history',
            path: 'docs/history.md',
            purpose: '历史说明',
          },
          {
            kind: 'verification',
            path: 'docs/history.md',
            evidence_mode: 'recorded',
            scope: ['旧Mac构建'],
            execution_commit: null,
            purpose: '缺少实机记录',
            limitations: ['未签名未装机'],
          },
        ],
        watch: [],
        review: null,
      },
    ],
  };

  const manifestAbs = path.join(repo, 'docs/knowledge/manifest.json');
  fs.mkdirSync(path.dirname(manifestAbs), {recursive: true});
  fs.writeFileSync(manifestAbs, `${JSON.stringify(manifest, null, 2)}\n`, 'utf8');

  git(repo, ['add', '-A']);
  git(repo, ['commit', '-m', 'init fixture']);

  return {
    base,
    repo,
    outside,
    cleanup: () => fs.rmSync(base, {recursive: true, force: true}),
  };
}

function readManifest(repo) {
  return JSON.parse(fs.readFileSync(path.join(repo, 'docs/knowledge/manifest.json'), 'utf8'));
}

function writeManifest(repo, manifest) {
  fs.writeFileSync(
    path.join(repo, 'docs/knowledge/manifest.json'),
    `${JSON.stringify(manifest, null, 2)}\n`,
    'utf8',
  );
}

describe('knowledge-index CLI behavior', () => {
  test('check fails without creating files when generated outputs are missing; build is idempotent and read-only check preserves all files', () => {
    const fx = makeTempFixture();
    try {
      const checkBefore = runCli(fx.repo, ['check', '--json']);
      expect(checkBefore.status).toBe(1);
      expect(fs.existsSync(path.join(fx.repo, 'docs/INDEX.md'))).toBe(false);
      expect(fs.existsSync(path.join(fx.repo, 'docs/knowledge/generated/storage-keys.json'))).toBe(
        false,
      );

      const build1 = runCli(fx.repo, ['build', '--json']);
      expect(build1.status).toBe(0);
      const b1Json = JSON.parse(build1.stdout);
      expect(b1Json.written_files).toHaveLength(3);

      const idx1 = fs.readFileSync(path.join(fx.repo, 'docs/INDEX.md'), 'utf8');
      const keys1 = fs.readFileSync(
        path.join(fx.repo, 'docs/knowledge/generated/storage-keys.json'),
        'utf8',
      );
      const nat1 = fs.readFileSync(
        path.join(fx.repo, 'docs/knowledge/generated/native-interfaces.json'),
        'utf8',
      );
      const man1 = fs.readFileSync(path.join(fx.repo, 'docs/knowledge/manifest.json'), 'utf8');

      const build2 = runCli(fx.repo, ['build', '--json']);
      expect(build2.status).toBe(0);
      expect(JSON.parse(build2.stdout).written_files).toEqual([]);
      expect(fs.readFileSync(path.join(fx.repo, 'docs/INDEX.md'), 'utf8')).toBe(idx1);
      expect(fs.readFileSync(path.join(fx.repo, 'docs/knowledge/manifest.json'), 'utf8')).toBe(
        man1,
      );

      const checkAfter = runCli(fx.repo, ['check', '--json']);
      expect(checkAfter.status).toBe(0);
      // Unreviewed active entries still fail --strict-review.
      const strictUnreviewed = runCli(fx.repo, ['check', '--strict-review', '--json']);
      expect(strictUnreviewed.status).toBe(1);

      expect(keys1).toBeTruthy();
      expect(nat1).toBeTruthy();
    } finally {
      fx.cleanup();
    }
  });

  test('review updates only the specified entry, tracks source/doc/manifest changes, and ignores unrelated files & staged deletions after review', () => {
    const fx = makeTempFixture();
    try {
      const baseCommit = git(fx.repo, ['rev-parse', 'HEAD']);
      expect(runCli(fx.repo, ['build']).status).toBe(0);

      // Review only capability.media-part; meta-part remains unreviewed.
      const rev1 = runCli(fx.repo, [
        'review',
        '--id',
        'capability.media-part',
        '--reason',
        '核对媒体源码与主文档章节',
      ]);
      expect(rev1.status).toBe(0);

      const st1 = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(st1.entries.find(e => e.id === 'capability.media-part').status).toBe('unchanged');
      expect(st1.entries.find(e => e.id === 'capability.meta-part').status).toBe('unreviewed');

      // Re-building INDEX or reviewing another entry does not invalidate capability.media-part (no self-reference).
      expect(
        runCli(fx.repo, [
          'review',
          '--id',
          'capability.meta-part',
          '--reason',
          '核对元数据源码与tree watch',
        ]).status,
      ).toBe(0);
      expect(runCli(fx.repo, ['build']).status).toBe(0);
      expect(runCli(fx.repo, ['check', '--strict-review']).status).toBe(0);

      // Editing an unrelated file keeps both unchanged.
      fs.writeFileSync(path.join(fx.repo, 'src/unrelated.ts'), 'export const unrelated = 2;\n');
      const stUnrelated = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(stUnrelated.summary.unchanged).toBe(2);

      // Modifying src/media impacts ONLY capability.media-part (and NOT src/metadata).
      fs.writeFileSync(
        path.join(fx.repo, 'src/media/extra.ts'),
        'export const addedUntracked = true;\n',
      );
      const imp1 = JSON.parse(
        runCli(fx.repo, ['impact', '--base', baseCommit, '--json']).stdout,
      );
      const impIds1 = imp1.impacted_entries.map(e => e.id);
      expect(impIds1).toContain('capability.media-part');
      expect(impIds1).not.toContain('capability.meta-part');

      // Shared file hits BOTH entries via impact and invalidates review without failing default check.
      fs.writeFileSync(
        path.join(fx.repo, 'src/shared.ts'),
        "export const sharedToken = 'literalTarget'; // changed\n",
      );
      const impShared = JSON.parse(
        runCli(fx.repo, ['impact', '--base', baseCommit, '--json']).stdout,
      );
      expect(impShared.impacted_entries.map(e => e.id)).toEqual(
        expect.arrayContaining(['capability.media-part', 'capability.meta-part']),
      );
      expect(runCli(fx.repo, ['check']).status).toBe(0);
      expect(runCli(fx.repo, ['check', '--strict-review']).status).toBe(1);

      // Re-review both after source changes.
      expect(
        runCli(fx.repo, ['review', '--id', 'capability.media-part', '--reason', '复核共享改动'])
          .status,
      ).toBe(0);
      expect(
        runCli(fx.repo, ['review', '--id', 'capability.meta-part', '--reason', '复核共享改动'])
          .status,
      ).toBe(0);
      expect(runCli(fx.repo, ['check', '--strict-review']).status).toBe(0);

      // Delete watched file in src/media/, review it, then stage + commit deletion: digest must remain unchanged!
      fs.unlinkSync(path.join(fx.repo, 'src/media/extra.ts'));
      expect(
        runCli(fx.repo, ['review', '--id', 'capability.media-part', '--reason', '确认删除 extra.ts'])
          .status,
      ).toBe(0);
      const beforeStage = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(beforeStage.entries.find(e => e.id === 'capability.media-part').status).toBe(
        'unchanged',
      );

      git(fx.repo, ['add', '-A']);
      const afterStage = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(afterStage.entries.find(e => e.id === 'capability.media-part').status).toBe(
        'unchanged',
      );
      git(fx.repo, ['commit', '-m', 'commit deletion']);
      const afterCommit = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(afterCommit.entries.find(e => e.id === 'capability.media-part').status).toBe(
        'unchanged',
      );

      // Editing main doc invalidates review; modifying entry watch/sources also invalidates review.
      fs.appendFileSync(path.join(fx.repo, 'docs/cap.md'), '\n补充段落。\n');
      const afterDoc = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(afterDoc.entries.find(e => e.id === 'capability.media-part').status).toBe(
        'needs-review',
      );
      expect(
        runCli(fx.repo, ['review', '--id', 'capability.media-part', '--reason', '复核文档更新'])
          .status,
      ).toBe(0);
      const manEdited = readManifest(fx.repo);
      manEdited.entries[0].aliases.push('新别名');
      writeManifest(fx.repo, manEdited);
      const afterDefEdit = JSON.parse(runCli(fx.repo, ['status', '--json']).stdout);
      expect(afterDefEdit.entries.find(e => e.id === 'capability.media-part').status).toBe(
        'needs-review',
      );
    } finally {
      fx.cleanup();
    }
  });

  test('validates structural errors, duplicate heading ambiguity, forbidden manifest source, traversal, and external symlink without reading outside', () => {
    const fx = makeTempFixture();
    try {
      const cleanManifestObj = readManifest(fx.repo);
      const cloneManifest = () => JSON.parse(JSON.stringify(cleanManifestObj));

      // 1. Duplicate ID
      const mDup = cloneManifest();
      mDup.entries.push({...mDup.entries[0]});
      writeManifest(fx.repo, mDup);
      const rDup = runCli(fx.repo, ['check', '--json']);
      expect(rDup.status).toBe(1);
      expect(JSON.parse(rDup.stdout).error.code).toBe('DUPLICATE_ID');

      // 2. Dangling ref & invalid kind
      const mDangling = cloneManifest();
      mDangling.entries[0].refs = ['capability.missing'];
      writeManifest(fx.repo, mDangling);
      const rDangling = runCli(fx.repo, ['check', '--json']);
      expect(rDangling.status).toBe(1);
      expect(JSON.parse(rDangling.stdout).error.code).toBe('DANGLING_REF');

      const mKind = cloneManifest();
      mKind.entries[0].kind = 'unknown-kind';
      writeManifest(fx.repo, mKind);
      const rKind = runCli(fx.repo, ['check', '--json']);
      expect(rKind.status).toBe(1);
      expect(JSON.parse(rKind.stdout).error.code).toBe('INVALID_KIND');

      // 3. Ambiguous heading
      const mHeading = cloneManifest();
      mHeading.entries[0].path = 'docs/dup.md';
      mHeading.entries[0].heading = '重复节';
      writeManifest(fx.repo, mHeading);
      const rHeading = runCli(fx.repo, ['check', '--json']);
      expect(rHeading.status).toBe(1);
      expect(JSON.parse(rHeading.stdout).error.code).toBe('AMBIGUOUS_HEADING');

      // 4. Explicit source pointing to manifest.json is forbidden (tree watch already filters it).
      const mSelfRef = cloneManifest();
      mSelfRef.entries[0].sources.push({
        kind: 'spec',
        path: 'docs/knowledge/manifest.json',
        purpose: 'bad self ref',
      });
      writeManifest(fx.repo, mSelfRef);
      const rSelf = runCli(fx.repo, ['check', '--json']);
      expect(rSelf.status).toBe(1);
      expect(JSON.parse(rSelf.stdout).error.code).toBe('FORBIDDEN_SOURCE_PATH');

      // 5. Path traversal .. and symlink escaping repoRoot never read outside content.
      const mTrav = cloneManifest();
      mTrav.entries[0].sources[0].path = '../outside/secret.txt';
      writeManifest(fx.repo, mTrav);
      const rTrav = runCli(fx.repo, ['check', '--json']);
      expect(rTrav.status).toBe(1);
      expect(rTrav.stdout + rTrav.stderr).not.toContain('OUTSIDE_SECRET_DO_NOT_READ');

      writeManifest(fx.repo, cloneManifest());
      fs.symlinkSync(
        path.join(fx.outside, 'secret.txt'),
        path.join(fx.repo, 'src/media/leak.ts'),
      );
      const rSym = runCli(fx.repo, ['check', '--json']);
      expect(rSym.status).toBe(1);
      expect(JSON.parse(rSym.stdout).error.code).toBe('SYMLINK_ESCAPE');
      expect(rSym.stdout + rSym.stderr).not.toContain('OUTSIDE_SECRET_DO_NOT_READ');
    } finally {
      fx.cleanup();
    }
  });

  test('fact extractors accurately separate fixed vs dynamic keys, codegen props/events, multiline ObjC macros, and compile_status unknown', () => {
    const fx = makeTempFixture();
    try {
      expect(runCli(fx.repo, ['build']).status).toBe(0);
      const keysJson = JSON.parse(
        fs.readFileSync(path.join(fx.repo, 'docs/knowledge/generated/storage-keys.json'), 'utf8'),
      );
      expect(keysJson.keys.map(k => k.key)).toEqual(['@orvex/media/v1', '@orvex/meta/v1']);
      expect(keysJson.keys.map(k => k.key)).not.toContain('@orvex/comment-only/v1');
      expect(keysJson.dynamic_or_partial).toHaveLength(1);
      expect(keysJson.dynamic_or_partial[0].pattern_prefix).toBe('@orvex/dyn/');

      const nativeJson = JSON.parse(
        fs.readFileSync(
          path.join(fx.repo, 'docs/knowledge/generated/native-interfaces.json'),
          'utf8',
        ),
      );
      const sampleComp = nativeJson.codegen_components.find(
        c => c.component_name === 'OrvexSample',
      );
      expect(sampleComp.compile_status).toBe('unknown');
      expect(sampleComp.parse_completeness).toBe('complete');
      expect(sampleComp.props.map(p => p.name)).toContain('enabled');
      expect(sampleComp.events.map(e => e.name)).toEqual(['onSample']);

      const dynComp = nativeJson.codegen_components.find(
        c => c.path === 'specs/OrvexDynNativeComponent.ts',
      );
      expect(dynComp.parse_completeness).toBe('partial');

      const sampleMod = nativeJson.native_modules.find(m => m.module_name === 'SampleObjCModule');
      expect(sampleMod.compile_status).toBe('unknown');
      expect(sampleMod.methods.map(m => m.name)).toEqual(['doWork', 'aliasMethod']);
      expect(sampleMod.events).toEqual(['onStaticSample']);
      expect(nativeJson.unsupported.some(u => u.kind === 'dynamic_event_name')).toBe(true);
    } finally {
      fx.cleanup();
    }
  });

  test('find filters history by default, breaks ties deterministically, handles misses, and distinguishes exit codes 0 / 1 / 2', () => {
    const fx = makeTempFixture();
    try {
      expect(runCli(fx.repo, ['build']).status).toBe(0);

      // Tie-breaking by ID ascending when two active entries match '同名词' equally, and historical excluded by default.
      const tieRes = JSON.parse(runCli(fx.repo, ['find', '同名词', '--json']).stdout);
      expect(tieRes.results.map(r => r.id)).toEqual([
        'capability.media-part',
        'capability.meta-part',
      ]);

      // With --include-history, historical entry appears after active entries with limitation preserved.
      const withHist = JSON.parse(
        runCli(fx.repo, ['find', '同名词', '--include-history', '--json']).stdout,
      );
      expect(withHist.results.map(r => r.id)).toEqual([
        'capability.media-part',
        'capability.meta-part',
        'capability.legacy-candidate',
      ]);
      expect(withHist.results[2].verification_boundaries[0].limitations).toContain('未签名未装机');

      // Miss returns empty results and suggested queries (exit 0).
      const miss = runCli(fx.repo, ['find', '完全不存在的模块xyz', '--json']);
      expect(miss.status).toBe(0);
      const missJson = JSON.parse(miss.stdout);
      expect(missJson.results).toEqual([]);
      expect(missJson.suggested_source_queries.length).toBeGreaterThan(0);

      // Exit code 2 for invalid CLI base commit in impact (never falls back silently).
      const badBase = runCli(fx.repo, ['impact', '--base', 'deadbeefdeadbeef', '--json']);
      expect(badBase.status).toBe(2);
      expect(JSON.parse(badBase.stdout).error.code).toBe('INVALID_BASE');

      // Exit code 2 for invalid review reason.
      const badReview = runCli(fx.repo, [
        'review',
        '--id',
        'capability.media-part',
        '--reason',
        '更新',
        '--json',
      ]);
      expect(badReview.status).toBe(2);
    } finally {
      fx.cleanup();
    }
  });
});
