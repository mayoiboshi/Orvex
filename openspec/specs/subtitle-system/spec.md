# Subtitle System Specification

## Purpose
定义 Orvex 字幕系统 V2 的行为契约，涵盖主副双字幕并发渲染、多来源字幕解禁、同目录字幕推荐与作品级显式信任作用域、在线搜字与按媒体记忆、以及零重开实时样式与字体管理。

## Requirements

### Requirement: 主副双字幕并发渲染与多来源共存
播放器一级字幕菜单（`RCTOrvexVLCPlayer+SubtitlePanel`）SHALL 扁平化展示关闭字幕、内嵌字幕轨、本地同目录/手动导入字幕、在线搜字、AI 字幕与字幕设置入口，并在顶部通过 `selectTextTracks:` 支持 `主字幕 | 副字幕` 任意双路并发加载，同时 MUST 解除内置字幕对同目录、外挂、在线与 AI 字幕的互斥限制。

#### Scenario: 分别挂载主字幕与副字幕
- **WHEN** 用户先选定一条内置日文字幕作为主字幕，再选择一条外挂或在线中文字幕作为副字幕
- **THEN** 播放器在同一会话内同时渲染主副两路字幕且不卸载先选轨道

### Requirement: 同目录字幕推荐与作品级显式信任作用域
`subtitleDirectoryController` SHALL 仅借用当前已授权目录 lease 扫描视频直接父目录并在每个异步边界核验 session/generation；已确认作品的目录授权保存在 `@orvex/subtitle-directory-trust/v1`（最多 10000 条）并以 `pending-v1` 实现 fail-closed，未具备稳定身份/作品时不自动授予目录信任。

#### Scenario: 同目录字幕推荐与显式信任回退
- **WHEN** 视频直接父目录存在候选字幕文件时
- **THEN** 推荐与手动加载严格绑定当前目录及已确认 Bangumi 作品身份
- **AND** 若确认或撤销写入曾中断，读取时优先通过 `pending-v1` 收敛状态且永不从备份恢复已撤销信任

### Requirement: 在线搜字下载与按媒体字幕选择记忆
原生 `OrvexOnlineSubtitleService` SHALL 支持基于迅雷公开直链与可选 `orvex.onlineSubtitle.assrtToken` 检索并下载字幕至 `Application Support/Orvex/OnlineSubtitles/`（单文件上限 `10 MiB`），同时 MUST 按媒体指纹 SHA-256 在 `Application Support/Orvex/SubtitleMemory/`（单文件上限 `32 MiB`）持久化当前选择并于重开、seek 或切集后恢复。

#### Scenario: 下载在线字幕并记忆路线以便续播恢复
- **WHEN** 用户在搜字页面下载并挂载某在线字幕后退出播放再重新打开同一视频
- **THEN** 字幕记忆在重新起播时自动重载对应不可变外挂字幕副本与轨道选择

### Requirement: 零重开实时字幕样式、自定义字体与时间偏移
所有字体大小、垂直位置（`0%`–`100%` 含顶部定位）、透明度、粗体、阴影（默认关闭）、描边、背景框与自定义颜色调整 SHALL 通过 `orvex.subtitleStyle.*`（11 键）持久化，并在 ASS（含选择性样式覆盖）与 SRT 上通过 `orvex_vlc_set_live_subtitle_style` 零重开实时生效；`Documents/SubtitleFonts/` 下的 `.ttf`/`.otf`/`.ttc` 字体与 `@orvex/settings/subtitle-delay/v1`（`[-10, 10]` 秒，步进 `0.1` 秒）MUST 同步支持。

#### Scenario: 导入自定义字体并实时调节样式与延迟
- **WHEN** 用户导入 `.ttf`/`.otf`/`.ttc` 字体并在播放中调节字号、顶部位置或字幕延迟
- **THEN** CoreText 注册去重后的字体立即可选，播放器在不中断播放的情况下刷新 ASS/SRT 字幕渲染与时间偏移
