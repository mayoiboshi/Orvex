/* eslint-env node */
'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const {execFileSync} = require('child_process');
const ts = require('typescript');

const SCHEMA_VERSION = 1;
const FORMAT_VERSION = 1;
const EXPECTED_REPOSITORY = 'mayoiboshi/orvex_rn';

const MANIFEST_REL_PATH = 'docs/knowledge/manifest.json';
const INDEX_REL_PATH = 'docs/INDEX.md';
const GENERATED_DIR_REL = 'docs/knowledge/generated';
const STORAGE_KEYS_REL_PATH = 'docs/knowledge/generated/storage-keys.json';
const NATIVE_INTERFACES_REL_PATH = 'docs/knowledge/generated/native-interfaces.json';

const VALID_KINDS = new Set(['capability', 'contract', 'flow']);
const VALID_LIFECYCLES = new Set(['active', 'experimental', 'historical', 'deprecated']);
const VALID_SOURCE_KINDS = new Set([
  'spec',
  'code',
  'codegen',
  'decision',
  'test',
  'verification',
  'build',
  'patch',
  'history',
]);
const VALID_TEST_LEVELS = new Set([
  'logic',
  'component-mock',
  'source-contract',
  'native-host',
  'ui-simulator',
  'device',
]);
const VALID_EVIDENCE_MODES = new Set(['recorded', 'executed']);
const VALID_WATCH_SCOPES = new Set(['file', 'tree']);

const TOP_LEVEL_KEYS = new Set(['schema_version', 'repository', 'entries']);
const ENTRY_KEYS = new Set([
  'id',
  'kind',
  'title',
  'summary',
  'aliases',
  'lifecycle',
  'path',
  'heading',
  'refs',
  'sources',
  'watch',
  'review',
]);
const SOURCE_KEYS = new Set([
  'kind',
  'path',
  'purpose',
  'locator',
  'test_level',
  'command',
  'evidence_mode',
  'scope',
  'execution_commit',
  'environment',
  'result',
  'limitations',
]);
const LOCATOR_KEYS = new Set(['kind', 'value']);
const WATCH_KEYS = new Set(['path', 'scope']);
const REVIEW_KEYS = new Set([
  'reviewed_commit',
  'reviewed_on',
  'source_digest',
  'content_digest',
  'note',
]);

const FORBIDDEN_EXACT_PATHS = new Set([MANIFEST_REL_PATH, INDEX_REL_PATH]);
const FORBIDDEN_DIR_PREFIXES = [
  GENERATED_DIR_REL,
  'node_modules',
  'build',
  'ios/Pods',
  '.git',
];
const BINARY_EXTENSIONS = new Set([
  '.png',
  '.jpg',
  '.jpeg',
  '.webp',
  '.heic',
  '.gif',
  '.ico',
  '.pdf',
  '.mp4',
  '.mkv',
  '.mov',
  '.ts_seg',
  '.bin',
  '.gguf',
  '.otf',
  '.ttf',
  '.ttc',
  '.a',
  '.dylib',
  '.o',
  '.zip',
  '.tar',
  '.gz',
  '.xz',
  '.plist',
]);

class KnowledgeError extends Error {
  constructor(exitCode, code, message, extra = {}) {
    super(message);
    this.exitCode = exitCode;
    this.code = code;
    this.entry_id = extra.entry_id ?? null;
    this.path = extra.path ?? null;
  }
}

function toPosix(p) {
  return p.split(path.sep).join('/');
}

function normalizeNewlines(text) {
  return text.replace(/\r\n/g, '\n');
}

function sha256Text(text) {
  return crypto.createHash('sha256').update(normalizeNewlines(text), 'utf8').digest('hex');
}

function isPlainObject(v) {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}

function validateAllowedKeys(obj, allowed, contextLabel, entryId, filePath) {
  for (const key of Object.keys(obj)) {
    if (!allowed.has(key)) {
      throw new KnowledgeError(
        1,
        'UNKNOWN_FIELD',
        `${contextLabel} 包含未在协议中登记的字段: ${key}`,
        {entry_id: entryId, path: filePath},
      );
    }
  }
}

function isExcludedRelPath(relPath) {
  if (FORBIDDEN_EXACT_PATHS.has(relPath)) return true;
  if (relPath.startsWith('.metro-health-check')) return true;
  for (const prefix of FORBIDDEN_DIR_PREFIXES) {
    if (relPath === prefix || relPath.startsWith(`${prefix}/`)) return true;
  }
  if (relPath.includes('.xcframework/')) return true;
  return false;
}

function isBinaryBuffer(buf, relPath) {
  const ext = path.posix.extname(relPath).toLowerCase();
  if (BINARY_EXTENSIONS.has(ext) && ext !== '.plist') {
    return true;
  }
  const sampleLen = Math.min(buf.length, 4096);
  for (let i = 0; i < sampleLen; i++) {
    if (buf[i] === 0) return true;
  }
  if (ext === '.plist') {
    const head = buf.subarray(0, 8).toString('ascii');
    if (head.startsWith('bplist')) return true;
  }
  return false;
}

function getRepoRealRoot(repoRoot) {
  try {
    return fs.realpathSync(repoRoot);
  } catch (err) {
    throw new KnowledgeError(2, 'REPO_ROOT_UNAVAILABLE', `仓库根目录不可访问: ${err.message}`, {
      path: repoRoot,
    });
  }
}

function normalizeRelPath(raw, entryId) {
  if (typeof raw !== 'string' || !raw.trim()) {
    throw new KnowledgeError(1, 'INVALID_PATH', '路径不能为空', {
      entry_id: entryId,
      path: String(raw),
    });
  }
  const trimmed = raw.trim();
  if (trimmed.includes('\0') || trimmed.includes('\\')) {
    throw new KnowledgeError(1, 'UNSAFE_PATH', `路径包含非法字符: ${raw}`, {
      entry_id: entryId,
      path: raw,
    });
  }
  if (path.isAbsolute(trimmed) || path.posix.isAbsolute(trimmed)) {
    throw new KnowledgeError(1, 'UNSAFE_PATH', `禁止使用绝对路径: ${raw}`, {
      entry_id: entryId,
      path: raw,
    });
  }
  const normalized = path.posix.normalize(trimmed).replace(/\/+$/, '');
  if (
    !normalized ||
    normalized === '.' ||
    normalized === '..' ||
    normalized.startsWith('../')
  ) {
    throw new KnowledgeError(1, 'UNSAFE_PATH', `路径越界仓库边界: ${raw}`, {
      entry_id: entryId,
      path: raw,
    });
  }
  return normalized;
}

function assertInsideRepoRealPath(repoRealRoot, absTarget, relPath, entryId) {
  let cursor = absTarget;
  const unresolvedSuffix = [];
  while (true) {
    try {
      const lstat = fs.lstatSync(cursor);
      const realCursor = fs.realpathSync(cursor);
      const relFromRoot = path.relative(repoRealRoot, realCursor);
      if (
        relFromRoot === '..' ||
        relFromRoot.startsWith(`..${path.sep}`) ||
        path.isAbsolute(relFromRoot)
      ) {
        throw new KnowledgeError(
          1,
          'SYMLINK_ESCAPE',
          `符号链接指向仓库外部，已拒绝访问: ${relPath}`,
          {entry_id: entryId, path: relPath},
        );
      }
      if (lstat.isSymbolicLink() && unresolvedSuffix.length === 0) {
        return realCursor;
      }
      return realCursor;
    } catch (err) {
      if (err instanceof KnowledgeError) throw err;
      if (err && err.code === 'ENOENT') {
        const parent = path.dirname(cursor);
        if (parent === cursor) break;
        unresolvedSuffix.push(path.basename(cursor));
        cursor = parent;
        continue;
      }
      if (err && (err.code === 'EACCES' || err.code === 'EPERM' || err.code === 'EIO')) {
        throw new KnowledgeError(2, 'IO_ERROR', `读取路径失败 (${err.code}): ${relPath}`, {
          entry_id: entryId,
          path: relPath,
        });
      }
      throw new KnowledgeError(
        1,
        'SYMLINK_ESCAPE',
        `无法解析真实路径 (${err && err.code ? err.code : 'ERR'}): ${relPath}`,
        {entry_id: entryId, path: relPath},
      );
    }
  }
  return null;
}

function runGit(repoRoot, args, allowFailure = false) {
  try {
    return execFileSync('git', ['-C', repoRoot, ...args], {
      encoding: null,
      maxBuffer: 32 * 1024 * 1024,
      stdio: ['ignore', 'pipe', 'pipe'],
    });
  } catch (err) {
    if (allowFailure) return null;
    const stderr = err && err.stderr ? err.stderr.toString('utf8').trim() : err.message;
    throw new KnowledgeError(2, 'GIT_ERROR', `Git 命令失败 (git ${args.join(' ')}): ${stderr}`);
  }
}

