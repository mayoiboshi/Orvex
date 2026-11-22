# Test33 字幕恢复就绪与子菜单材质

- 状态：待验收；等级 M。
- 独立基线：Test32 `813ce867c381f874e4dcdce4115cf22a8d105361`。
- 2026-11-17 用户报告更新32后再次打开仍没有上次字幕，后续确认路线为：32中smart ON、作品未知、手点同目录字幕正常显示，退出重开消失；追加子菜单更不透明，父菜单保持clear。未访问设备、未读取用户媒体/应用数据。

## 确定缺陷与证据

1. 固定VLCKit `Sources/VLCMediaPlayer.m:165,1351,1361,1618`：`state`仅是最后事件的cachedState，ESAdded/Buffering会覆盖Playing；`isPlaying`才查询真实libvlc。32用state==Playing/Paused阻挡恢复。实际生产方法抽取的Foundation harness复现：parse Done、engine isPlaying YES、cache ESAdded，120次refresh仍pending。修为真实isPlaying或本会话观察到的Paused；结束/停止/释放清掉Paused证据。
2. 32解析超时/失败后progress仅查询status，不发起新parse，自动恢复一直pending。实际方法harness复现，修为每会话最多3次10秒parse、1秒退避、12秒stuck watchdog parseStop。错误始终unknown，不推断无内置。完成回调绑定session/generation/attempt。用户明确重开菜单可重试。
3. 固定libVLC `lib/video.c:371` 的spu setter写变量后排队INPUT_CONTROL_SET_ES，不能把同turn getter称作解码器确认。外置选择改成先setter后返回，再独立延迟turn读取；latest intent/session guards保留。公开VLCKit没有ESSelected回调或既有player指针getter，不使用私有KVC、不扩展依赖。延后读回仍不是渲染/decoder ack。

## 负面证据与仍未知

- 存储helper使用真实Foundation API（无swizzle），隔离CFFIXED_USER_HOME：真实session路径保存→删除session目录→新进程读取→系统路径别名读取→再次导入替换均通过；完整key size/mtime稳定。未复现存储写读/路径别名缺陷。
- 用户具体是手选目录、手动导入还是智能匹配自动结果尚未确认；是否在32重新手选一次亦未知。31没有持久选择可迁移。智能匹配自动结果按既有约定不记忆，无稳定媒体身份仅当次有效。
- 没有声称上述条件就是用户真实设备的事件序列。

## 行为验证

`python3 scripts/test-subtitle-restore-lifecycle.py`提取当前生产方法，不复制算法，实现注入Fake VLC transport/parser +真实Foundation/dispatch event loop。覆盖ESAdded/真实Playing、Paused、late ready、file loader、parse失败→重试→成功、3次上限、watchdog、same-turn不保存、延迟成功一次、Off/换session使回调失效。

旧32红测试与新测试日志保存在独立build调查目录；这是host生命周期行为测试，不是iOS播放器/解码器或真实文件provider测试。没有运行模拟器。

## 独立视觉改动

子菜单初建和实时设置更新均改为iOS26原生`UIGlassEffectStyleRegular`；父菜单仍clear。两者维持32的柔和前景色与glyph shadow、Increase Contrast语义色。系统/应用Reduce Transparency仍opaque，pre26仍system material。未改变alpha、几何、选集/字幕行为；真实视频上的视觉待用户验收。

## 确切路线追加验证与修复

- 实际 `reconcileFolderMedia→attachReferenceAccess` 可产生合法可播放folder grant/path、稳定mediaId但无provider canonicalIdentity；32在此不建立记忆键。此支持路径缺口已复现，不等于证明用户实际provider字段。
- 仅当实际folder授权成功、无fileGrant路径时冻结该次scope；native bridge传递已catalog关联rootUUID/entryUUID。无docID键使用独立namespace：mediaId+root+entry+完整合法relativePath+grantSHA256+现读size/mtime。原canonical v1键保留；身份不符的resolver失败不降级。路径穿越/缺字段/无scope/无revision均拒绝。持久化仅key哈希，不存grant或用户路径。重新授权bookmark变化可能需重新选择；同大小同mtime替换不能保证辨认。
- `bash scripts/test-subtitle-media-identity.sh` 覆盖根、entry、media、grant、path、revision隔离及旧键保持。App组件测试验证实际folderRootId/entryId桥接。
- `python3 scripts/test-subtitle-directory-lifecycle.py`提取生产8个方法，smart ON/无作品trust→手点目录→真实Foundation异步协调copy/持久写→release删除session→new controller恢复；再新进程恢复。canonical和grant-bound无docID均通过。明确替身：VLC/parser、synthetic授权resolver、UI；非真实播放或安全scope验收。
- Paused证据在delegate入口捕获后才async；harness覆盖排队期间cached state变ESAdded。手选已经应用后正常关闭/退回父菜单，先独立读回settle再取消背景任务，Off依旧使旧请求失效。
