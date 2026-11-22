# Bangumi 作品资料链路实施方案（历史归档方案）

> [!NOTE]
> 本文档为 2026-11-14 第一阶段接入时的历史实施计划，已归档供溯源参考。当前实现已完整集成并支持目录来源，现行架构与数据契约请查阅 [ARCHITECTURE.md](../ARCHITECTURE.md) 与 [DATA_MODEL.md](../DATA_MODEL.md)。

状态：**已获用户确认，按 A→B→C→D 分阶段实施；A、B1、B2、C 已完成代码与定向检查（2026-11-14）。D 已通过 iOS Simulator 构建和 iPad 空库启动截图；实体设备、非空媒体界面及真实网络验收仍未完成。** 阶段性完成仍以本仓库代码和验证记录为准。

## 目标与范围

让 RN 本地导入的动画视频能够获得可检查、可纠正的 Bangumi 作品关联，并用于媒体库资料展示、剧集聚合和首页“最近添加”作品卡片。匹配失败或离线时仍可按文件名使用本地媒体库和播放历史。

第一阶段只覆盖本地导入文件与 Bangumi 动画 subject。保留原始文件名、媒体 UUID、相对路径、导入时间和播放历史；不扫描目录、不读取 Flutter 私有数据、不合并不同导入副本。非动画、电影或无法可靠判断的候选始终可单独保留，不强制归组。下载、其他资料源、收藏与同步不在范围内。

## 现状依据

- RN 已有 `animeFilename` 文件名解析及 `librarySeries` 的本地派生作品/分集分组；这只是展示分组，不代表确认过的 Bangumi 关联。
- RN 当前 `@orvex/library/v1` schemaVersion 1 只保存媒体和播放历史。应用架构说明不导入 Flutter 私有数据。
- Flutter 原版有 subject/episode 模型、`AnimeMetadataController`、Bangumi API 客户端、独立的 metadata JSON、匹配状态和候选确认 UI、手动关联、海报缓存、Bangumi 与本地索引候选来源，以及首页按确认 subject 聚合 recent works。此处借鉴行为和边界，不要求 RN 复刻 Flutter 内部类型。

## 已核实的 API 边界（2026-11-14）

- 官方 OpenAPI 当前提供 `POST https://api.bgm.tv/v0/search/subjects`（分页参数 `limit`/`offset`，JSON 关键词和筛选），`GET /v0/subjects/{subject_id}`，以及 `GET /v0/episodes?subject_id=...&limit=...&offset=...`。公开只读请求不要求用户 OAuth token；API 定义是可选 Bearer。作品搜索 schema 明确标注实验性，实际行为可能变化，客户端需做响应校验、兼容可选字段并保留手动搜索/纠正退路。
- 条目搜索使用 v0 endpoint 与当前 Flutter 原版一致；原版以 `type: [2]` 限定动画并按 600ms 最小间隔串行请求。RN 初版沿用单队列与不少于 600ms 的间隔作为保守基线，但不将 600ms 宣称为 Bangumi 官方限额；遇 HTTP 429 按 `Retry-After` 冷却并提供用户可重试状态。实现前仍需复核官方文档和响应实际版本。
- 官方 API README 要求非浏览器使用者指定自定义 User-Agent；应用分发时加入版本号，开源应用应附项目主页，并避免 `database` 或泛用 `Bangumi/1.0`。RN 当前未配置公开项目主页；实现默认值为 `OrvexRN/1.0 (iOS; dev.orvex.orvex.rn)`，取自 RN target 的 `MARKETING_VERSION` 和 Bundle ID，不包含 Mac 用户名、媒体文件名或用户数据。若日后公开项目主页，按官方建议评估补入。
- Phase A episode client 请求显式带 `type=0`，仅读取 Bangumi 正片集（与 Flutter 原版 API 查询相同）；特别篇等其他 episode type 暂不纳入此链路，后续由作品详情需求再决定是否扩展。
- 官方 API 的主体数据仍应在卡片外请求；仅在需要时读取 `subject_id` 的 episode 页面，按文档分页边界读取，不批量下载整库章节。图片走 subject image endpoint，并校验 HTTPS 主机及重定向目标后才落入可重建缓存。

