# 智能按集数匹配（Test34）

- 等级：M；状态：待验收。
- 基线：Test33 `1836105a7b3e3be79a980ea39e115403c2025471`；隔离分支 `staging/test34-episode-match`。
- 用户明确要求取消确认作品前提（本地记录）。同一已授权直接目录、完整扫描且同集候选唯一时可自动应用，0615 与 615 等价；多个语言/排名候选不自动择一。
- 不改变智能开关的生命周期；手选/记忆/Off 与内置字幕优先，旧会话/异步扫描/加载取消保护保留。自动匹配不写成手选记忆。
- 退役字幕目录确认按钮与扫描信任存储依赖；旧存储不迁移、不批量删除。已知作品/季数冲突仍可阻止自动匹配，但不要求任何作品身份。
- 不改视觉、播放器材质、标签栏、VLC、字体、签名身份；无设备查询、安装或模拟器操作。

## 验证

- `npm test -- --runInBand --detectOpenHandles`：70 suites / 407 tests 通过；`npm run typecheck` 通过；`npm run lint` 0 errors / 9 条既有 inline-style warnings。
- Foundation 实际生产方法提取探针：手选目录→关闭→新控制器/新进程恢复；自动匹配已应用但不写手选记忆；已记住手选/Off 阻止自动；真实复制、存储与dispatch，VLC/授权/UI 是明确 mock。
- 身份隔离、原生存储、恢复就绪/有限parse重试回归均通过。匹配器独立审查与App/native/controller链复审 PASS。
- iOS arm64 Test34 首次签名构建通过，最终commit后增量构建及archive验证记录在本地 `build/test34-candidate/validation.json`。
- 复用固定VLC框架，未重编。无设备查询、安装、启动、模拟器操作；实际VLC时序/媒体/画面均 Not Tested。自动选择仍需用户开启智能开关；多个可匹配候选只保留手选，不靠语言/排名选一个。