function listGitWorkingTreeFiles(repoRoot, repoRealRoot) {
  const trackedBuf = runGit(repoRoot, ['ls-files', '-z']);
  const untrackedBuf = runGit(repoRoot, ['ls-files', '--others', '--exclude-standard', '-z']);
  const allSet = new Set();
  for (const buf of [trackedBuf, untrackedBuf]) {
    if (!buf) continue;
    const parts = buf.toString('utf8').split('\0');
    for (const raw of parts) {
      if (!raw) continue;
      const clean = toPosix(raw).replace(/\/+$/, '');
      if (clean) allSet.add(clean);
    }
  }
  const existing = [];
  for (const relPath of [...allSet].sort()) {
    const abs = path.join(repoRoot, ...relPath.split('/'));
    let lstat;
    try {
      lstat = fs.lstatSync(abs);
    } catch (err) {
      if (err && err.code === 'ENOENT') continue;
      throw new KnowledgeError(2, 'IO_ERROR', `无法读取文件状态: ${relPath}`, {path: relPath});
    }
    if (lstat.isSymbolicLink()) {
      assertInsideRepoRealPath(repoRealRoot, abs, relPath, null);
    }
    let stat;
    try {
      stat = fs.statSync(abs);
    } catch (err) {
      if (err && err.code === 'ENOENT') continue;
      throw new KnowledgeError(2, 'IO_ERROR', `无法读取文件: ${relPath}`, {path: relPath});
    }
    if (stat.isFile()) {
      existing.push(relPath);
    }
  }
  return existing;
}

function readRepoFileSafe(repoRoot, repoRealRoot, relPath, entryId, allowBinary = false) {
  const abs = path.join(repoRoot, ...relPath.split('/'));
  assertInsideRepoRealPath(repoRealRoot, abs, relPath, entryId);
  let stat;
  try {
    stat = fs.statSync(abs);
  } catch (err) {
    if (err && err.code === 'ENOENT') {
      throw new KnowledgeError(1, 'MISSING_FILE', `引用的文件不存在: ${relPath}`, {
        entry_id: entryId,
        path: relPath,
      });
    }
    throw new KnowledgeError(2, 'IO_ERROR', `读取文件失败: ${relPath}`, {
      entry_id: entryId,
      path: relPath,
    });
  }
  if (!stat.isFile()) {
    throw new KnowledgeError(1, 'NOT_A_FILE', `目标路径不是普通文件: ${relPath}`, {
      entry_id: entryId,
      path: relPath,
    });
  }
  let buf;
  try {
    buf = fs.readFileSync(abs);
  } catch (err) {
    throw new KnowledgeError(2, 'IO_ERROR', `读取文件内容失败 (${err.code}): ${relPath}`, {
      entry_id: entryId,
      path: relPath,
    });
  }
  if (!allowBinary && isBinaryBuffer(buf, relPath)) {
    throw new KnowledgeError(
      1,
      'BINARY_SOURCE',
      `显式来源不能指向二进制文件（请改登记文本配置或验证记录）: ${relPath}`,
      {entry_id: entryId, path: relPath},
    );
  }
  return buf.toString('utf8');
}

