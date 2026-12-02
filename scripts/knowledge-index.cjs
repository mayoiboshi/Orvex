#!/usr/bin/env node
/* eslint-env node */
'use strict';

const path = require('path');
const {
  SCHEMA_VERSION,
  KnowledgeError,
  cmdBuild,
  cmdCheck,
  cmdStatus,
  cmdFind,
  cmdImpact,
  cmdReview,
} = require('./knowledge/index-lib.cjs');

function parseArgs(argv) {
  const args = argv.slice(2);
  if (args.length === 0 || args[0] === '--help' || args[0] === '-h') {
    return {subcommand: 'help', positionals: [], flags: {}};
  }
  const subcommand = args[0];
  const positionals = [];
  const flags = {};
  for (let i = 1; i < args.length; i++) {
    const token = args[i];
    if (token === '--json' || token === '--strict-review' || token === '--include-history') {
      flags[token.slice(2)] = true;
    } else if (
      token === '--limit' ||
      token === '--base' ||
      token === '--id' ||
      token === '--reason' ||
      token === '--root'
    ) {
      if (i + 1 >= args.length) {
        throw new KnowledgeError(2, 'MISSING_FLAG_VALUE', `参数 ${token} 缺少取值`);
      }
      flags[token.slice(2)] = args[++i];
    } else if (token.startsWith('--')) {
      throw new KnowledgeError(2, 'UNKNOWN_FLAG', `未知参数: ${token}`);
    } else {
      positionals.push(token);
    }
  }
  return {subcommand, positionals, flags};
}

function formatHuman(result) {
  switch (result.command) {
    case 'build': {
      const files = result.written_files.length > 0 ? result.written_files.join(', ') : '无变化';
      return `[knowledge:build] 条目 ${result.entries_count} 个；写入文件：${files}`;
    }
    case 'check': {
      const warnLines = (result.warnings || []).map(w => `  [warn] ${w.message}`);
      return [
        `[knowledge:check] 通过（${result.entries_count} 条目，${result.checked_artifacts.length} 份生成物一致${result.strict_review ? '，strict-review 通过' : ''}）`,
        ...warnLines,
      ].join('\n');
    }
    case 'status': {
      const s = result.summary;
      const lines = [
        `[knowledge:status] unchanged=${s.unchanged}, needs-review=${s['needs-review']}, unreviewed=${s.unreviewed}, invalid=${s.invalid}`,
      ];
      for (const e of result.entries) {
        const extra = e.reasons && e.reasons.length > 0 ? ` (${e.reasons.join(', ')})` : '';
        lines.push(`- ${e.id} [${e.lifecycle}] -> ${e.status}${extra}`);
      }
      return lines.join('\n');
    }
    case 'find': {
      if (result.results.length === 0) {
        return `[knowledge:find] 未命中与 "${result.query}" 相关的条目；建议源码检索词：${(result.suggested_source_queries || []).join(', ')}`;
      }
      const lines = [
        `[knowledge:find] 查询 "${result.query}" 命中 ${result.total_matches} 条（展示前 ${result.results.length} 条）：`,
      ];
      for (const item of result.results) {
        const heading = item.read_first.heading ? ` (§ ${item.read_first.heading})` : '';
        lines.push(
          `\n[${item.id}] ${item.title} (${item.lifecycle}, review=${item.review_status}, score=${item.score})`,
        );
        lines.push(`  命中原因：${item.match_reasons.join(', ')}`);
        lines.push(`  先读主文档：${item.read_first.path}${heading}`);
        lines.push('  有序来源：');
        item.sources.forEach((src, idx) => {
          const tags = [src.kind];
          if (src.test_level) tags.push(`test_level=${src.test_level}`);
          if (src.evidence_mode) tags.push(`evidence=${src.evidence_mode}`);
          if (src.locator) tags.push(`${src.locator.kind}=${src.locator.value}`);
          lines.push(`    ${idx + 1}. ${src.path} [${tags.join(', ')}] — ${src.purpose}`);
        });
        if (item.related_refs.length > 0) {
          lines.push(
            `  一层关联：${item.related_refs.map(r => `${r.id}(${r.title})`).join('、')}`,
          );
        }
        if (item.verification_boundaries.length > 0) {
          const bSummary = item.verification_boundaries
            .map(b =>
              b.kind === 'test'
                ? `${b.path}(${b.test_level})`
                : `${b.path}(${b.evidence_mode}: ${(b.scope || []).join('/')})`,
            )
            .join('; ');
          lines.push(`  验证边界：${bSummary}`);
        }
      }
      return lines.join('\n');
    }
    case 'impact': {
      const lines = [
        `[knowledge:impact] 基线 ${result.resolved_base_commit.slice(0, 8)}，变更文件 ${result.changed_files.length} 个，命中条目 ${result.impacted_entries.length} 个：`,
      ];
      for (const entry of result.impacted_entries) {
        const detail = entry.matched_paths
          .map(m => `${m.path}[${m.reasons.join('+')}]`)
          .join(', ');
        lines.push(`- ${entry.id} (${entry.title}) <- ${detail}`);
      }
      return lines.join('\n');
    }
    case 'review':
      return `[knowledge:review] 已更新 ${result.entry_id} 复核记录 (${result.review.reviewed_on} @ ${result.review.reviewed_commit.slice(0, 8)})`;
    default:
      return JSON.stringify(result, null, 2);
  }
}

