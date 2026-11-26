# Test37 播放宿主、亮度与居中百分比

- 等级及依据：M，涉及全屏/内联显示宿主共享、亮度捕获恢复与音量视图复用。
- 状态：待验收
- 当前阶段：Acceptance
- 基线：`d7adc6eaf6fcc6537074b5dcd7953341fa7bdc01`（Test36）
- 用户明确反馈左竖滑显示“亮度请使用系统控制”：该字符串只在已分类为左亮度手势、currentDisplayScreen返回nil时出现，非未识别手势或已执行写入失败。
- 原方法只用RN self.window；全屏搬video与controls到presentedVC后可失去该窗口。共享activePlaybackDisplayHost选非退出全屏controller，否则inline self；验证player可见、app/window/host/scene前台。不从全局connectedScenes猜其他窗口。
- iPhone亮度只接受实际宿主scene的main screen；原setter捕获并恢复原亮度，手势复用setter和实际readback百分比。不修改系统设置、外接屏或其他app窗口。iPad旧路径保留。
- iPhone同一个MPVolumeView复用该host准入；frame/alpha/层级与既有音量setter/暂停后台移除/KVO门禁不变，没有音量重置、硬件截获、私有API或常驻抑制兜底。音量系统HUD是否隐藏仍不能保证。
- iPhone百分比与独立播放暂停提示共享center frame helper；1.1s百分比、0.9s播放暂停时长及其他手势不变，iPad仍原top布局。

## 验证与限制
- 73 suites / 422 tests通过；display-host主机提取4个真实生产方法，89断言通过：全屏RN脱窗、inline、退出、后台/隐藏/nilscene/外屏拒绝，readback/clamp/原值捕获恢复及iPad保持。
- 主机probe的UIKit/screen均为Foundation替身，不证明真实物理屏幕亮度变化；用户真机待验收。
- generic iOS编译/签名与最终检查、archive哈希以本地 `build/test37-candidate/validation.json`记录为准。
- 无设备查询、安装、模拟器、用户媒体访问或VLC重编。不是仅改位置候选，也未引入其他未批准音量策略。

- 独立QA补充：暂停状态主动右竖滑可临时挂volumeview供手势写入；终止/取消与通用手势teardown在不允许硬件观察时移除，避免随后暂停实体键被残留控件影响。原setter和值不变。