function extractMarkdownHeadings(markdownText) {
  const lines = normalizeNewlines(markdownText).split('\n');
  const headings = [];
  let inFence = false;
  let fenceChar = '';
  for (const line of lines) {
    const trimmed = line.trim();
    const fenceMatch = trimmed.match(/^(`{3,}|~{3,})/);
    if (fenceMatch) {
      const marker = fenceMatch[1][0];
      if (!inFence) {
        inFence = true;
        fenceChar = marker;
      } else if (marker === fenceChar) {
        inFence = false;
        fenceChar = '';
      }
      continue;
    }
    if (inFence) continue;
    const hMatch = line.match(/^\s{0,3}(#{1,6})\s+(.+?)\s*$/);
    if (hMatch) {
      const text = hMatch[2].replace(/\s+#+\s*$/, '').trim();
      headings.push(text);
    }
  }
  return headings;
}

function loadManifest(repoRoot, repoRealRoot) {
  const absManifest = path.join(repoRoot, ...MANIFEST_REL_PATH.split('/'));
  assertInsideRepoRealPath(repoRealRoot, absManifest, MANIFEST_REL_PATH, null);
  let rawText;
  try {
    rawText = fs.readFileSync(absManifest, 'utf8');
  } catch (err) {
    if (err && err.code === 'ENOENT') {
      throw new KnowledgeError(1, 'MISSING_MANIFEST', `缺少知识清单: ${MANIFEST_REL_PATH}`, {
        path: MANIFEST_REL_PATH,
      });
    }
    throw new KnowledgeError(2, 'IO_ERROR', `无法读取知识清单: ${err.message}`, {
      path: MANIFEST_REL_PATH,
    });
  }
  let manifest;
  try {
    manifest = JSON.parse(rawText);
  } catch (err) {
    throw new KnowledgeError(1, 'INVALID_JSON', `manifest.json 解析失败: ${err.message}`, {
      path: MANIFEST_REL_PATH,
    });
  }
  return manifest;
}

function canonicalizeForDigest(value) {
  if (Array.isArray(value)) {
    return value.map(item => canonicalizeForDigest(item));
  }
  if (isPlainObject(value)) {
    const out = {};
    for (const key of Object.keys(value).sort()) {
      out[key] = canonicalizeForDigest(value[key]);
    }
    return out;
  }
  return value;
}

function computeEntryDefinitionDigest(entry) {
  const copy = {
    id: entry.id,
    kind: entry.kind,
    title: entry.title,
    summary: entry.summary,
    aliases: entry.aliases,
    lifecycle: entry.lifecycle,
    path: entry.path,
    ...(entry.heading !== undefined ? {heading: entry.heading} : {}),
    refs: entry.refs,
    sources: entry.sources,
    watch: entry.watch,
  };
  return sha256Text(JSON.stringify(canonicalizeForDigest(copy)));
}

function expandWatchFiles(repoRoot, repoRealRoot, watchItem, allGitFiles, entryId) {
  const rel = watchItem.path;
  const abs = path.join(repoRoot, ...rel.split('/'));
  assertInsideRepoRealPath(repoRealRoot, abs, rel, entryId);
  let stat;
  try {
    stat = fs.statSync(abs);
  } catch (err) {
    if (err && err.code === 'ENOENT') {
      throw new KnowledgeError(1, 'MISSING_WATCH_TARGET', `watch 路径不存在: ${rel}`, {
        entry_id: entryId,
        path: rel,
      });
    }
    throw new KnowledgeError(2, 'IO_ERROR', `读取 watch 目标失败: ${rel}`, {
      entry_id: entryId,
      path: rel,
    });
  }
  if (watchItem.scope === 'file') {
    if (!stat.isFile()) {
      throw new KnowledgeError(1, 'INVALID_WATCH_SCOPE', `watch file 不是普通文件: ${rel}`, {
        entry_id: entryId,
        path: rel,
      });
    }
    return isExcludedRelPath(rel) ? [] : [rel];
  }
  if (!stat.isDirectory()) {
    throw new KnowledgeError(1, 'INVALID_WATCH_SCOPE', `watch tree 不是目录: ${rel}`, {
      entry_id: entryId,
      path: rel,
    });
  }
  const matched = [];
  for (const candidate of allGitFiles) {
    if (candidate === rel || candidate.startsWith(`${rel}/`)) {
      if (isExcludedRelPath(candidate)) continue;
      matched.push(candidate);
    }
  }
  // Also walk subdirectories in watched tree to catch symlinks escaping repoRoot.
  const stack = [
    {
      dirAbs: abs,
      dirRel: rel,
    },
  ];
  while (stack.length > 0) {
    const current = stack.pop();
    const entries = fs.readdirSync(current.dirAbs, {withFileTypes: true});
    for (const dirent of entries) {
      const subRel = `${current.dirRel}/${dirent.name}`;
      if (isExcludedRelPath(subRel)) continue;
      const subAbs = path.join(current.dirAbs, dirent.name);
      if (dirent.isSymbolicLink()) {
        assertInsideRepoRealPath(repoRealRoot, subAbs, subRel, entryId);
      } else if (dirent.isDirectory()) {
        stack.push({dirAbs: subAbs, dirRel: subRel});
      }
    }
  }
  return matched;
}

function validateAndInspect(repoRoot) {
  const repoRealRoot = getRepoRealRoot(repoRoot);
  const manifest = loadManifest(repoRoot, repoRealRoot);
  if (!isPlainObject(manifest)) {
    throw new KnowledgeError(1, 'INVALID_MANIFEST', 'manifest 顶层必须是对象', {
      path: MANIFEST_REL_PATH,
    });
  }
  validateAllowedKeys(manifest, TOP_LEVEL_KEYS, 'manifest 顶层', null, MANIFEST_REL_PATH);
  if (manifest.schema_version !== SCHEMA_VERSION) {
    throw new KnowledgeError(
      1,
      'UNSUPPORTED_SCHEMA',
      `仅支持 schema_version=${SCHEMA_VERSION}`,
      {path: MANIFEST_REL_PATH},
    );
  }
  if (typeof manifest.repository !== 'string' || !manifest.repository.trim()) {
    throw new KnowledgeError(1, 'INVALID_REPOSITORY', 'repository 必须是非空字符串', {
      path: MANIFEST_REL_PATH,
    });
  }
  if (!Array.isArray(manifest.entries)) {
    throw new KnowledgeError(1, 'INVALID_ENTRIES', 'entries 必须是数组', {
      path: MANIFEST_REL_PATH,
    });
  }

  const allGitFiles = listGitWorkingTreeFiles(repoRoot, repoRealRoot);
  const fileTextCache = new Map();
  const headingsCache = new Map();
  const seenIds = new Set();

  function readCachedText(relPath, entryId) {
    if (fileTextCache.has(relPath)) return fileTextCache.get(relPath);
    const text = readRepoFileSafe(repoRoot, repoRealRoot, relPath, entryId, false);
    fileTextCache.set(relPath, text);
    return text;
  }

  function getCachedHeadings(relPath, entryId) {
    if (headingsCache.has(relPath)) return headingsCache.get(relPath);
    const text = readCachedText(relPath, entryId);
    const headings = extractMarkdownHeadings(text);
    headingsCache.set(relPath, headings);
    return headings;
  }

  const normalizedEntries = [];
  for (let idx = 0; idx < manifest.entries.length; idx++) {
    const entry = manifest.entries[idx];
    if (!isPlainObject(entry)) {
      throw new KnowledgeError(1, 'INVALID_ENTRY', `entries[${idx}] 必须是对象`);
    }
    const idForErr = typeof entry.id === 'string' ? entry.id : `entries[${idx}]`;
    validateAllowedKeys(entry, ENTRY_KEYS, `条目 ${idForErr}`, idForErr, MANIFEST_REL_PATH);

    for (const reqKey of [
      'id',
      'kind',
      'title',
      'summary',
      'aliases',
      'lifecycle',
      'path',
      'refs',
      'sources',
      'watch',
    ]) {
      if (entry[reqKey] === undefined) {
        throw new KnowledgeError(1, 'MISSING_FIELD', `条目 ${idForErr} 缺少必填字段 ${reqKey}`, {
          entry_id: idForErr,
        });
      }
    }
    if (!('review' in entry)) {
      throw new KnowledgeError(1, 'MISSING_FIELD', `条目 ${idForErr} 缺少必填字段 review`, {
        entry_id: idForErr,
      });
    }

    if (typeof entry.id !== 'string' || !/^(capability|contract|flow)\.[a-z0-9-]+$/.test(entry.id)) {
      throw new KnowledgeError(
        1,
        'INVALID_ID',
        `条目 ID 格式无效（需为 capability/contract/flow.<kebab-case>）: ${entry.id}`,
        {entry_id: idForErr},
      );
    }
    if (seenIds.has(entry.id)) {
      throw new KnowledgeError(1, 'DUPLICATE_ID', `发现重复条目 ID: ${entry.id}`, {
        entry_id: entry.id,
      });
    }
    seenIds.add(entry.id);

    if (!VALID_KINDS.has(entry.kind)) {
      throw new KnowledgeError(1, 'INVALID_KIND', `无效的 kind: ${entry.kind}`, {
        entry_id: entry.id,
      });
    }
    if (!entry.id.startsWith(`${entry.kind}.`)) {
      throw new KnowledgeError(
        1,
        'KIND_PREFIX_MISMATCH',
        `ID 前缀与 kind (${entry.kind}) 不一致: ${entry.id}`,
        {entry_id: entry.id},
      );
    }
    if (typeof entry.title !== 'string' || !entry.title.trim()) {
      throw new KnowledgeError(1, 'INVALID_TITLE', `条目 ${entry.id} title 不能为空`, {
        entry_id: entry.id,
      });
    }
    if (typeof entry.summary !== 'string' || !entry.summary.trim()) {
      throw new KnowledgeError(1, 'INVALID_SUMMARY', `条目 ${entry.id} summary 不能为空`, {
        entry_id: entry.id,
      });
    }
    if (!Array.isArray(entry.aliases) || entry.aliases.some(a => typeof a !== 'string')) {
      throw new KnowledgeError(1, 'INVALID_ALIASES', `条目 ${entry.id} aliases 必须是字符串数组`, {
        entry_id: entry.id,
      });
    }
    if (!VALID_LIFECYCLES.has(entry.lifecycle)) {
      throw new KnowledgeError(1, 'INVALID_LIFECYCLE', `无效的 lifecycle: ${entry.lifecycle}`, {
        entry_id: entry.id,
      });
    }

    const mainPath = normalizeRelPath(entry.path, entry.id);
    if (isExcludedRelPath(mainPath)) {
      throw new KnowledgeError(
        1,
        'FORBIDDEN_SOURCE_PATH',
        `条目主文档不可指向排除目录或自指文件: ${mainPath}`,
        {entry_id: entry.id, path: mainPath},
      );
    }
    const mainText = readCachedText(mainPath, entry.id);

    if (entry.heading !== undefined) {
      if (typeof entry.heading !== 'string' || !entry.heading.trim()) {
        throw new KnowledgeError(1, 'INVALID_HEADING', `条目 ${entry.id} heading 必须是非空字符串`, {
          entry_id: entry.id,
          path: mainPath,
        });
      }
      const matches = getCachedHeadings(mainPath, entry.id).filter(h => h === entry.heading);
      if (matches.length === 0) {
        throw new KnowledgeError(
          1,
          'MISSING_HEADING',
          `主文档 ${mainPath} 未找到标题: ${entry.heading}`,
          {entry_id: entry.id, path: mainPath},
        );
      }
      if (matches.length > 1) {
        throw new KnowledgeError(
          1,
          'AMBIGUOUS_HEADING',
          `主文档 ${mainPath} 标题不唯一（命中 ${matches.length} 次）: ${entry.heading}`,
          {entry_id: entry.id, path: mainPath},
        );
      }
    }

    if (!Array.isArray(entry.refs) || entry.refs.some(r => typeof r !== 'string' || !r.trim())) {
      throw new KnowledgeError(1, 'INVALID_REFS', `条目 ${entry.id} refs 必须是有效字符串数组`, {
        entry_id: entry.id,
      });
    }

    if (!Array.isArray(entry.sources) || entry.sources.length === 0) {
      throw new KnowledgeError(1, 'EMPTY_SOURCES', `条目 ${entry.id} sources 必须至少包含一项`, {
        entry_id: entry.id,
      });
    }

    const normalizedSources = [];
    for (let sIdx = 0; sIdx < entry.sources.length; sIdx++) {
      const src = entry.sources[sIdx];
      if (!isPlainObject(src)) {
        throw new KnowledgeError(1, 'INVALID_SOURCE', `条目 ${entry.id} sources[${sIdx}] 必须是对象`, {
          entry_id: entry.id,
        });
      }
      validateAllowedKeys(
        src,
        SOURCE_KEYS,
        `条目 ${entry.id} sources[${sIdx}]`,
        entry.id,
        typeof src.path === 'string' ? src.path : null,
      );
      if (!VALID_SOURCE_KINDS.has(src.kind)) {
        throw new KnowledgeError(
          1,
          'INVALID_SOURCE_KIND',
          `条目 ${entry.id} 无效 sources.kind: ${src.kind}`,
          {entry_id: entry.id},
        );
      }
      if (typeof src.purpose !== 'string' || !src.purpose.trim()) {
        throw new KnowledgeError(1, 'INVALID_SOURCE_PURPOSE', `条目 ${entry.id} source 缺少 purpose`, {
          entry_id: entry.id,
        });
      }
      const srcPath = normalizeRelPath(src.path, entry.id);
      if (isExcludedRelPath(srcPath)) {
        throw new KnowledgeError(
          1,
          'FORBIDDEN_SOURCE_PATH',
          `显式 sources 禁止指向 manifest/生成目录/依赖/构建产物: ${srcPath}`,
          {entry_id: entry.id, path: srcPath},
        );
      }
      const srcText = readCachedText(srcPath, entry.id);

      if (src.locator !== undefined) {
        if (!isPlainObject(src.locator)) {
          throw new KnowledgeError(1, 'INVALID_LOCATOR', `locator 必须是对象`, {
            entry_id: entry.id,
            path: srcPath,
          });
        }
        validateAllowedKeys(src.locator, LOCATOR_KEYS, `locator`, entry.id, srcPath);
        if (src.locator.kind === 'heading') {
          if (typeof src.locator.value !== 'string' || !src.locator.value.trim()) {
            throw new KnowledgeError(1, 'INVALID_LOCATOR', `heading locator 不能为空`, {
              entry_id: entry.id,
              path: srcPath,
            });
          }
          const hMatches = getCachedHeadings(srcPath, entry.id).filter(
            h => h === src.locator.value,
          );
          if (hMatches.length !== 1) {
            throw new KnowledgeError(
              1,
              hMatches.length === 0 ? 'MISSING_HEADING' : 'AMBIGUOUS_HEADING',
              `来源 ${srcPath} 标题 locator "${src.locator.value}" 匹配数量为 ${hMatches.length}（须恰好为 1）`,
              {entry_id: entry.id, path: srcPath},
            );
          }
        } else if (src.locator.kind === 'literal') {
          if (typeof src.locator.value !== 'string' || !src.locator.value) {
            throw new KnowledgeError(1, 'INVALID_LOCATOR', `literal locator 不能为空`, {
              entry_id: entry.id,
              path: srcPath,
            });
          }
          if (!srcText.includes(src.locator.value)) {
            throw new KnowledgeError(
              1,
              'MISSING_LITERAL',
              `来源 ${srcPath} 未找到 literal locator: ${src.locator.value}`,
              {entry_id: entry.id, path: srcPath},
            );
          }
        } else {
          throw new KnowledgeError(
            1,
            'INVALID_LOCATOR',
            `不支持的 locator kind: ${src.locator.kind}`,
            {entry_id: entry.id, path: srcPath},
          );
        }
      }

      if (src.kind === 'test') {
        if (!VALID_TEST_LEVELS.has(src.test_level)) {
          throw new KnowledgeError(
            1,
            'MISSING_TEST_LEVEL',
            `test 来源 ${srcPath} 缺少有效 test_level`,
            {entry_id: entry.id, path: srcPath},
          );
        }
        if (src.command !== undefined) {
          if (!Array.isArray(src.command) || src.command.some(c => typeof c !== 'string' || !c)) {
            throw new KnowledgeError(
              1,
              'INVALID_COMMAND_ARRAY',
              `test command 必须是非空字符串参数数组`,
              {entry_id: entry.id, path: srcPath},
            );
          }
        }
      }

      if (src.kind === 'verification') {
        if (!VALID_EVIDENCE_MODES.has(src.evidence_mode)) {
          throw new KnowledgeError(
            1,
            'INVALID_EVIDENCE_MODE',
            `verification 来源 ${srcPath} 缺少有效 evidence_mode`,
            {entry_id: entry.id, path: srcPath},
          );
        }
        if (
          !Array.isArray(src.scope) ||
          src.scope.length === 0 ||
          src.scope.some(s => typeof s !== 'string' || !s.trim())
        ) {
          throw new KnowledgeError(
            1,
            'INVALID_VERIFICATION_SCOPE',
            `verification 来源 ${srcPath} 必须提供非空 scope 字符串数组`,
            {entry_id: entry.id, path: srcPath},
          );
        }
        if (
          src.execution_commit !== undefined &&
          src.execution_commit !== null &&
          typeof src.execution_commit !== 'string'
        ) {
          throw new KnowledgeError(
            1,
            'INVALID_EXECUTION_COMMIT',
            `execution_commit 必须为字符串或 null`,
            {entry_id: entry.id, path: srcPath},
          );
        }
      }

      normalizedSources.push({...src, path: srcPath});
    }

    if (!Array.isArray(entry.watch)) {
      throw new KnowledgeError(1, 'INVALID_WATCH', `条目 ${entry.id} watch 必须是数组`, {
        entry_id: entry.id,
      });
    }
    const normalizedWatch = [];
    for (const w of entry.watch) {
      if (!isPlainObject(w)) {
        throw new KnowledgeError(1, 'INVALID_WATCH', `watch 项必须是对象`, {entry_id: entry.id});
      }
      validateAllowedKeys(w, WATCH_KEYS, `watch 项`, entry.id, null);
      if (!VALID_WATCH_SCOPES.has(w.scope)) {
        throw new KnowledgeError(1, 'INVALID_WATCH_SCOPE', `无效的 watch.scope: ${w.scope}`, {
          entry_id: entry.id,
        });
      }
      const wPath = normalizeRelPath(w.path, entry.id);
      normalizedWatch.push({path: wPath, scope: w.scope});
    }

    if (entry.review !== null) {
      if (!isPlainObject(entry.review)) {
        throw new KnowledgeError(1, 'INVALID_REVIEW', `条目 ${entry.id} review 必须为对象或 null`, {
          entry_id: entry.id,
        });
      }
      validateAllowedKeys(entry.review, REVIEW_KEYS, `条目 ${entry.id} review`, entry.id, null);
      for (const rk of ['reviewed_commit', 'reviewed_on', 'source_digest', 'content_digest', 'note']) {
        if (typeof entry.review[rk] !== 'string' || !entry.review[rk].trim()) {
          throw new KnowledgeError(
            1,
            'INVALID_REVIEW',
            `条目 ${entry.id} review.${rk} 必须是非空字符串`,
            {entry_id: entry.id},
          );
        }
      }
    }

    // Collect observed source files for digest computation (excluding self-referential outputs).
    const observedSet = new Set();
    for (const s of normalizedSources) {
      observedSet.add(s.path);
    }
    for (const w of normalizedWatch) {
      const files = expandWatchFiles(repoRoot, repoRealRoot, w, allGitFiles, entry.id);
      for (const f of files) {
        observedSet.add(f);
      }
    }

    const fileDigests = [];
    for (const relPath of [...observedSet].sort()) {
      if (isExcludedRelPath(relPath)) continue;
      let buf;
      try {
        const abs = path.join(repoRoot, ...relPath.split('/'));
        assertInsideRepoRealPath(repoRealRoot, abs, relPath, entry.id);
        buf = fs.readFileSync(abs);
      } catch (err) {
        if (err instanceof KnowledgeError) throw err;
        if (err && err.code === 'ENOENT') continue;
        throw new KnowledgeError(2, 'IO_ERROR', `读取观察文件失败: ${relPath}`, {
          entry_id: entry.id,
          path: relPath,
        });
      }
      if (isBinaryBuffer(buf, relPath)) continue;
      fileDigests.push({
        path: relPath,
        sha256: sha256Text(buf.toString('utf8')),
      });
    }

    const normalizedEntry = {
      ...entry,
      path: mainPath,
      sources: normalizedSources,
      watch: normalizedWatch,
    };
    const definitionDigest = computeEntryDefinitionDigest(normalizedEntry);
    const sourceDigest = sha256Text(
      JSON.stringify({definition: definitionDigest, files: fileDigests}),
    );
    const contentDigest = sha256Text(mainText);

    normalizedEntries.push({
      entry: normalizedEntry,
      observedFiles: [...observedSet].sort(),
      mainText,
      sourceDigest,
      contentDigest,
    });
  }

  // Validate dangling refs after all IDs are collected.
  for (const item of normalizedEntries) {
    for (const refId of item.entry.refs) {
      if (!seenIds.has(refId)) {
        throw new KnowledgeError(
          1,
          'DANGLING_REF',
          `条目 ${item.entry.id} 引用了未登记的条目 ID: ${refId}`,
          {entry_id: item.entry.id},
        );
      }
    }
  }

  return {
    manifest,
    repoRoot,
    repoRealRoot,
    allGitFiles,
    entries: normalizedEntries,
  };
}

function extractStorageKeys(repoRoot, repoRealRoot, allGitFiles) {
  const keysMap = new Map();
  const dynamicEntries = [];
  const scannedFiles = allGitFiles.filter(rel => {
    if (!rel.startsWith('src/')) return false;
    if (!rel.endsWith('.ts') && !rel.endsWith('.tsx')) return false;
    if (rel.includes('/__tests__/') || /\.test\.tsx?$/.test(rel) || /\.spec\.tsx?$/.test(rel)) {
      return false;
    }
    return true;
  });

  function describeDeclContext(node) {
    let cur = node.parent;
    while (cur) {
      if (ts.isVariableDeclaration(cur) && ts.isIdentifier(cur.name)) {
        return cur.name.text;
      }
      if (ts.isPropertyAssignment(cur) && cur.name) {
        return cur.name.getText();
      }
      if (ts.isFunctionDeclaration(cur) && cur.name) {
        return cur.name.text;
      }
      cur = cur.parent;
    }
    return null;
  }

  for (const relPath of scannedFiles.sort()) {
    const text = readRepoFileSafe(repoRoot, repoRealRoot, relPath, null, false);
    const sf = ts.createSourceFile(
      relPath,
      text,
      ts.ScriptTarget.Latest,
      true,
      relPath.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
    );

    function visit(node) {
      if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) {
        if (node.text.startsWith('@orvex/')) {
          const pos = sf.getLineAndCharacterOfPosition(node.getStart(sf));
          const loc = {
            path: relPath,
            line: pos.line + 1,
            declaration: describeDeclContext(node),
          };
          if (!keysMap.has(node.text)) {
            keysMap.set(node.text, []);
          }
          keysMap.get(node.text).push(loc);
        }
      } else if (ts.isTemplateExpression(node)) {
        if (node.head.text.startsWith('@orvex/')) {
          const pos = sf.getLineAndCharacterOfPosition(node.getStart(sf));
          dynamicEntries.push({
            path: relPath,
            line: pos.line + 1,
            pattern_prefix: node.head.text,
            expression: node.getText(sf),
            limitation: '动态模板表达式，静态提取器不猜测完整键名',
          });
        }
      } else if (ts.isBinaryExpression(node) && node.operatorToken.kind === ts.SyntaxKind.PlusToken) {
        const leftText = node.left && (ts.isStringLiteral(node.left) ? node.left.text : '');
        if (leftText.startsWith('@orvex/')) {
          const pos = sf.getLineAndCharacterOfPosition(node.getStart(sf));
          dynamicEntries.push({
            path: relPath,
            line: pos.line + 1,
            pattern_prefix: leftText,
            expression: node.getText(sf),
            limitation: '动态字符串拼接，静态提取器不猜测完整键名',
          });
        }
      }
      ts.forEachChild(node, visit);
    }
    visit(sf);
  }

  const keys = [...keysMap.keys()]
    .sort()
    .map(key => {
      const locs = keysMap
        .get(key)
        .sort((a, b) => a.path.localeCompare(b.path) || a.line - b.line);
      return {
        key,
        primary_declaration: locs[0],
        locations: locs,
        duplicate_references: locs.length > 1,
      };
    });

  dynamicEntries.sort((a, b) => a.path.localeCompare(b.path) || a.line - b.line);

  return {
    format_version: FORMAT_VERSION,
    scope: '非测试 src/**/*.ts(x) 中的静态 @orvex/ 字符串字面量（使用 TypeScript AST 提取）',
    exclusions: [
      'src/**/__tests__/**',
      'src/**/*.test.ts(x)',
      'src/**/*.spec.ts(x)',
      '注释与 JSDoc 文本',
    ],
    limitations: [
      '静态扫描不读取应用沙盒、设备数据库或动态拼接键名的运行期结果；动态表达式仅列出前缀与源码位置',
      '本清单不推断重置、恢复、保留或凭据策略，相关语义由 docs/DATA_MODEL.md 与 persistence-recovery 解释',
    ],
    key_count: keys.length,
    keys,
    dynamic_or_partial: dynamicEntries,
  };
}

function stripObjCCommentsKeepingLines(source) {
  let out = '';
  let i = 0;
  let mode = 'code'; // code | line_comment | block_comment | string
  while (i < source.length) {
    const ch = source[i];
    const next = source[i + 1] || '';
    if (mode === 'code') {
      if (ch === '/' && next === '/') {
        mode = 'line_comment';
        out += '  ';
        i += 2;
        continue;
      }
      if (ch === '/' && next === '*') {
        mode = 'block_comment';
        out += '  ';
        i += 2;
        continue;
      }
      if (ch === '@' && next === '"') {
        mode = 'string';
        out += '@"';
        i += 2;
        continue;
      }
      if (ch === '"') {
        mode = 'string';
        out += '"';
        i += 1;
        continue;
      }
      out += ch;
      i += 1;
    } else if (mode === 'line_comment') {
      if (ch === '\n') {
        mode = 'code';
        out += '\n';
      } else {
        out += ' ';
      }
      i += 1;
    } else if (mode === 'block_comment') {
      if (ch === '*' && next === '/') {
        mode = 'code';
        out += '  ';
        i += 2;
      } else {
        out += ch === '\n' ? '\n' : ' ';
        i += 1;
      }
    } else if (mode === 'string') {
      if (ch === '\\' && i + 1 < source.length) {
        out += ch + next;
        i += 2;
        continue;
      }
      if (ch === '"') {
        mode = 'code';
      }
      out += ch;
      i += 1;
    }
  }
  return out;
}

function lineNumberAt(text, index) {
  let line = 1;
  for (let i = 0; i < index && i < text.length; i++) {
    if (text[i] === '\n') line += 1;
  }
  return line;
}

function readBalancedParens(text, openParenIndex) {
  let depth = 0;
  let inStr = false;
  for (let i = openParenIndex; i < text.length; i++) {
    const ch = text[i];
    if (inStr) {
      if (ch === '\\') {
        i += 1;
        continue;
      }
      if (ch === '"') inStr = false;
      continue;
    }
    if (ch === '"') {
      inStr = true;
      continue;
    }
    if (ch === '(') depth += 1;
    else if (ch === ')') {
      depth -= 1;
      if (depth === 0) {
        return {content: text.slice(openParenIndex + 1, i), endIndex: i};
      }
    }
  }
  return null;
}

function extractNativeInterfaces(repoRoot, repoRealRoot, allGitFiles) {
  const codegenComponents = [];
  const nativeModules = [];
  const unsupported = [];

  // 1. Scan specs/*.ts via TypeScript AST
  const specFiles = allGitFiles
    .filter(rel => rel.startsWith('specs/') && rel.endsWith('.ts') && !isExcludedRelPath(rel))
    .sort();

  for (const relPath of specFiles) {
    const text = readRepoFileSafe(repoRoot, repoRealRoot, relPath, null, false);
    const sf = ts.createSourceFile(relPath, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS);
    const localTypes = new Map();

    ts.forEachChild(sf, node => {
      if (ts.isInterfaceDeclaration(node) || ts.isTypeAliasDeclaration(node)) {
        localTypes.set(node.name.text, node);
      }
    });

    function inspectCall(node) {
      if (
        ts.isCallExpression(node) &&
        ts.isIdentifier(node.expression) &&
        node.expression.text === 'codegenNativeComponent'
      ) {
        const line = sf.getLineAndCharacterOfPosition(node.getStart(sf)).line + 1;
        const firstArg = node.arguments[0];
        let componentName = null;
        if (firstArg && ts.isStringLiteral(firstArg)) {
          componentName = firstArg.text;
        } else {
          unsupported.push({
            path: relPath,
            line,
            kind: 'codegen_dynamic_name',
            detail: 'codegenNativeComponent 首参不是固定字符串字面量',
          });
        }

        const props = [];
        const events = [];
        let completeness = componentName ? 'complete' : 'partial';
        const limitations = [];

        const typeArg = node.typeArguments && node.typeArguments[0];
        if (!typeArg || !ts.isTypeReferenceNode(typeArg) || !ts.isIdentifier(typeArg.typeName)) {
          completeness = 'partial';
          limitations.push('Props 类型不是简单本地类型引用，未展开字段');
          unsupported.push({
            path: relPath,
            line,
            kind: 'codegen_unexpanded_props',
            detail: 'codegenNativeComponent 泛型参数不可按本地接口展开',
          });
        } else {
          const typeName = typeArg.typeName.text;
          const decl = localTypes.get(typeName);
          if (!decl || !ts.isInterfaceDeclaration(decl)) {
            completeness = 'partial';
            limitations.push(`未能在本文件找到 ${typeName} 接口声明（可能为外部别名）`);
            unsupported.push({
              path: relPath,
              line,
              kind: 'codegen_external_type',
              detail: `未展开外部或非接口 Props 类型: ${typeName}`,
            });
          } else {
            for (const member of decl.members) {
              if (ts.isPropertySignature(member) && member.name) {
                const name = ts.isIdentifier(member.name)
                  ? member.name.text
                  : member.name.getText(sf);
                const typeStr = member.type ? member.type.getText(sf) : 'unknown';
                if (
                  typeStr.includes('DirectEventHandler') ||
                  typeStr.includes('BubblingEventHandler')
                ) {
                  let eventPayload = null;
                  if (
                    member.type &&
                    ts.isTypeReferenceNode(member.type) &&
                    member.type.typeArguments &&
                    member.type.typeArguments[0]
                  ) {
                    const evArg = member.type.typeArguments[0];
                    if (
                      ts.isTypeReferenceNode(evArg) &&
                      ts.isIdentifier(evArg.typeName) &&
                      evArg.typeName.text === 'Readonly' &&
                      evArg.typeArguments &&
                      evArg.typeArguments[0] &&
                      ts.isTypeLiteralNode(evArg.typeArguments[0])
                    ) {
                      eventPayload = evArg.getText(sf).replace(/\s+/g, ' ').trim();
                    } else if (ts.isTypeLiteralNode(evArg)) {
                      eventPayload = evArg.getText(sf).replace(/\s+/g, ' ').trim();
                    } else if (ts.isTypeReferenceNode(evArg) && ts.isIdentifier(evArg.typeName)) {
                      const evDecl = localTypes.get(evArg.typeName.text);
                      if (evDecl) {
                        eventPayload = evArg.typeName.text;
                      } else {
                        completeness = 'partial';
                        limitations.push(`事件类型 ${evArg.typeName.text} 在本文件外部定义`);
                      }
                    } else {
                      completeness = 'partial';
                      limitations.push('事件泛型参数非本地结构体，未完全展开');
                    }
                  }
                  events.push({
                    name,
                    handler_type: typeStr,
                    payload_type: eventPayload,
                  });
                } else {
                  props.push({
                    name,
                    type: typeStr,
                    optional: Boolean(member.questionToken),
                  });
                }
              }
            }
          }
        }

        codegenComponents.push({
          component_name: componentName,
          path: relPath,
          line,
          props: props.sort((a, b) => a.name.localeCompare(b.name)),
          events: events.sort((a, b) => a.name.localeCompare(b.name)),
          parse_completeness: completeness,
          compile_status: 'unknown',
          ...(limitations.length > 0 ? {limitations} : {}),
        });
      }
      ts.forEachChild(node, inspectCall);
    }
    inspectCall(sf);
  }

  // 2. Scan ios/OrvexRN/**/*.{h,m,mm,swift}
  const iosFiles = allGitFiles
    .filter(rel => {
      if (!rel.startsWith('ios/OrvexRN/')) return false;
      if (rel.startsWith('prototypes/') || rel.includes('/prototypes/')) return false;
      if (isExcludedRelPath(rel)) return false;
      return /\.(h|m|mm|swift)$/.test(rel);
    })
    .sort();

  for (const relPath of iosFiles) {
    const rawText = readRepoFileSafe(repoRoot, repoRealRoot, relPath, null, false);
    const stripped = stripObjCCommentsKeepingLines(rawText);

    // Inspect RCT_EXPORT_MODULE / RCT_EXTERN_MODULE
    const moduleRegex = /\b(RCT_EXPORT_MODULE|RCT_EXTERN_MODULE)\s*\(/g;
    const fileModules = [];
    let modMatch;
    while ((modMatch = moduleRegex.exec(stripped)) !== null) {
      const macro = modMatch[1];
      const line = lineNumberAt(stripped, modMatch.index);
      const openIdx = stripped.indexOf('(', modMatch.index);
      const balanced = readBalancedParens(stripped, openIdx);
      if (!balanced) {
        unsupported.push({
          path: relPath,
          line,
          kind: 'unbalanced_macro',
          detail: `${macro} 括号未能配对解析`,
        });
        continue;
      }
      let exportedName = null;
      let rawArg = balanced.content.trim();
      let completeness = 'complete';
      let note = null;
      if (macro === 'RCT_EXTERN_MODULE') {
        const parts = rawArg.split(',').map(s => s.trim());
        if (parts[0]) {
          exportedName = parts[0];
        }
        completeness = 'partial';
        note = 'Swift RCT_EXTERN_MODULE 声明（未展开 Swift 侧对应方法体）';
      } else if (rawArg) {
        const idMatch = rawArg.match(/^([A-Za-z_][A-Za-z0-9_]*)$/);
        if (idMatch) exportedName = idMatch[1];
      } else {
        // Empty RCT_EXPORT_MODULE() resolves to enclosing @implementation ClassName
        const preceding = stripped.slice(0, modMatch.index);
        const implMatches = [...preceding.matchAll(/@implementation\s+([A-Za-z_][A-Za-z0-9_]*)/g)];
        if (implMatches.length > 0) {
          exportedName = implMatches[implMatches.length - 1][1];
        } else {
          completeness = 'partial';
          note = '空 RCT_EXPORT_MODULE() 未在本文件定位到所属 @implementation 类';
          unsupported.push({
            path: relPath,
            line,
            kind: 'unresolved_export_module',
            detail: '空参数 RCT_EXPORT_MODULE() 缺少同文件 @implementation 类定义',
          });
        }
      }

      const modObj = {
        module_name: exportedName,
        macro,
        path: relPath,
        line,
        methods: [],
        events: [],
        parse_completeness: completeness,
        compile_status: 'unknown',
        ...(note ? {note} : {}),
      };
      fileModules.push(modObj);
      nativeModules.push(modObj);
    }

    // Inspect RCT_EXPORT_METHOD / RCT_REMAP_METHOD (multiline-safe via balanced parens)
    const methodRegex = /\b(RCT_EXPORT_METHOD|RCT_REMAP_METHOD|RCT_EXTERN_METHOD)\s*\(/g;
    let methMatch;
    while ((methMatch = methodRegex.exec(stripped)) !== null) {
      const macro = methMatch[1];
      const line = lineNumberAt(stripped, methMatch.index);
      const openIdx = stripped.indexOf('(', methMatch.index);
      const balanced = readBalancedParens(stripped, openIdx);
      if (!balanced) {
        unsupported.push({
          path: relPath,
          line,
          kind: 'unbalanced_method_macro',
          detail: `${macro} 多行括号未能配对解析`,
        });
        continue;
      }
      const compact = balanced.content.replace(/\s+/g, ' ').trim();
      let methodName = null;
      if (macro === 'RCT_REMAP_METHOD') {
        const commaIdx = compact.indexOf(',');
        const firstToken = (commaIdx >= 0 ? compact.slice(0, commaIdx) : compact).trim();
        const m = firstToken.match(/^([A-Za-z_][A-Za-z0-9_]*)/);
        if (m) methodName = m[1];
      } else {
        const m = compact.match(/^([A-Za-z_][A-Za-z0-9_]*)/);
        if (m) methodName = m[1];
      }
      const targetMod = fileModules[fileModules.length - 1] || null;
      const entry = {
        name: methodName || '(unresolved)',
        macro,
        line,
        ...(methodName ? {} : {raw_snippet: compact.slice(0, 80)}),
      };
      if (targetMod) {
        targetMod.methods.push(entry);
      } else {
        unsupported.push({
          path: relPath,
          line,
          kind: 'orphan_exported_method',
          detail: `${macro}(${entry.name}) 未绑定到同文件模块声明`,
        });
      }
    }

    // Inspect sendEventWithName: calls
    const sendRegex = /\bsendEventWithName\s*:\s*([^\]\s,;][^\]\n;]*)/g;
    let sendMatch;
    while ((sendMatch = sendRegex.exec(stripped)) !== null) {
      const line = lineNumberAt(stripped, sendMatch.index);
      const argExpr = sendMatch[1].trim();
      const literalMatch = argExpr.match(/^@"([^"\\]*(?:\\.[^"\\]*)*)"/);
      if (literalMatch) {
        const eventName = literalMatch[1];
        const targetMod = fileModules[fileModules.length - 1] || null;
        if (targetMod) {
          if (!targetMod.events.includes(eventName)) {
            targetMod.events.push(eventName);
          }
        } else {
          unsupported.push({
            path: relPath,
            line,
            kind: 'orphan_send_event',
            detail: `sendEventWithName:@"${eventName}" 位于未绑定模块的文件`,
          });
        }
      } else {
        unsupported.push({
          path: relPath,
          line,
          kind: 'dynamic_event_name',
          detail: `动态或非字面量 sendEventWithName 参数: ${argExpr.slice(0, 80)}`,
        });
      }
    }
  }

  codegenComponents.sort(
    (a, b) =>
      String(a.component_name || '').localeCompare(String(b.component_name || '')) ||
      a.path.localeCompare(b.path),
  );
  nativeModules.sort(
    (a, b) =>
      String(a.module_name || '').localeCompare(String(b.module_name || '')) ||
      a.path.localeCompare(b.path),
  );
  for (const mod of nativeModules) {
    mod.events.sort();
  }
  unsupported.sort((a, b) => a.path.localeCompare(b.path) || a.line - b.line);

  return {
    format_version: FORMAT_VERSION,
    scope: 'specs/*.ts (TypeScript AST) 与 ios/OrvexRN/**/*.{h,m,mm,swift} (去注释平衡括号文本提取)',
    exclusions: [
      'prototypes/**',
      'ios/Pods/**',
      'build/**',
      'local_pods/**',
      '测试文件与生成构建产物',
    ],
    limitations: [
      '静态扫描发现声明不等于 Xcode target 已编译注册，compile_status 一律标记 unknown，不推导为 active',
      '外部类型别名、动态组件/事件名及跨文件 Swift 扩展放入 unsupported 并保留位置限制',
    ],
    codegen_components: codegenComponents,
    native_modules: nativeModules,
    unsupported,
  };
}

function renderIndexMarkdown(inspection) {
  const groups = [
    {kind: 'capability', heading: '## 能力索引（`capability.*`）'},
    {kind: 'contract', heading: '## 跨层契约（`contract.*`）'},
    {kind: 'flow', heading: '## 关键跨层流程（`flow.*`）'},
  ];

  const linkFromDocs = repoRel => {
    const rel = path.posix.relative('docs', repoRel);
    return rel.startsWith('.') ? rel : `./${rel}`;
  };

  const lines = [
    '<!-- AUTO-GENERATED by scripts/knowledge-index.cjs — DO NOT EDIT MANUALLY -->',
    '',
    '# Orvex 仓库知识总索引',
    '',
    '> **声明**：本文件由 `npm run knowledge:build` 从 [manifest.json](knowledge/manifest.json) 确定性生成（不含时间与当前 HEAD），请勿手工修改。',
    '> - **行为规格真相**：[openspec/specs/](../openspec/specs/) 定义产品行为要求与场景；根目录 [specs/](../specs/) 是 React Native Codegen 原生组件接口定义，请勿混淆。',
    '> - **自动事实清单**：[固定存储键清单](knowledge/generated/storage-keys.json) · [原生接口静态清单](knowledge/generated/native-interfaces.json) · [索引协议](knowledge/protocol.md)',
    '> - **常用本地命令**：`npm run knowledge:find -- "<关键词>" --limit 3` · `npm run knowledge:impact -- --base <commit>` · `npm run knowledge:check`',
    '',
  ];

  const byKind = kind =>
    inspection.entries
      .filter(item => item.entry.kind === kind)
      .sort((a, b) => a.entry.id.localeCompare(b.entry.id));

  for (const group of groups) {
    const list = byKind(group.kind);
    lines.push(group.heading, '');
    for (const item of list) {
      const e = item.entry;
      const mainLink = `[${e.path}](${linkFromDocs(e.path)})`;
      const headingNote = e.heading ? ` · 章节 \`${e.heading}\`` : '';
      lines.push(`### \`${e.id}\` — ${e.title}`, '');
      lines.push(`- **生命周期**：\`${e.lifecycle}\`（不单独代表运行验收状态）`);
      lines.push(`- **用途与边界**：${e.summary}`);
      lines.push(`- **主说明入口**：${mainLink}${headingNote}`);
      if (e.refs.length > 0) {
        lines.push(`- **关联条目**：${e.refs.map(r => `\`${r}\``).join('、')}`);
      }
      lines.push('- **推荐阅读顺序**：');
      e.sources.forEach((src, i) => {
        const badges = [`\`${src.kind}\``];
        if (src.test_level) badges.push(`level=\`${src.test_level}\``);
        if (src.evidence_mode) badges.push(`evidence=\`${src.evidence_mode}\``);
        if (src.locator) badges.push(`${src.locator.kind}:\`${src.locator.value}\``);
        const sLink = `[${src.path}](${linkFromDocs(src.path)})`;
        lines.push(`  ${i + 1}. ${sLink}（${badges.join(' · ')}）— ${src.purpose}`);
        if (src.kind === 'verification' && Array.isArray(src.scope)) {
          const limText =
            Array.isArray(src.limitations) && src.limitations.length > 0
              ? `；限制：${src.limitations.join('；')}`
              : '';
          lines.push(`     - 验证范围：${src.scope.join('、')}${limText}`);
        }
      });
      lines.push('');
    }
  }

  return `${lines.join('\n').replace(/\n+$/, '')}\n`;
}

