# repository-knowledge-index：Orvex 仓库知识索引建设（K0—K6）

- 等级及依据：M；文档、跨层说明、知识清单、本地 Node 维护脚本与工具行为测试，沿用现有产品架构，不修改产品源码、持久化格式、Codegen 或原生依赖。
- 状态：待验收
- 当前阶段：Acceptance（K0—K6 全部可执行工作已完成，待用户审阅验收）
- 工作树/分支/基线：`/Users/wanzhenyu/AntiGravityProjects/orvex_rn-knowledge-index` · `chores/repository-knowledge-index` · 基线 `93b2b020f1310c7c19a3403b3644478547fe43b5`（与 `main` / `origin/main` 一致）
- 负责人及并发占用：独立 worktree 隔离执行，主工作树 `/Users/wanzhenyu/AntiGravityProjects/orvex_rn`（`feature/player-hud-color-danmaku-polish`）未受影响
- 阻碍：当前磁盘可用约 34 GiB（低于 `Makefile` `disk-check` 35 GiB 阻断阈值）且本轮零原生产品源码改动，未执行真机构建/覆盖安装与真机验收；12 次全隔离 A/B 对照受限于单会话上下文与只读子 agent 无 shell，改为明确声明的「单次可用性检查」。
- 下一步：等待用户审阅分支 `chores/repository-knowledge-index` 的变更与评估结果；验收通过后再执行合入 `main` 与推送。

> 本任务为 M 级文档与工具链任务，已按 `docs/tasks/TEMPLATE.md` 删去不适用的交互原型与双关卡占位章节。

## 需求与验收标准

按“Orvex 仓库知识索引执行路线（K0—K6）”完成：
1. 统一入口 [INDEX.md](../../INDEX.md) 与结构化清单 [manifest.json](../../knowledge/manifest.json)（20 条知识：10 项 `capability.*` + 4 项 `contract.*` + 6 项 `flow.*`）。
2. 对齐 [README.md](../../../README.md)、[AGENTS.md](../../../AGENTS.md)、[FEATURES.md](../../FEATURES.md)、[ARCHITECTURE.md](../../ARCHITECTURE.md)、[DATA_MODEL.md](../../DATA_MODEL.md)、[DECISIONS.md](../../DECISIONS.md)、[ROADMAP.md](../../ROADMAP.md)、[STATUS.md](../../verification/STATUS.md)、[DEVELOPMENT.md](../../DEVELOPMENT.md)、[TESTING.md](../../TESTING.md) 的职责边界与已核实事实冲突。
3. 编写协议文档 [protocol.md](../../knowledge/protocol.md) 与跨层说明（[media-identity.md](../../knowledge/media-identity.md)、[playback-session.md](../../knowledge/playback-session.md)、[persistence-recovery.md](../../knowledge/persistence-recovery.md)、[native-build.md](../../knowledge/native-build.md)、[flows.md](../../knowledge/flows.md)）。
4. 实现 `scripts/knowledge-index.cjs` 与 `scripts/knowledge/index-lib.cjs`（零外部新依赖），确定性生成 `docs/INDEX.md`、[storage-keys.json](../../knowledge/generated/storage-keys.json) 与 [native-interfaces.json](../../knowledge/generated/native-interfaces.json)，接入 `package.json` 与 `Makefile`（`make check` 包含 `knowledge-check`）。
5. 编写 [__tests__/knowledgeIndex.test.js](../../../__tests__/knowledgeIndex.test.js) 覆盖第 9.1 节全部场景，对全部 20 个 `active` 条目执行 `knowledge:review`，并通过 `knowledge:check --strict-review` 与 `make check`。
6. 完成六题检索评估并写入 [evaluation.md](evaluation.md)。

## 技术设计与三项静态风险核查

