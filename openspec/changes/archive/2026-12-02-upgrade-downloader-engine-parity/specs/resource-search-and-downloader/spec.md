# Spec Delta

## ADDED Requirements

### Requirement: 多线程并发分片 HTTP 与动态窃取下载引擎
当服务端支持 `Range` 断点与未压缩内容总长（强制 `Accept-Encoding: identity`）且目标文件不小于阈值时，HTTP 下载引擎 SHALL 将文件拆分为可配置数量（`4~16`）的并发字节区间同时通过 `pwrite` 原地落盘，并在任意分片完成后自动对半切分同任务内剩余最多且大于最小切分阈值的慢分片执行动态窃取（Work-Stealing）；所有分片游标表 MUST 持久化至同级 `.orvexpart` 旁置文件以支持断点恢复与多段 `Relink`。

#### Scenario: 并发分片下载并在尾部自动窃取慢分片区间
- **WHEN** 用户发起一个支持 `Range` 的大视频 HTTP 下载且某一条连接率先完成自己的区间
- **THEN** 引擎将同一任务中尚未完成且剩余字节数足够切分的最长分片对半拆分并启动新并发连接接管后半段
- **AND** 全部分片直接原地 `pwrite` 至最终路径，不产生临时合并拷贝爆发

#### Scenario: HTTP 任务暂停或链接过期后恢复保留全部分片断点进度
- **WHEN** 多分片 HTTP 任务暂停重开或因 403/410 过期后完成 `Relink`
- **THEN** 引擎从 `.orvexpart` 读取剩余未完成分片区间继续并发下载，不覆盖已落盘字节

### Requirement: 原生 M3U8/HLS 并发切片下载、解密与无损组装
系统 SHALL 支持直接导入 `.m3u8` 流媒体地址或经提取器解析出的 HLS 清单，在原生层并发拉取媒体分片并暂存于 `{最终路径}.orvexpart/` 旁置目录，支持主播放列表清晰度自动择优、`#EXT-X-MAP`、`#EXT-X-BYTERANGE` 与 `#EXT-X-KEY`（`NONE` 及 `AES-128-CBC` 解密，明确拒绝 DRM 受保护流）；全部分片就绪后按序流式组装写入 `O_EXCL` 占位文件并清理旁置目录。

#### Scenario: 解析加密 HLS 播放列表并并发拉取组装本地视频
- **WHEN** 用户提交一条含 `#EXT-X-KEY:METHOD=AES-128` 与多段 `.ts` 切片的 `.m3u8` 地址
- **THEN** 原生 HLS 引擎下载并缓存密钥、并发下载并解密全部切片，完成后按序写入受管目录成品文件并触发媒体库增量入库

### Requirement: 无 eval 幂等直链提取与过期自动 Relink 自愈
系统 SHALL 提供无动态脚本执行的幂等直链提取管线（包括网页媒体直链嗅探与 OpenList 签名直链获取）并在下载任务中保存可重跑的 `extractorHint` 与必要请求头（如 `Referer`）；当本地 HTTP 任务因鉴权过期返回 403/410 进入 `expired` 状态且携带 `extractorHint` 时，控制器 MUST 自动调用提取器获取等价新直链并触发 `Relink` 续传。

#### Scenario: 网盘或网页视频直链签名过期后自动提取并续传
- **WHEN** 由 OpenList 或网页提取器创建的 HTTP 下载任务在暂停一段时间后恢复时触发 403/410 过期状态
- **THEN** 控制器自动重新请求对应提取器刷新签名 URL 与请求头，校验总字节长度匹配后调用 `Relink` 从原分片断点继续下载

### Requirement: 远端下载器 RPC 与 OpenList 网盘离线中继
系统 SHALL 通过统一配置存储 `@orvex/download-backends/v1` 支持配置与测试 **aria2 JSON-RPC**、**qBittorrent WebUI** 与 **OpenList** 后端；用户可将探索搜索结果或手动导入链接路由至本机引擎、远端下载器或 OpenList 离线下载，并可在 OpenList 网盘浏览器内浏览远端目录、一键触发本地多线程分片高速拉取入库以及在下载队列统一管控远端任务。

#### Scenario: 将磁力资源推送至远端下载器或 OpenList 离线并统一查看进度
- **WHEN** 用户将当前下载目标切换为已启用的 aria2、qBittorrent 或 OpenList 后端并在探索页发起下载
- **THEN** 任务分别提交至对应远端 RPC 接口或 OpenList 离线任务端点，队列页实时轮询远端进度并支持暂停、恢复与移除

#### Scenario: 从 OpenList 网盘选取视频并以本地多线程高速拉取入库
- **WHEN** 用户在「后端与网盘」面板浏览 OpenList 目录并点击某视频文件的「高速下载到本机」
- **THEN** 系统获取当前签名直链及请求头连同 `extractorHint` 交由本地多分片 HTTP 引擎并发下载，完成后自动进入 Orvex 媒体库播放