function buildAllArtifacts(repoRoot) {
  const inspection = validateAndInspect(repoRoot);
  const storageKeysObj = extractStorageKeys(
    repoRoot,
    inspection.repoRealRoot,
    inspection.allGitFiles,
  );
  const nativeInterfacesObj = extractNativeInterfaces(
    repoRoot,
    inspection.repoRealRoot,
    inspection.allGitFiles,
  );
  const indexMd = renderIndexMarkdown(inspection);
  return {
    inspection,
    artifacts: {
      [INDEX_REL_PATH]: indexMd,
      [STORAGE_KEYS_REL_PATH]: `${JSON.stringify(storageKeysObj, null, 2)}\n`,
      [NATIVE_INTERFACES_REL_PATH]: `${JSON.stringify(nativeInterfacesObj, null, 2)}\n`,
    },
  };
}

function atomicWriteIfChanged(absPath, content) {
  let existing = null;
  try {
    existing = fs.readFileSync(absPath, 'utf8');
  } catch (err) {
    if (!err || err.code !== 'ENOENT') {
      throw new KnowledgeError(2, 'IO_ERROR', `读取输出文件失败: ${absPath} (${err.message})`);
    }
  }
  if (existing === content) return false;
  fs.mkdirSync(path.dirname(absPath), {recursive: true});
  const tmpPath = `${absPath}.tmp-${process.pid}-${Date.now()}`;
  try {
    fs.writeFileSync(tmpPath, content, 'utf8');
    fs.renameSync(tmpPath, absPath);
  } catch (err) {
    try {
      fs.unlinkSync(tmpPath);
    } catch {
      // ignore cleanup error
    }
    throw new KnowledgeError(2, 'IO_ERROR', `写入生成文件失败: ${absPath} (${err.message})`);
  }
  return true;
}