- **K0 基线与 A 组对照**：执行时 `main` / `origin/main` 位于 `93b2b020f1310c7c19a3403b3644478547fe43b5`，独立 worktree 零业务未提交改动，A 组基线即 `93b2b02`。
- **附录 A 三项静态控制流风险在 `93b2b02` 复核结果（全部保持 `confirmed-static`，本轮未改产品代码）**：
  - **A1**（`@orvex/library/v1` 损坏/未知 schema 写覆盖，`src/media/libraryStore.ts` + `src/media/libraryState.ts`）：`confirmed-static`，已登记于 [persistence-recovery.md](../../knowledge/persistence-recovery.md) 与 [DATA_MODEL.md](../../DATA_MODEL.md)。
  - **A2**（受管下载目录按名称回退，`src/app/useMediaCatalog.ts` `syncManagedDownloadsFolder`）：`confirmed-static`，已登记于 [media-identity.md](../../knowledge/media-identity.md) 与 [flows.md](../../knowledge/flows.md)。
  - **A3**（AI 字幕异步失败分支无会话/代次核验，`ios/OrvexRN/Player/RCTOrvexVLCPlayer+Subtitles.mm`）：`confirmed-static`，已登记于 [playback-session.md](../../knowledge/playback-session.md) 与 [flows.md](../../knowledge/flows.md)。

## 分阶段实施计划与进度

- [x] K0：确认 Git 仓库基线 `93b2b02`、创建独立 worktree `chores/repository-knowledge-index`、复核 A1/A2/A3、冻结 A 组基线与建立任务主记录
- [x] K1：对齐 `README.md`、`AGENTS.md` 与 `docs/` 核心文档职责与已核实冲突（保留历史验证记录不篡改）
- [x] K2：建立知识协议 `protocol.md` 与 10 项 `capability.*` 清单映射
- [x] K3：补齐 4 类 `contract.*` 与 6 条 `flow.*` 跨层说明及清单条目
- [x] K4：实现 `scripts/knowledge-index.cjs` 与 `scripts/knowledge/index-lib.cjs`，生成 `INDEX.md`、`storage-keys.json`（20 固定键）、`native-interfaces.json`（7 Codegen 组件 + 6 NativeModules）并接入 `package.json` / `Makefile`
- [x] K5：编写 `__tests__/knowledgeIndex.test.js`（5/5 通过）、逐条核对并执行 20 条 `knowledge:review`、跑通 `knowledge:check --strict-review` 与 `make check`（105/105 套件，561/561 测试）
- [x] K6：运行 Q1—Q6 检索单次可用性检查写入 `evaluation.md`，核对零生产源码改动后更新任务状态为 `待验收`

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| 工具行为测试 | Node v26.13.1 / Jest (`chores/repository-knowledge-index`) | `npm test -- --runInBand --forceExit __tests__/knowledgeIndex.test.js` | 通过（1/1 套件，5/5 用例） | [__tests__/knowledgeIndex.test.js](../../../__tests__/knowledgeIndex.test.js) |
| 生成物幂等构建 | Node v26.13.1 | `npm run knowledge:build`（连续两次） | 通过（第 2 次无写入） | [docs/INDEX.md](../../INDEX.md) |
| 严格复核门禁 | Node v26.13.1 | `npm run knowledge:check -- --strict-review` | 通过（20 条目、3 份生成物一致） | [manifest.json](../../knowledge/manifest.json) |
| 全仓质量门禁 | Node v26.13.1 / `93b2b02` + 本分支知识变更 | `make check`（`tsc --noEmit` + `eslint .` + 105 suites / 561 tests + `knowledge:check` + `git diff --check`）与 `npx eslint . --max-warnings=0` | 通过（0 错误 0 警告） | — |
| 影响范围检测 | Git CLI | `npm run knowledge:impact -- --base 93b2b020f1310c7c19a3403b3644478547fe43b5` | 通过（23 文件命中 13 条目） | — |
| 六题检索评估 | Node v26.13.1 | `npm run --silent knowledge:find -- "<Q1..Q6>" --limit 3 --json` | 单次可用性检查通过（6/6 命中，0 关键错误；12 次隔离 A/B 未执行） | [evaluation.md](evaluation.md) |
| iOS 构建与真机覆盖安装 | — | 未执行 | Not Tested（磁盘 ~34 GiB 低于 `disk-check` 35 GiB 阈值，且本轮零原生产品代码修改） | — |
