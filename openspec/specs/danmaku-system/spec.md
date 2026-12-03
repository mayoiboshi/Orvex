# Danmaku System Specification

## Purpose
定义 Orvex 原生 120Hz 弹幕引擎、时间轴弹幕密度热度曲线、多源匹配（同目录本地文件、弹弹play API v2 及 HTTPS 反代）、实时关键词与正则屏蔽词过滤、多形态显隐联动以及双端控制交互规范。

## Requirements

### Requirement: 120Hz 原生弹幕渲染引擎与时间轴热度曲线
`OrvexDanmakuOverlayView` SHALL 采用 `CADisplayLink`（60–120Hz `CAFrameRateRange`）、`CALayer` 复用池与 `UIGraphicsImageRenderer` 位图缓存及后台串行预热队列渲染滚动、顶部和底部弹幕，实现防重叠轨道调度、倍速/seek/时间偏移同步与紧凑模式字号缩放；同时 `OrvexDanmakuHeatmapView` MUST 在全屏进度条上方绘制双 `CAShapeLayer` 弹幕密度面积曲线。

#### Scenario: 倍速、拖拽定位与时间偏移同步弹幕时间轴
- **WHEN** 用户在全屏或竖屏播放中调整播放速率、拖动进度条跳转或设置 ±0.5s 弹幕偏移
- **THEN** 弹幕层以当前真实播放时钟加 `_timeOffsetSec` 立即重算位置并同步推进，同时进度条上方密度曲线高亮已播放片段

### Requirement: 多源弹幕自动匹配、手动搜番、本地导入与 7 天缓存
`OrvexDanmakuService` SHALL 在开播时按优先级加载弹幕：优先匹配同目录同名 `.xml`/`.json` 边车文件，其次在开启自动匹配时计算文件前 16MB 流式 MD5 与 `fileSize` 调用 `/api/v2/match` 及 `/api/v2/comment/{id}?withRelated=true`；当官方 `api.dandanplay.net` 已填 `AppId`/`AppSecret` 时 MUST 附带 `X-AppId`/`X-Timestamp`/`X-Signature` SHA256 鉴权头，使用自定义 HTTPS 反代时支持免签直连；同时支持 `/api/v2/search/episodes` 手动搜番、系统文件选择器导入本地 XML/JSON 与 `Library/Caches/OrvexDanmaku` 7 天磁盘缓存。

#### Scenario: 同目录边车 XML 优先及无密钥反代安全校验
- **WHEN** 视频同目录存在同名 `.xml` 文件或用户在设置中配置 HTTPS 反代地址
- **THEN** 存在本地边车文件时无需网络密钥即自动挂载，非 `https://` 或含非法凭据的 API 地址被规范化回退为默认官方地址

### Requirement: 实时屏蔽词过滤与弹幕偏好持久化
`OrvexDanmakuPreferences` SHALL 将开关、自动加载、显示区域比例、透明度、字号缩放、速度、同屏上限、类型开关（滚动/顶部/底部/彩色）、繁简转换模式（`chConvert`）、屏蔽词库与源凭据持久化至 `NSUserDefaults` 并广播变更通知；普通关键词（大小写不敏感子串）及 `re:` / `/.../` 正则规则 MUST 经过合法性校验后在客户端实时过滤渲染与热度统计。

#### Scenario: 添加无效或有效屏蔽词并即时刷新画面
- **WHEN** 用户在原生弹幕面板或 `DanmakuSettingsModal` 输入空内容、超长/非法正则 `re:[invalid(` 或合法关键词
- **THEN** 非法正则被拒绝并给出错误提示，合法规则加入词库后立即过滤当前已加载弹幕列表并重新计算密度曲线

### Requirement: 多形态显隐联动与双端控制入口
全屏播放右下角 SHALL 提供原生 Liquid Glass 弹幕胶囊按钮（点击弹出含「基础调节 / 屏蔽过滤 / 弹幕源切换」三页的 `danmakuPanel`，长按快速开关弹幕），竖屏 `PlayerAdvancedSheet` 与全局 `Settings › 播放`（`DanmakuSettingsModal`）提供对应配置入口；当进入底部迷你播放器、系统画中画、全屏选集层、交互退场或 DLNA 投屏激活状态时，引擎 MUST 自动隐藏弹幕视图与热度曲线并暂停 `CADisplayLink`。

#### Scenario: 切换至底部迷你窗或画中画时自动暂停弹幕渲染
- **WHEN** 玩家关闭全屏/详情进入底部迷你播放条或进入系统画中画
- **THEN** `_danmakuOverlayView` 隐藏且 `CADisplayLink` 暂停以节省能耗，仅保留已加载弹幕内存状态待回到播放页立即恢复

#### Scenario: 投屏激活期间隐藏弹幕层并暂停渲染时钟
- **WHEN** 玩家在本地正在渲染弹幕时连接 DLNA 设备开始投屏
- **THEN** 本地 `_danmakuOverlayView` 与 `_danmakuHeatmapView` 自动隐藏并暂停 `CADisplayLink`，待结束投屏回到本地播放时按恢复后的进度同步恢复弹幕渲染

### Requirement: 弹幕静态预分轨防跳行、底部转滚动避让字幕与请求容错取消
`OrvexDanmakuOverlayView` SHALL 在弹幕数据集或视口参数变化时按排序时间轴一次性预计算各弹幕的静态轨道与前缀结束时间索引，在任意前进/后退 Seek 或时间偏移切换时保持弹幕轨道稳定不跳行；同时支持默认开启的「底部弹幕转滚动」偏好（`orvex.danmaku.bottomToScroll`），将底部固定弹幕转为滚动轨道以避让双语/外挂字幕区域；`OrvexDanmakuService` MUST 在瞬时网络失败时延迟 1 秒自动重试一次并在切集或换源时立即取消在途请求。

#### Scenario: 开启底部转滚动并在连续拖拽 Seek 时保持轨道不跳行
- **WHEN** 用户在启用双语或外挂字幕的视频中开启「底部转滚动」，并多次前后来回 Seek 同一密集弹幕片段
- **THEN** 原先处于底部的模式 4 弹幕被调度到滚动轨道中展示而不压挡底部字幕
- **AND** 同片源同视口下的弹幕通过静态预分轨定位在相同轨道槽位渲染，不因前序弹幕回收产生跳行

#### Scenario: 弹幕匹配遭遇瞬时超时重试及切集取消旧请求
- **WHEN** 弹幕接口首次请求超时或用户尚未等待完成便切换下一集/更换弹幕源
- **THEN** 瞬时超时或 502/503/504 错误在未被取消时等待 1 秒后自动重试一次，鉴权失败（401/403）、404 或空结果不重复重试
- **AND** 切集或换源立即取消在途 `NSURLSessionDataTask`，防止旧集弹幕结果污染新集界面