function computeStatusRows(repoRoot, inspection) {
  const warnings = [];
  const rows = inspection.entries.map(item => {
    const e = item.entry;
    if (e.review === null) {
      return {
        id: e.id,
        kind: e.kind,
        lifecycle: e.lifecycle,
        status: 'unreviewed',
        reasons: ['no_review_record'],
        review: null,
        source_digest: item.sourceDigest,
        content_digest: item.contentDigest,
      };
    }

    const commitCheck = runGit(
      repoRoot,
      ['cat-file', '-e', `${e.review.reviewed_commit}^{commit}`],
      true,
    );
    if (commitCheck === null) {
      warnings.push({
        code: 'SHALLOW_OR_MISSING_COMMIT',
        entry_id: e.id,
        message: `找不到 reviewed_commit (${e.review.reviewed_commit}) 对象（可能是浅克隆或未推送历史）；继续按摘要比较`,
      });
    }

    const reasons = [];
    if (e.review.source_digest !== item.sourceDigest) reasons.push('source_or_definition_changed');
    if (e.review.content_digest !== item.contentDigest) reasons.push('content_changed');
    return {
      id: e.id,
      kind: e.kind,
      lifecycle: e.lifecycle,
      status: reasons.length === 0 ? 'unchanged' : 'needs-review',
      reasons,
      review: e.review,
      source_digest: item.sourceDigest,
      content_digest: item.contentDigest,
    };
  });
  return {rows, warnings};
}

