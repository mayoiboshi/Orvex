# subtitle-system-v2：播放器字幕系统重构与增强（扁平菜单 + 主副双字幕 + 网络搜字 + 样式设置）

- 等级及依据：L；横跨 VLCKit 4.x 双轨渲染 API（`selectTextTracks:` / `currentSubTitleFontScale` / 自由类型字体与边距选项）、播放器两级原生悬浮菜单重构、RN/原生设置持久化以及外部网络字幕接口搜索下载缓存。
- 状态：已完成
- 当前阶段：Acceptance（真机验收通过并合入 `main`）
- 工作树/分支/基线：`feature/subtitle-system-v2`（基于 `main` @ `33af926`）
- 负责人及并发占用：单线程执行
- 阻碍：无
- 下一步：—（已合入 `main`，进入定期 Review 与后续按需迭代）

## 需求与验收标准

### 目标
1. **扁平化二级字幕菜单**：点击播放器底部「字幕」直接展示核心入口：`关闭字幕`、视频自带`内置字幕轨`（如有）、`本地字幕 ›`、`网络字幕搜索 ›`、`AI 字幕 ›`、`字幕样式与同步 ›`，点击对应项弹出独立二级液态玻璃浮层设置。
2. **主副双字幕**：顶部提供 `主字幕 | 副字幕` 分段切换；支持同时启用任意两路文本字幕（例如中文字幕 + 日文字幕、内置字幕 + 本地/网络/AI 字幕），底层由 VLCKit 4.x `selectTextTracks:` 同步渲染（含画中画合成）。
3. **解除内置字幕限制**：视频含内嵌字幕轨时，仍可直接打开 `本地字幕`（同目录自动/手动匹配与文件导入）或 `网络字幕搜索`，并支持为主或副槽位挂载。
4. **网络字幕搜索（Phase 2）**：基于剧集名/自定义关键词从公开免配置接口（迅雷字幕接口直链）及可选用户配置的 ASSRT Token 搜索下载外部字幕并挂载持久化。
5. **字幕样式与同步（Phase 3）**：支持字号缩放（实时）、位置边距、字体风格、颜色与描边及时间偏移微调，在播放页与设置页双向互通。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：交互结构与接入范围 | 已批准 | 2026-11-24：「A1 扁平化一级入口」「A2 迅雷免配置公开源 + 可选 ASSRT Token」「允许内置+外挂叠加，同步做主副双字幕及字体/位置等样式设置」 | 批准采用两级扁平菜单、主副双字幕、迅雷+可选ASSRT、字体/字号/位置/颜色设置方案。 |
| B：三阶段实施计划 | 已批准 | 2026-11-24：「确认」 | 批准按 Phase 1（菜单与主副双字幕）→ Phase 2（网络搜字）→ Phase 3（完整样式配置）分阶段推进，每阶段真机验收。 |

## 技术设计

- **双轨状态与轨道封装（`OrvexModernProductionTracks`）**：保留单轨接口兼容音频与既有测试，新增 `observedSelectedSubtitleTokens` 与 `submitSubtitleTokens:session:generation:` 调用 `[VLCMediaPlayer selectTextTracks:]`（空数组调用 `[VLCMediaPlayer deselectAllTextTracks]`）。
- **播放器菜单槽位状态（`RCTOrvexVLCPlayer`）**：新增 `_subtitleSlotIndex`（`0` 主 / `1` 副）、`_primarySubtitleToken`、`_secondarySubtitleToken` 与 `_subtitleFontScale`，并通过 `applySubtitleToken:toSecondarySlot:` 统一提交双轨及持久化主字幕记忆。
- **兼容性边界**：仅当操作主槽位（或无副槽位时关闭）才写入 `OrvexSubtitleMemory`，不破坏既有单轨记忆格式。

## 分阶段实施计划

- [x] **Phase 1**：扁平化字幕菜单 + 顶部 `主 | 副` 切换 + VLCKit 4.x 主副双字幕引擎 + 统一 `本地字幕`（解除内置字幕阻塞）+ 基础实时字号/延迟调整 + 合约测试更新。
- [x] **Phase 2**：`OrvexOnlineSubtitleService`（迅雷公开直链 + 可选 ASSRT Token 搜索/下载）+ 播放器内嵌关键词修改与 ASSRT Token 配置 + 「网络字幕搜索」主副双槽位下载挂载与记忆。
- [x] **Phase 3**：`OrvexSubtitleStyle` 持久化与 VLC FreeType/libass 选项应用 + `主 | 副` 分段、`字幕开关`、`搜索字幕` 文案优化 + 卡片式「字幕设置」UI（延迟步进、条形滑块调节尺寸/0%–100% 位置/透明度、默认不勾选阴影、粗体/斜体、文字/描边内联色板选择器、自定义字体导入、一键重置）+ 倍速/音轨/设置暗色卡片浮层统一（`d8d58be`）+ `vlckit4-ass-style-overrides.patch`（ASS/SSA 选择性样式覆盖）+ `vlckit4-subtitle-live-style-and-seek.patch`（零重开实时样式生效、seek 与中途退出重进/切轨字幕热加载，commits `0a18744`, `c5f22d2`）。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| Phase 1 静态检查与真机安装 | iPhone 17 Pro Max (`OrvexRN-Test`) | `make check` / `xcodebuild` / `devicectl install` | 通过 | commits `b4a9b3d`, `b71c0e50` |
| Phase 2 静态检查与真机安装 | iPhone 17 Pro Max (`OrvexRN-Test`) | `make check` / `xcodebuild` / `devicectl install` | 通过 | commit `fdbb28c` |
| Phase 3 实时样式/位置/字体/UI 与真机验收 | iPhone 17 Pro Max (`OrvexRN-Test`) | `make check` / `xcodebuild` / `devicectl install` + 真机 ASS/SRT/退出重进热加载验收 | 通过（2026-11-26） | commits `0a18744`, `c5f22d2` |
