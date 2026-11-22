# iPhone 边缘双击与系统百分比反馈

- 等级：M；状态：待验收；阶段：独立 source topic
- 基线：Test33 `1836105a7b3e3be79a980ea39e115403c2025471`；不修改正在制作的 Test34。
- 用户批准：2026-11-17，本地记录（手势）；后续明确要求系统同步百分比及实体音量键反馈，本地记录 批准继续。

## 范围
- iPhone 视频表面两侧 clamp(width × 8%, 32, 56) 双击复用现有 ±10 秒路径，中间仍播放/暂停；iPad不变。
- 保留横滑定位、长按0.5秒临时2×及旧速率恢复、左右竖滑系统亮度/音量。
- 复用原有原生百分比标签作为统一HUD，真实输出读回；重复百分比不重复延长，1.1秒后淡出，旧动画无法隐藏新HUD。
- 只在可见、attached、前台、实际播放且无显式暂停/中断意图时启用公开 outputVolume KVO；不使用 initial 通知；session/generation/观察epoch防过期回调。
- 手势最终异步读回不受原手势抑制窗口丢弃；路由变更抑制单独保留。暂停、隐藏、后台、切集清理；旋转/模式切换、菜单/选集/导航冲突恢复临时速率。
- 本提交不改现有MPVolumeView系统音量写入实现，不改为播放器自身音量，不加第二个音量控件。

## 验证
- `sh scripts/test-gesture-policy.sh`：PASS，宿主C++生产policy行为测试；非iOS编译/模拟器。
- `node node_modules/jest/bin/jest.js --runInBand --watchman=false`：70 suites / 394 tests PASS；既有open-handle退出警告单列。
- `node node_modules/typescript/bin/tsc --noEmit`：PASS。
- `node node_modules/eslint/bin/eslint.js .`：0 errors / 9既有warnings。
- `git diff --check`：PASS。
- 未执行 UIKit编译、模拟器、手机查询、安装、用户媒体播放或签名打包。后续由集成任务编译。

## 必须真机验收
- 边缘阈值、暂停连续定位/时长边界、按钮/进度条/字幕浮层/选集/系统返回优先。
- 2×从非1×恢复，旋转/切集/前后台/中断/暂停/双指点菜单无残留。
- 扬声器及AirPods实体音量键，百分比真实同步、无重复/暂停后HUD，亮度读回和离开恢复。
- Apple未承诺隐藏系统音量HUD，本变更不宣称系统HUD一定消失；模拟器不能验证该点。

## 独立可选提交：现有音量控件层级对齐

- 按后续明确授权，复用同一个 MPVolumeView。仅实际前台播放时，iPhone fullscreen 把它移到当前已显示播放器 controller 的层级，alpha=0.00001；退出时回原host，暂停/后台仍走既有移除。暂停时手势若需该控件，原后端会在原host重新挂载。
- 不新增控件、不改 setter/subview遍历代码、不重设系统音量、不加后台播放或系统HUD抑制API。iPad分支不变。
- 该提交可独立排除用于A/B。设备扬声器/AirPods实体键、OS HUD显示与层级切换尚未验证，不能承诺系统HUD已隐藏。

## Test35 正式隔离集成
- 从精确已签名Test34 `a897e05cb4a18c3d0d678d307f1f7eaf1b402dd6` 集成两个批准topic提交；仅任务索引合并保留双方记录，未覆盖34字幕逻辑。
- 71 suites / 414 tests通过（detectOpenHandles runner exit0）；typecheck通过；lint0错误9条既有警告；宿主gesture policy与字幕生产方法恢复/目录/记忆探针通过。
- 独立源码复审PASS：34字幕关键方法和TS链保持相同；单个非交互MPVolumeView、KVO epoch/session/generation及暂停意图保护保留。
- generic iOS arm64编译/签名及archive身份校验结果保存在 `build/test35-candidate/validation.json`。未访问手机、模拟器或用户媒体；实际手势体验、系统音量HUD表现均待真机验收。