function normalizeQueryText(str) {
  return String(str || '').normalize('NFKC').toLowerCase().trim();
}

function tokenizeQuery(normalizedQuery) {
  const rawParts = normalizedQuery
    .split(/[\s,，。、？！：；（）()[\]{}"'`/\\|·—-]+/)
    .map(s => s.trim())
    .filter(Boolean);
  const tokens = new Set();
  if (normalizedQuery) tokens.add(normalizedQuery);
  for (const part of rawParts) {
    if (part.length >= 2) tokens.add(part);
    const latin = part.match(/[a-z0-9_.+-]{2,}/g) || [];
    for (const w of latin) tokens.add(w);
    const cjkSegments = part.match(/[\u4e00-\u9fff]{2,}/g) || [];
    for (const seg of cjkSegments) {
      tokens.add(seg);
      if (seg.length > 2) {
        for (let i = 0; i <= seg.length - 2; i++) {
          tokens.add(seg.slice(i, i + 2));
        }
      }
    }
  }
  return [...tokens];
}

function findEntries(inspection, statusRows, query, options = {}) {
  const limit = Number.isInteger(options.limit) && options.limit > 0 ? options.limit : 5;
  const includeHistory = Boolean(options.includeHistory);
  const normQuery = normalizeQueryText(query);
  if (!normQuery) {
    throw new KnowledgeError(2, 'EMPTY_QUERY', 'find 查询文本不能为空');
  }

  const tokens = tokenizeQuery(normQuery);
  const statusById = new Map(statusRows.map(r => [r.id, r]));
  const titleById = new Map(inspection.entries.map(item => [item.entry.id, item.entry.title]));

  const scored = [];
  for (const item of inspection.entries) {
    const e = item.entry;
    if (!includeHistory && (e.lifecycle === 'historical' || e.lifecycle === 'deprecated')) {
      continue;
    }

    const reasons = [];
    let score = 0;

    const idNorm = normalizeQueryText(e.id);
    const titleNorm = normalizeQueryText(e.title);
    const summaryNorm = normalizeQueryText(e.summary);
    const headingNorm = normalizeQueryText(e.heading || '');
    const aliasNorms = e.aliases.map(a => ({raw: a, norm: normalizeQueryText(a)}));
    const sourcePaths = e.sources.map(s => ({raw: s.path, norm: normalizeQueryText(s.path)}));

    if (idNorm === normQuery || idNorm.includes(normQuery)) {
      score += 120;
      reasons.push(`id:${e.id}`);
    }
    if (titleNorm.includes(normQuery)) {
      score += 90;
      reasons.push(`title:${e.title}`);
    }
    for (const al of aliasNorms) {
      if (!al.norm) continue;
      if (al.norm === normQuery) {
        score += 100;
        reasons.push(`alias:${al.raw}`);
      } else if (normQuery.includes(al.norm) || al.norm.includes(normQuery)) {
        score += 70;
        reasons.push(`alias:${al.raw}`);
      }
    }
    if (summaryNorm.includes(normQuery)) {
      score += 45;
      reasons.push('summary');
    }
    if (headingNorm && headingNorm.includes(normQuery)) {
      score += 40;
      reasons.push(`heading:${e.heading}`);
    }

    // Token-level contributions for multi-term natural language questions.
    for (const tok of tokens) {
      if (tok === normQuery) continue;
      const isShortBigramsOnly = /^[\u4e00-\u9fff]{2}$/.test(tok) && !titleNorm.includes(tok);
      if (idNorm.includes(tok)) {
        score += 24;
        reasons.push(`token-id:${tok}`);
      }
      if (titleNorm.includes(tok)) {
        score += 22;
        reasons.push(`token-title:${tok}`);
      }
      for (const al of aliasNorms) {
        if (al.norm && (al.norm.includes(tok) || (al.norm.length >= 2 && tok.includes(al.norm)))) {
          score += 20;
          reasons.push(`token-alias:${al.raw}`);
        }
      }
      if (!isShortBigramsOnly && summaryNorm.includes(tok)) {
        score += 10;
        reasons.push(`token-summary:${tok}`);
      }
      if (headingNorm && headingNorm.includes(tok)) {
        score += 12;
        reasons.push(`token-heading:${tok}`);
      }
      for (const sp of sourcePaths) {
        if (tok.length >= 3 && sp.norm.includes(tok)) {
          score += 8;
          reasons.push(`token-source:${sp.raw}`);
        }
      }
    }

    if (score === 0) continue;

    if (e.lifecycle === 'experimental') {
      score = Math.max(1, Math.round(score * 0.6));
      reasons.push('lifecycle-downweight:experimental');
    } else if (e.lifecycle === 'historical' || e.lifecycle === 'deprecated') {
      score = Math.max(1, Math.round(score * 0.35));
      reasons.push(`lifecycle-downweight:${e.lifecycle}`);
    }

    const st = statusById.get(e.id);
    const verificationBounds = e.sources
      .filter(s => s.kind === 'verification' || s.kind === 'test')
      .map(s =>
        s.kind === 'test'
          ? {
              kind: 'test',
              path: s.path,
              test_level: s.test_level,
              purpose: s.purpose,
            }
          : {
              kind: 'verification',
              path: s.path,
              evidence_mode: s.evidence_mode,
              scope: s.scope,
              execution_commit: s.execution_commit ?? null,
              limitations: s.limitations || [],
            },
      );

    scored.push({
      id: e.id,
      kind: e.kind,
      title: e.title,
      summary: e.summary,
      lifecycle: e.lifecycle,
      review_status: st ? st.status : 'unreviewed',
      score,
      match_reasons: [...new Set(reasons)].slice(0, 8),
      read_first: {
        path: e.path,
        ...(e.heading ? {heading: e.heading} : {}),
      },
      sources: e.sources,
      related_refs: e.refs.map(refId => ({
        id: refId,
        title: titleById.get(refId) || refId,
      })),
      verification_boundaries: verificationBounds,
    });
  }

  const lifecycleRank = l => (l === 'active' ? 0 : l === 'experimental' ? 1 : 2);
  scored.sort(
    (a, b) =>
      lifecycleRank(a.lifecycle) - lifecycleRank(b.lifecycle) ||
      b.score - a.score ||
      a.id.localeCompare(b.id),
  );

  const results = scored.slice(0, limit);
  const suggestedQueries =
    results.length === 0
      ? tokens.filter(t => t.length >= 2).slice(0, 5)
      : [];

  return {
    query,
    total_matches: scored.length,
    results,
    ...(results.length === 0
      ? {
          suggested_source_queries:
            suggestedQueries.length > 0 ? suggestedQueries : [normQuery],
        }
      : {}),
  };
}

function computeImpact(repoRoot, inspection, baseRev) {
  if (!baseRev || typeof baseRev !== 'string') {
    throw new KnowledgeError(2, 'MISSING_BASE', 'impact 必须提供 --base <commit>');
  }
  const verifyBuf = runGit(repoRoot, ['rev-parse', '--verify', `${baseRev}^{commit}`], true);
  if (!verifyBuf) {
    throw new KnowledgeError(2, 'INVALID_BASE', `无法验证 Git 基线提交: ${baseRev}`);
  }

  const diffBuf = runGit(repoRoot, ['diff', '--name-only', '--no-renames', '-z', baseRev, '--']);
  const untrackedBuf = runGit(repoRoot, ['ls-files', '--others', '--exclude-standard', '-z']);
  const changedSet = new Set();
  for (const buf of [diffBuf, untrackedBuf]) {
    if (!buf) continue;
    for (const raw of buf.toString('utf8').split('\0')) {
      const clean = toPosix(raw).replace(/\/+$/, '');
      if (clean && !isExcludedRelPath(clean)) changedSet.add(clean);
    }
  }
  const changedFiles = [...changedSet].sort();

  const impacted = [];
  for (const item of inspection.entries) {
    const e = item.entry;
    const hits = new Map();
    const recordHit = (filePath, reason) => {
      if (!hits.has(filePath)) hits.set(filePath, new Set());
      hits.get(filePath).add(reason);
    };

    for (const filePath of changedFiles) {
      if (e.path === filePath) recordHit(filePath, 'main_doc');
      for (const s of e.sources) {
        if (s.path === filePath) recordHit(filePath, 'source');
      }
      for (const w of e.watch) {
        if (w.scope === 'file' && w.path === filePath) {
          recordHit(filePath, 'watch_file');
        } else if (
          w.scope === 'tree' &&
          (filePath === w.path || filePath.startsWith(`${w.path}/`))
        ) {
          recordHit(filePath, `watch_tree:${w.path}`);
        }
      }
    }

    if (hits.size > 0) {
      impacted.push({
        id: e.id,
        kind: e.kind,
        title: e.title,
        lifecycle: e.lifecycle,
        matched_paths: [...hits.keys()].sort().map(p => ({
          path: p,
          reasons: [...hits.get(p)].sort(),
        })),
        related_refs: e.refs,
      });
    }
  }

  impacted.sort((a, b) => a.id.localeCompare(b.id));
  return {
    base: baseRev,
    resolved_base_commit: verifyBuf.toString('utf8').trim(),
    changed_files: changedFiles,
    impacted_entries: impacted,
  };
}

function cmdBuild(repoRoot) {
  const {inspection, artifacts} = buildAllArtifacts(repoRoot);
  const written = [];
  for (const relPath of Object.keys(artifacts).sort()) {
    const abs = path.join(repoRoot, ...relPath.split('/'));
    if (atomicWriteIfChanged(abs, artifacts[relPath])) {
      written.push(relPath);
    }
  }
  return {
    schema_version: SCHEMA_VERSION,
    command: 'build',
    entries_count: inspection.entries.length,
    written_files: written,
    warnings: [],
  };
}

function cmdCheck(repoRoot, options = {}) {
  const strictReview = Boolean(options.strictReview);
  const {inspection, artifacts} = buildAllArtifacts(repoRoot);
  const warnings = [];
  const stale = [];

  for (const relPath of Object.keys(artifacts).sort()) {
    const abs = path.join(repoRoot, ...relPath.split('/'));
    let current = null;
    try {
      current = fs.readFileSync(abs, 'utf8');
    } catch (err) {
      if (err && err.code === 'ENOENT') {
        stale.push({path: relPath, reason: 'missing'});
        continue;
      }
      throw new KnowledgeError(2, 'IO_ERROR', `检查生成物失败: ${relPath} (${err.message})`, {
        path: relPath,
      });
    }
    if (current !== artifacts[relPath]) {
      stale.push({path: relPath, reason: 'out_of_sync'});
    }
  }

  if (stale.length > 0) {
    throw new KnowledgeError(
      1,
      'STALE_GENERATED_ARTIFACTS',
      `生成文件缺失或与 manifest/源码不一致，请先执行 npm run knowledge:build: ${stale
        .map(s => `${s.path} (${s.reason})`)
        .join(', ')}`,
      {path: stale[0].path},
    );
  }

  const {rows, warnings: statusWarnings} = computeStatusRows(repoRoot, inspection);
  warnings.push(...statusWarnings);

  const pendingReview = rows.filter(
    r => r.lifecycle === 'active' && (r.status === 'needs-review' || r.status === 'unreviewed'),
  );
  if (pendingReview.length > 0) {
    for (const r of pendingReview) {
      warnings.push({
        code: r.status === 'unreviewed' ? 'UNREVIEWED_ACTIVE' : 'NEEDS_REVIEW_ACTIVE',
        entry_id: r.id,
        message: `条目 ${r.id} 状态为 ${r.status} (${r.reasons.join(', ')})`,
      });
    }
    if (strictReview) {
      throw new KnowledgeError(
        1,
        'STRICT_REVIEW_FAILED',
        `--strict-review 检查失败，以下 active 条目尚未完成复核: ${pendingReview
          .map(r => r.id)
          .join(', ')}`,
        {entry_id: pendingReview[0].id},
      );
    }
  }

  return {
    schema_version: SCHEMA_VERSION,
    command: 'check',
    entries_count: inspection.entries.length,
    strict_review: strictReview,
    checked_artifacts: Object.keys(artifacts).sort(),
    warnings,
  };
}

function cmdStatus(repoRoot) {
  const inspection = validateAndInspect(repoRoot);
  const {rows, warnings} = computeStatusRows(repoRoot, inspection);
  const summary = {unchanged: 0, 'needs-review': 0, unreviewed: 0, invalid: 0};
  for (const r of rows) summary[r.status] += 1;
  return {
    schema_version: SCHEMA_VERSION,
    command: 'status',
    summary,
    entries: rows,
    warnings,
  };
}

function cmdFind(repoRoot, query, options = {}) {
  const inspection = validateAndInspect(repoRoot);
  const {rows, warnings} = computeStatusRows(repoRoot, inspection);
  const found = findEntries(inspection, rows, query, options);
  return {
    schema_version: SCHEMA_VERSION,
    command: 'find',
    ...found,
    warnings,
  };
}

function cmdImpact(repoRoot, baseRev) {
  const inspection = validateAndInspect(repoRoot);
  const impact = computeImpact(repoRoot, inspection, baseRev);
  return {
    schema_version: SCHEMA_VERSION,
    command: 'impact',
    ...impact,
    warnings: [],
  };
}

function formatLocalDateYYYYMMDD(date = new Date()) {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function cmdReview(repoRoot, entryId, reason) {
  if (!entryId || typeof entryId !== 'string' || !entryId.trim()) {
    throw new KnowledgeError(2, 'MISSING_ID', 'review 必须提供 --id <条目ID>');
  }
  const cleanReason = typeof reason === 'string' ? reason.trim() : '';
  if (!cleanReason || ['更新', 'update', 'reviewed', 'ok'].includes(cleanReason.toLowerCase())) {
    throw new KnowledgeError(
      2,
      'INVALID_REASON',
      'review 必须提供具体可核对的 --reason 说明（不能只写“更新”或空文本）',
      {entry_id: entryId},
    );
  }

  const inspection = validateAndInspect(repoRoot);
  const target = inspection.entries.find(item => item.entry.id === entryId);
  if (!target) {
    throw new KnowledgeError(1, 'UNKNOWN_ENTRY_ID', `manifest 中不存在条目: ${entryId}`, {
      entry_id: entryId,
    });
  }

  const headBuf = runGit(repoRoot, ['rev-parse', 'HEAD'], true);
  const reviewedCommit = headBuf ? headBuf.toString('utf8').trim() : 'uncommitted-tree';
  const reviewedOn = formatLocalDateYYYYMMDD();

  const updatedEntries = inspection.manifest.entries.map(e => {
    if (e.id !== entryId) return e;
    return {
      ...e,
      review: {
        reviewed_commit: reviewedCommit,
        reviewed_on: reviewedOn,
        source_digest: target.sourceDigest,
        content_digest: target.contentDigest,
        note: cleanReason,
      },
    };
  });

  const nextManifest = {
    schema_version: inspection.manifest.schema_version,
    repository: inspection.manifest.repository,
    entries: updatedEntries,
  };
  const absManifest = path.join(repoRoot, ...MANIFEST_REL_PATH.split('/'));
  atomicWriteIfChanged(absManifest, `${JSON.stringify(nextManifest, null, 2)}\n`);

  return {
    schema_version: SCHEMA_VERSION,
    command: 'review',
    entry_id: entryId,
    review: updatedEntries.find(e => e.id === entryId).review,
    warnings: [
      {
        code: 'POST_REVIEW_NEXT_STEP',
        entry_id: entryId,
        message: '已更新该条目复核记录；如同时调整了正文或来源，请继续运行 build 与 check。',
      },
    ],
  };
}

module.exports = {
  SCHEMA_VERSION,
  EXPECTED_REPOSITORY,
  MANIFEST_REL_PATH,
  INDEX_REL_PATH,
  STORAGE_KEYS_REL_PATH,
  NATIVE_INTERFACES_REL_PATH,
  KnowledgeError,
  cmdBuild,
  cmdCheck,
  cmdStatus,
  cmdFind,
  cmdImpact,
  cmdReview,
  validateAndInspect,
  buildAllArtifacts,
};
