# Metadata and Work Detail Specification

## Purpose
定义 Orvex 本地保守片名识别、Bangumi 番剧元数据自动/手动匹配、可选 TMDB v3 资料增强与多平台评分聚合（Bangumi / TMDB / IMDb / Trakt / Rotten Tomatoes / Metacritic），以及作品聚合详情页展示规范。

## Requirements

### Requirement: 保守文件名解析与 Bangumi 串行限流匹配
`animeFilename` SHALL 仅在展示与检索阶段保守解析片名、季号、分集号与年份而不改写原始文件名或媒体 UUID；`MetadataController` MUST 以串行限流方式检索 Bangumi API，仅发送整理后的片名而不上传文件路径、书签或视频内容，并将匹配结果与 7 天查询缓存（最多 200 条）隔离持久化在 `@orvex/metadata/anime/v1`，与媒体库重置彻底解耦。

#### Scenario: 人工确认、切换候选与忽略 Bangumi 匹配
- **WHEN** 自动匹配命中候选有误或用户打开 `AnimeMetadataSheet` 搜索修订作品
- **THEN** 用户可切换正确 Bangumi 条目或标记忽略，记录立即生效并在执行清空媒体记录后继续保留

### Requirement: 可选 TMDB v3 资料增强与多源评分聚合
系统 SHALL 在 `@orvex/metadata/providers/v1` 中独立保存用户配置的 TMDB API Key、TMDB API/图片自定义 HTTPS 反代地址以及可选 MDBList / OMDb API Key；配置有效凭据时，`useWorkEnrichment` 与 `tmdbCacheStore` MUST 抓取并按作品缓存（`@orvex/metadata/enrichment/v1`，7 天 TTL / 上限 60 部）TMDB 剧集中文标题、单集简介与剧照、高清 Logo、背景图、分级、演职员，以及通过 `ratingsClient` 聚合 Bangumi、TMDB、IMDb、Trakt、烂番茄（专业与观众）与 Metacritic 评分。

#### Scenario: 未配置凭据优雅降级与反代地址 HTTPS 校验
- **WHEN** 用户未配置 TMDB Key 或在 `MetadataProviderModal` 中输入非 HTTPS 地址
- **THEN** 非法或非 `https://` 地址回退默认官方源，未配置密钥时不发起无效远程请求而保持 Bangumi 与本地元数据正常工作

### Requirement: 作品聚合详情页（WorkDetailPage）
媒体库与首页进入作品详情时，`WorkDetailPage` SHALL 将同一已确认 Bangumi 条目或同目录单集聚合为单部作品，顶部沉浸呈现高清海报/横版背景、作品 Clearlogo/中文标题、地区与分类标签、多平台评分条以及直接「继续播放/从头播放」入口，下方支持在「第 N 季 / Bangumi 分集映射视图」与「本地目录文件视图」之间切换并按分集列表起播。

#### Scenario: 在作品详情页查看分集中文标题并直接续播或选集起播
- **WHEN** 用户进入已匹配 Bangumi 且启用 TMDB 增强的作品详情页
- **THEN** 分集卡片展示对应的本地文件匹配剧照、中文剧集标题与单集简介，点击主按钮从最近断点集数续播或点击任意分集起播