function main() {
  let parsed;
  let wantJson = process.argv.includes('--json');
  try {
    parsed = parseArgs(process.argv);
    wantJson = Boolean(parsed.flags.json);
    if (parsed.subcommand === 'help') {
      process.stdout.write(
        [
          'Usage: node scripts/knowledge-index.cjs <build|check|find|impact|status|review> [options]',
          '  build',
          '  check [--strict-review]',
          '  find <query> [--limit N] [--include-history] [--json]',
          '  impact --base <commit> [--json]',
          '  status [--json]',
          '  review --id <id> --reason <text>',
        ].join('\n') + '\n',
      );
      process.exit(0);
    }

    const repoRoot = parsed.flags.root
      ? path.resolve(parsed.flags.root)
      : path.resolve(__dirname, '..');

    let result;
    switch (parsed.subcommand) {
      case 'build':
        result = cmdBuild(repoRoot);
        break;
      case 'check':
        result = cmdCheck(repoRoot, {strictReview: Boolean(parsed.flags['strict-review'])});
        break;
      case 'status':
        result = cmdStatus(repoRoot);
        break;
      case 'find': {
        const query = parsed.positionals.join(' ');
        const limit =
          parsed.flags.limit !== undefined ? Number(parsed.flags.limit) : 5;
        if (!Number.isInteger(limit) || limit <= 0) {
          throw new KnowledgeError(2, 'INVALID_LIMIT', '--limit 必须是正整数');
        }
        result = cmdFind(repoRoot, query, {
          limit,
          includeHistory: Boolean(parsed.flags['include-history']),
        });
        break;
      }
      case 'impact':
        result = cmdImpact(repoRoot, parsed.flags.base);
        break;
      case 'review':
        result = cmdReview(repoRoot, parsed.flags.id, parsed.flags.reason);
        break;
      default:
        throw new KnowledgeError(2, 'UNKNOWN_SUBCOMMAND', `未知子命令: ${parsed.subcommand}`);
    }

    if (wantJson) {
      process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    } else {
      process.stdout.write(`${formatHuman(result)}\n`);
    }
    process.exit(0);
  } catch (err) {
    const exitCode = err instanceof KnowledgeError ? err.exitCode : 2;
    const code = err instanceof KnowledgeError ? err.code : 'UNEXPECTED_ERROR';
    const message = err && err.message ? err.message : String(err);
    const entryId = err instanceof KnowledgeError ? err.entry_id : null;
    const errPath = err instanceof KnowledgeError ? err.path : null;
    const cmd = parsed ? parsed.subcommand : 'unknown';

    if (wantJson) {
      const payload = {
        schema_version: SCHEMA_VERSION,
        command: cmd,
        results: [],
        warnings: [],
        error: {
          code,
          entry_id: entryId,
          path: errPath,
          message,
        },
      };
      process.stdout.write(`${JSON.stringify(payload, null, 2)}\n`);
    } else {
      const loc = [entryId ? `entry=${entryId}` : null, errPath ? `path=${errPath}` : null]
        .filter(Boolean)
        .join(', ');
      process.stderr.write(
        `[knowledge:${cmd}] ERROR (${code}${loc ? `; ${loc}` : ''}): ${message}\n`,
      );
    }
    process.exit(exitCode);
  }
}

main();