参考：[Bangumi API OpenAPI v0](https://github.com/bangumi/api/blob/master/open-api/v0.yaml)、[Bangumi API README 与 User-Agent 要求](https://github.com/bangumi/api/blob/master/README.md)、[User-Agent 具体建议](https://github.com/bangumi/api/blob/master/docs-raw/user%20agent.md)。

## 推荐职责边界

在 RN 新增四个窄职责模块，仍由 RN 功能层编排，不新增通用插件框架：

1. `src/metadata/animeModels.ts`：subject、episode、候选、匹配状态和序列化结构。区别“Bangumi subject ID”“本地文件 UUID”和“文件名推导作品键”。
2. `src/metadata/bangumiClient.ts`：只负责 Bangumi HTTP 请求、响应校验、超时、取消和 API 错误分类。基础 URL 与 User-Agent 集中定义；请求速率约束和重试边界按实现时的官方文档核验后确定。
3. `src/metadata/metadataStore.ts`：将已确认关联、自动匹配偏好、最近候选/状态及 subject 元数据写入独立版本化存储；写入串行、损坏条目隔离。缓存封面只存可重建副本，不把网络 URL 当成本地文件。
4. `src/metadata/metadataController.ts`：扫描本地媒体、维护队列/代次、候选状态和手动操作；消费现有 filename parser 与派生作品，不能接管媒体 UUID、播放状态或 VLC 会话。

页面只订阅上述 controller 的只读快照并发送用户动作；匹配算法和网络/磁盘副作用不得放进卡片组件。

## 候选生成和确认

- 查询名来自现有文件名解析器的非空标题；保留 season/year/episode 仅用于候选提示和冲突检查。原始完整文件名仍用于搜索和文件身份。
- 自动关联必须基于唯一、可信的精确标题或已确认别名，并检查作品类型、年份/季度冲突和分集上界；多候选、仅模糊近似、不同季/版本或解析信息不足时进入“待确认”，不得自动并组。
- UI 显示候选中文名/原名、年份、分集数、类型和海报来源；用户可确认候选、搜索其他作品、手动输入 subject ID、保持单文件/忽略自动匹配，或取消。纠正一个已由同一文件名派生的作品组时，默认作用于该组的成员；若本组文件曾被分别手动确认，逐项确认优先，不能静默覆盖。
- 匹配键以稳定媒体 UUID 为主，并记录产生候选时的规范化查询和 matcher 版本。文件名改变或 matcher 规则升级只使自动结果失效/重查；人工确认必须保留，除非用户主动清除。
- 两个同标题的本地作品季/年边界保持分离，即使指向同一个 subject 也不自动重写原始本地分集关系。具体的跨季 Bangumi subject 表达由确认 UI 展示，不据标题直接合并文件。

## 存储与兼容

- **禁止扩展或重解释现有 `@orvex/library/v1` 的 schemaVersion 1。** 播放历史与导入文件库继续独立读写，旧版本原样可读。
- 新 metadata 数据使用独立键，例如 `@orvex/metadata/anime/v1`，顶层包含自身 `schemaVersion`、`automatic`、`records` 和 `queryCache`；具体字段经实现审阅后冻结。版本不支持时只忽略 metadata 并报告可重建/可重匹配状态，不清空媒体库或历史。
- 元数据记录引用 `mediaId`，subject 以 Bangumi 正整数 ID 作为外部标识；作品资料快照至少包含原名、中文名、类型、年份/日期、简介、总集数、评分、别名、平台和合法 HTTPS 海报 URL。episode 记录含 Bangumi episode ID、subject ID、sort/ep、名称、中文名、简介、airdate、duration。缺失字段允许为空，不将远端数据写入媒体文件记录。
- 查询缓存采用有限 TTL 和条目上限；用户确认的 subject 关系与远端查询缓存分开，过期资料刷新不得丢失关联。海报文件放应用 caches 可安全重建，命名使用 subject ID 和缓存版本；清理失败不能损坏 metadata 关联。
- 不迁移 Flutter 私有目录、Bangumi token、偏好、poster 或 metadata JSON；如未来需要跨应用迁移，另行设计显式导出/导入流程。

## 网络、缓存与离线行为

- 自动匹配默认行为和开关按原版设置页迁移；关闭后不再排入新自动请求，但不删除现有确认关系或阻止用户手动搜索。
- 请求必须有超时、取消和当前 generation/媒体 UUID 校验；过期响应不可覆盖用户后续手动确认。错误按离线/限流/授权/服务错误分类，以局部状态显示；不以无资料当作错误，也不把连接失败写成“未找到”。
- 在线结果缓存可过期；已确认关联离线仍有效，展示最后保存的作品快照与本地文件，不要求网络才能打开作品或播放。缓存缺失/损坏时回退到本地标题、色块和现有本地派生集数。
- 批处理遵循官方速率限制，避免导入大量文件后并发请求。暂停/关闭自动匹配时清空尚未开始队列并使正在进行请求失效；手动重试仅针对失败或待确认条目。
- 首阶段不内置大体积 bangumi-data 索引。是否提供离线名称索引应以资源体积、授权和实际离线需求单独评估；若后续采纳，只能作为候选来源，不能假装是 Bangumi 在线确认。

## UI 与作品聚合

- 设置页“资料匹配”将占位行改为可操作的自动匹配开关和状态/错误摘要，提供手动重试入口；不呈现未实现的离线索引选项。
- 文件/作品浏览视图中的条目使用确认 subject 的海报、中文/原名、年份、评分和匹配状态；无确认资料时沿用 RN 本地缩略图与文件名标题。
- 作品详情聚合已确认关联的文件并按季/集号排序，单集操作与“播放第一集”始终传原文件 UUID；重复副本保持各自可辨认，不因相同标题去重。未确认、忽略或无剧集号的文件仍在独立条目中可访问。
- 首页最近添加以 subject 聚合时，以该确认 subject ID 为键，按组内最近导入时间排序并遵循既有展示上限；没有确认 subject 的条目继续单文件展示。封面资料未缓存时显示本地视频帧/占位，不伪装为已下载海报。
- 所有资料卡提供“查看/更正资料”入口和来源标记；海报/标题加载不能阻塞点播或改变历史续播身份。

## 分阶段交付与验收

### A. 模型、存储与 API 基础

状态：**已完成并单独提交**（`4ec6256`）。

- 独立 schema 和解析器；验证坏 subject/episode/record 隔离、未知 schema 回退、序列化往返、独立键不触碰 library v1。
- 使用静态样例/模拟 HTTP 响应验证 API 解码、分页、速率限制、超时/取消与响应校验，不依赖真账号。
- 验收：空/损坏 metadata 不影响既有媒体/历史；作品资料缓存丢失时本地库仍可用；适用 typecheck/lint 和定向自动检查通过。

### B. 搜索、自动候选与人工确认

状态：**已完成 B1 控制层、B2 设置与人工确认 UI。**

- 接入查询队列、取消/代次边界、设置偏好、确认/纠正/忽略/手动搜索流程；候选模糊时不自动提交。
- B2 设置页现支持自动匹配开关、运行状态、失败/未找到重试及本地缓存/查询隐私说明。媒体库文件/作品网格、紧凑行和 WorkDetail 提供资料入口；iOS pageSheet 可编辑整理后标题、搜索/选择候选、手输 subject ID、重试、忽略或替换现有关系。分组操作明确显示作用范围，批量确认/忽略单次持久化并整体回滚；已有单文件人工关系优先保留。
- 页面仅把文件名解析后的片名传给 Bangumi 搜索，不发送视频、字幕或完整路径；候选海报直接显示来源 HTTPS URL，不另行下载/缓存。
- 验收：精确唯一结果、多个近似结果、无结果、网络失败、限流、用户快速纠正时迟到响应、重启恢复人工确认均有覆盖。

### C. 媒体库作品页与首页聚合

状态：**代码实现完成；自动检查通过情况见 `docs/verification/STATUS.md`；iOS 构建和非空 UI/真机观察未执行。**

- 仅当前有效且 `type=2` 的已确认记录能驱动 Bangumi 展示/聚合；人工确认可在重命名后保留，自动确认还须匹配 matcher version、解析查询及媒体身份 fingerprint。自动聚合要求已知 `totalEpisodes > 1`；人工确认的 TV subject 可在总集数未知时按明确集号语法聚合，自动记录的上界未知时保持单项。电影/非 series、无明确集号语法、未确认和不同 subject 均保留 UUID 单项。同一 UUID 输入去重，不同副本不去重；组代表项按原输入顺序中最近导入项决定，集数排序不会改变 tie 规则。
- WorkDetail 仅保存所选 work key，每次按最新 library 与 metadata selector 派生；关联被更换/忽略或媒体消失导致 key 不再存在时回到列表，仍存在的详情反映最新确认 subject。单集和“播放第一集”始终使用文件 UUID；媒体库作品模式中只有 `episodeBased` 系列卡进入作品详情，确认的电影/非 series 单项仍直接播放代表文件，资料按钮独立打开 Bangumi 关联。Home 先对全库按已确认 subject 聚合、按组内最新导入排序，再截取最多 8 项；系列和确认的电影/非 series 单项展示 Bangumi 标题、2:3 海报、年份、评分与来源，点击仍分别打开作品或播放原文件。未确认单项沿用 `animeDisplayTitle` 和本地缩略图。资料入口对 series 作用于整组，对单项作用于代表 UUID。
- 媒体库搜索还匹配当前有效确认 subject 的 name、nameCn、aliases。远端海报仅允许 `https://lain.bgm.tv`，只对 viewport 判定可见的卡片发起图片请求，失败回退本地缩略图/占位；不做 poster disk caching。
- 代码覆盖：subject 有效性、跨季聚合、不同 subject 隔离、人工 TV 未知总集数与自动未知上界边界、零填充 Conan 集数语法、无集号单项、电影单项、代表项 tie、全库 recent 排序与上限、重复 UUID 去重、别名搜索，以及 App 入口作用范围/UUID 点播/取消关联后从实时数据回到列表。

### D. 目标设备与媒体验收

状态：**部分完成；Simulator build/空库启动截图通过，物理设备验收未进行。**

- 在 iPadOS/iOS 26+ 设备使用用户自己的媒体库验证文件选择、重启恢复、网络不可用展示、手动更正和作品点播；不导入生成测试媒体、不清空 appData。
- 明确记录设备/OS、是否在线、已执行行为及未测试范围。自动测试、模拟器构建或截图不能替代 Bangumi 真请求/本地文件/真机行为反馈。

## 主要风险与决策点

- 模糊标题、重制版、剧场版、季度编号可能产生误匹配；保守的人工确认比错误归档安全。
- Bangumi 服务结构、配额、网络可达性、图片许可和使用条款需在实施前查询官方资料，不能从 Flutter 当前实现推断政策永远不变。
- AsyncStorage 单值大小增长；metadata 与 episode 快照需限制数量/大小并避免一次缓存整库 episode 列表。若实测超出合理范围，再单独设计文件型 metadata 存储，不预先引入数据库。
- iOS app 私有存储可随应用删除；本方案不承诺云备份或跨设备同步。
- 外部 artwork 的下载、缓存、授权声明和清理策略需依据来源条款复核；subject 资料页显示来源与可打开的 Bangumi subject 链接。

## 已确认的实施范围

用户已确认按 A→B→C→D 逐阶段交付；每阶段可独立审查和停止。授权仅针对本方案所列的 RN 本地媒体 Bangumi 匹配/作品资料链路，不扩展为目录扫描、其他数据源、云同步、下载或播放器会话重构。
