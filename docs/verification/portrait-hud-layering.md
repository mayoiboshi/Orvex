# 竖屏内嵌亮度／音量提示层级

状态：待验收。基线 Test40 `ded08c3`，S级局部修复。用户确认手势实际改变亮度与音量，只是看不见提示。

原因：inline `layoutSubviews` 先调用 `layoutVolumeFeedback` 将标签提到最前，随后又把视频、控制层、底部进度置前，提示被视频覆盖。该路径与 fullscreen 宿主不同。

修复只改变 inline 排序：完成视频/控制层/进度布局后，再定位并置前百分比提示；已有 popover 最后置前，保留弹层优先级。fullscreen 的原调用位置不变。不改竖向手势识别、左右半区、真实亮度/音量setter、硬件音量观察或系统HUD抑制。

针对性 Jest source contracts 2套10项通过，含原双击契约；新增检查确保每次 inline layout 后 HUD 层级高于视频/控件/进度且低于 popover，无 zPosition 旁路。不是 UIKit 真机视觉验证。最终 combined Test42 的全量检查、generic签名构建及产物以其 validation.json 为准。用户设备/媒体未访问，真实提示表现待用户验收。
