# 保留播放器路由用原生 hidden 代替透明度

等级M（沿用现有保留页面架构的限定生命周期修复）；状态：待验收。基线Test48 `4dbb70f`。

用户明确拒绝半透明衬底，要求重复进入时是真正原生玻璃，反馈48仅首次为真玻璃。47轨迹六处effect已赋值、祖先可见却像素仍失败，48普通衬底未满足目标。本次撤回48专属floor UIView/属性/调用，保留历史记录及47以前的改动；不采用仿玻璃、私有API或新延时。

共同候选原因是保留播放器整页的opacity0/1。保留原有playerOpen||activePlayerMedia挂载、VLC/session、布局与scroll；JS关闭样式仅zIndex−1，原pointerEvents/a11y保持。仅playerClose宿主使用glassVisible控制原生hidden，先发布已有玻璃代际屏障，再在Fabric更新后落实显隐。隐藏前复位侧滑transform/dim/backdrop并取消当前手势，回收恢复非隐藏，普通作品页宿主不受影响。横屏独立controller及reparent流程不改，不因关闭宿主停止播放。

这是基于证据的新候选，不宣称根因或像素修复已验证。验收需三轮首页同集/迷你展开、暂停/播放、边缘返回取消/完成、快速切换与横屏往返。自动检查仅证明状态与源码合同，不能替代用户真机玻璃观察。本线程不操作设备，不推送，不重编VLC。

## 最终验证

查阅当前RN UIView+ComponentViewProtocol实现：首次updateLayoutMetrics会写hidden。限定播放器宿主在super布局后重申semantic hidden，并保留display:none，非播放器不受影响，不触发新布局/失效循环。

完整Jest 82 suites / 472 tests通过；typecheck通过、lint零错误9旧警告；手势、横屏几何、玻璃策略、Production诊断排除、display89、EOF17通过。通用iOS arm64构建通过，独立复审覆盖host限定、侧滑复位、回收和初始布局边界。真机像素仍待用户验证；未重编VLC，无本线程设备操作。
