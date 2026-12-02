# Orvex 仓库知识索引协议（v1）

本协议规定 `docs/knowledge/manifest.json`（`schema_version: 1`）、跨层文档分工与 `scripts/knowledge-index.cjs` 本地工具的运行规则。统一导航入口见 [docs/INDEX.md](../INDEX.md)。

## 1. 事实来源分工

| 位置 | 职责 | 边界 |
| --- | --- | --- |
| [AGENTS.md](../../AGENTS.md) | 协作红线、分级交付、知识维护约定 | 不塞入全仓清单或具体规格全文 |
| `openspec/specs/<domain>/spec.md` | 现行产品行为要求（WHAT）与场景 | 根目录 `specs/` 是 RN Codegen 组件声明，非产品行为规格 |
| `src/`、`ios/OrvexRN/`、`ios/Podfile`、`project.pbxproj` | 当前实现与构建配置（HOW） | 代码观察不直接等同于“已真机验收” |
| [docs/ARCHITECTURE.md](../ARCHITECTURE.md)、[docs/DATA_MODEL.md](../DATA_MODEL.md)、[docs/DECISIONS.md](../DECISIONS.md) | 架构职责、数据模型、技术决定及替代关系 | 与代码存在已知差异时须如实标出 |
| `docs/knowledge/*.md` | 薄跨层契约与六条端到端流程说明 | 解释分散关系、所有权与生命周期，不复制全文规格 |
| `docs/verification/`、`openspec/changes/archive/*/tasks.md` | 某版本、某环境、某范围的验证记载与归档历史 | 历史记录保留原版本号与局限性；不自动代表当前行为 |

## 2. `manifest.json` 结构规范

顶层固定字段：`schema_version`（必须为 `1`）、`repository`（`"mayoiboshi/orvex_rn"`）、`entries`（条目数组）。对未知字段一律报结构错误（退出码 `1`）。

每个条目包含必填字段：

- `id`：全仓唯一稳定 ID，前缀必须与 `kind` 一致：`capability.<name>`、`contract.<name>`、`flow.<name>`。不以标题、行号或文件名作为 ID。
- `kind`：`capability` | `contract` | `flow`。
- `title`、`summary`、`aliases`（字符串数组，不堆砌评测答案）。
- `lifecycle`：`active` | `experimental` | `historical` | `deprecated`。`active` 仅表示当前有效知识入口，不代表全量场景已真机通过。
- `path`：主说明文件的仓库相对路径；`heading`（可选）：主说明文件中的唯一 Markdown 标题。
- `refs`：关联条目稳定 ID（允许双向关系与环；只作导航，不递归扩散失效）。
- `sources`：有序阅读来源，每项含 `kind`、`path`、`purpose` 与可选 `locator`（`{"kind":"literal","value":"..."}` 或 `{"kind":"heading","value":"..."}`）。
  - `sources.kind` 取值：`spec` | `code` | `codegen` | `decision` | `test` | `verification` | `build` | `patch` | `history`。
  - `test` 必填 `test_level`（`logic` | `component-mock` | `source-contract` | `native-host` | `ui-simulator` | `device`），可选 `command`（参数数组）。
  - `verification` 必填 `evidence_mode`（`recorded` | `executed`）与非空 `scope` 数组，可选 `execution_commit`（不可确定时填 `null`）、`environment`、`result`、`limitations`。
- `watch`：`file` / `tree` 显式路径观察列表（`tree` 匹配目录边界，例如 `src/media` 不匹配 `src/metadata`）。
- `review`：未复核为 `null`；只能由 `knowledge:review` 在人工/agent 实际核对后写入，含 `reviewed_commit`、`reviewed_on`、`source_digest`、`content_digest`、`note`。

## 3. 防自指排除表与摘要规则

以下位置永久排除在文件摘要与显式来源（`path` / `sources`）之外：

- `docs/knowledge/manifest.json`
- `docs/INDEX.md`
- `docs/knowledge/generated/` 下全部自动生成文件
- 依赖目录、构建产物、二进制文件（`node_modules/`、`build/`、`ios/Pods/`、`local_pods/*/*.xcframework/`、`prototypes/` 等）

规则摘要：

1. 文本文件统一 `CRLF -> LF` 后以 UTF-8 计算 SHA-256；文件集合基于 Git 跟踪文件及未被忽略的未跟踪文本文件；文件删除后路径自然退出集合，仅暂存或提交该删除不改变摘要。
2. `source_digest` 同时绑定规范化条目定义（排除 `review`、递归排序对象键）与排序后的观察文件摘要；`content_digest` 为主说明文件正文摘要。
3. 生成物中严禁写入当前时间戳或当前 `HEAD` SHA，保证 `build` 幂等与 `check` 只读一致性。
4. `build` / `check` 绝不会静默更新或篡改 `review` 字段；CLI 工具本身**不能替代人工或 agent 的语义复核**。

## 4. 本地 CLI 与退出码

| 命令 | 用途 | 只读性 |
| --- | --- | --- |
| `npm run knowledge:build` | 校验输入并确定性生成 `docs/INDEX.md`、`storage-keys.json`、`native-interfaces.json` | 仅原子更新有变化的生成物，不改 `review` |
| `npm run knowledge:check` | 校验结构、安全路径、引用、`locator` 与生成物字节一致（`--strict-review` 时拒绝未复核 `active` 条目） | 全程只读 |
| `npm run knowledge:find -- "<查询>" --limit 3 [--include-history] [--json]` | 按关键词检索命中条目并输出阅读顺序、来源、关联与验证边界 | 全程只读 |
| `npm run knowledge:impact -- --base <rev> [--json]` | 按 Git 差异与未跟踪文件列出全部受影响条目 | 全程只读 |
| `npm run knowledge:status [--json]` | 报告 `unchanged` / `needs-review` / `unreviewed` / `invalid` | 全程只读 |
| `npm run knowledge:review -- --id <id> --reason "<具体复核依据>"` | 在实际核对后更新单个指定条目的 `review` | 仅更新目标条目 `review` |

退出码：`0` 正常完成（`status`/`impact` 报告 `needs-review` 仍返回 `0`）；`1` 结构错误、失效引用、越界路径、生成物不一致或 `--strict-review` 下有未复核 `active` 条目；`2` 参数错误或 Git / I/O 环境失败。

## 5. 日常最短维护路径

1. 修改前：`docs/INDEX.md` 或 `npm run knowledge:find` 定位规格、契约与源码入口。
2. 改动后：`npm run knowledge:impact -- --base <基线>` 检查命中的条目。
3. 若职责、身份、会话、存储或构建路径变化，更新对应正文并运行 `npm run knowledge:build`。
4. 逐条核对变化与正文后运行 `npm run knowledge:review -- --id <id> --reason "<原因>"`。
5. 提交前运行 `npm run knowledge:check -- --strict-review` 与 `make check`。
