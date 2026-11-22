# VIDEO-IMPORT：单文件 MKV 类型筛选修复

- 等级：M；状态：待验收；阶段：Acceptance / 模拟器回归通过。
- 触发：用户确认 MKV 在系统单文件选择器中变灰。授权修复筛选、保留原支持格式与 VLC、明确文案并进行真实模拟器媒体验证；未授权本轮真机安装。
- 根因：单文件 picker 仅允许 UTTypeMovie/UTTypeVideo；部分 MKV 类型没有相应系统 conformance。与 VLC 解码能力无关。
- 最小方案：保留 Movie/Video，追加目录扫描已有七种扩展名对应的 UTType（mp4/mkv/mov/m4v/webm/avi/ts），去重；不放开通用 Data，不换播放引擎、不改存储 schema。
- 选择后保护：在 security scope 内、创建 Imports 目录之前核对普通文件和已知扩展/视频类型，拒绝时释放 scope，独立提示，不发送当前播放 error、不改变当前标题/历史。扩展名不是实际内容验证：伪装文件和 .ts 歧义仍须 VLC 正常报错，不宣称能安全识别所有内容。
- 验收：真实 MKV、大小写扩展、MP4、MOV 从 Files 可选→复制→VLC 动态画面/时间增长；TXT/SRT 不导入且可取消；静态检查及原生构建。生成样本仅放隔离模拟器，用户媒体与真机不动。
- 不覆盖：第三方 Files provider/云端授权、真实音频听感、全部容器/编码矩阵、伪装文件内容探测。进度与命令证据见 docs/verification/STATUS.md 的 VIDEO-IMPORT 条目。

## 验证与下一步

- 类型检查、lint、Jest 28/165 以及原生 Test 构建通过。真实 MKV + 大写 MKV + MP4 + MOV + 非视频/取消共 5 项 UI 测试通过；已查看 MKV 可选及 VLC 实际画面。
- 本轮修复尚未安装真机，等待用户确认后再按指定设备交付；实际用户 MKV/第三方 provider 和声音字幕仍待验收。

## 后续媒体库导入闪退（2026-11-14 夜间）

用户反馈媒体库导入视频及文件夹仍闪退，优先处理。已在隔离 iPad 模拟器复现：文件夹打开/取消成功，随后媒体库视频入口触发 SIGABRT（library-import-before.xcresult）。PrimaryButton 声明无参数回调却转发 RN PressEvent，onOpenPlayer 直接绑定 openPlayer(media?)，事件被当作 ImportedMedia 后访问缺失 name。新增组件测试修复前精确证明事件泄漏；改为无参调用并在两处页面入口显式包裹无参 openPlayer。

文件夹选择后扫描是独立路径，不能把上述修复或取消成功称为其根因已解决。iPad 可读取 crash logs 但未找到 Orvex 记录；iPhone 当时 unavailable / CoreDevice 4016，无设备日志证据。正在隔离模拟器核对本地真实文件夹选择/扫描、MKV播放及两入口取消；远端文件提供者仍须后续实际验证。

夜间最终：新包已在用户授权下覆盖安装 iPad，包含 MKV 筛选及媒体库视频入口修复；iPhone真机不可达未更新。两类导入入口取消回归、iPad本地目录选取扫描播放、两模拟器真实MKV播放及UI证据见 STATUS。文件夹特定闪退仍需用户实际来源复现或日志，不标已解决。
