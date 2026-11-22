# 基于真机轨迹取消竖屏控制祖先淡变

等级S；状态：待验收。基线Test46 `85a991e`。

## 真机证据与修复边界

授权读取的Test46轨迹schema1，共98条。重进generation6，sequence77–80四个原生按钮wanted=true、applied=false、effectNil=true，modelMin=1000但presentationMin=0且animated=true；所谓控制显示完成sequence83–86仍presentationMin=1（0.001），四者仍nil。返回/更多在下一次隐藏前未应用；播放/全屏仅后续晚到应用。

相反，列表搜索/筛选sequence81–82已经applied=true、公共UIGlassEffect、可见性全1。因此对四按钮的alpha淡变阻挡证据更强，不能声称日志证明列表材质未应用。

47只修改iPhone竖屏原生控制容器：保留alpha=1，使用hidden显示/隐藏，不再对玻璃祖先淡变。保留原自动隐藏时长、单击/双击语义、手势、细进度条、可访问性和横屏原有动画。取消旧控制透明度动画以防返回/重进被残留动画影响。不改保留路由的opacity、不改列表材质/位置或播放会话，不新增刷新定时器。

同一白名单诊断保留，build更新47用于对照。根线程安装后用户手动三轮首页退出/重进、暂停/播放及点击、横屏往返；必要时只读同一固定缓存文件。尚未真机验收，不宣称视觉已证实。无本任务设备操作、不推送、不重编VLC。

## Test47最终检查

独立复审补齐直接竖屏→非竖屏内联旋转边界：在原非竖屏淡入前清除遗留hidden，不改变横屏全屏淡变。竖屏显示先同步更新各按钮可见性再刷新材质；中心双击保留hidden语义，细进度条和可访问性同步。

完整Jest 81 suites / 465 tests，exit0；typecheck通过；lint 0错误9条旧警告。glass策略、gesture、横屏几何、display89、EOF17及诊断Production编译排除均通过；修正后generic arm64签名构建通过，最终独立复审GO。未重编VLC、未操作设备。真机控制4表面需要三轮重进验证；列表2已有effect的视觉结论保持未证实，不宣称共同修复。47保留同一隐私范围诊断，event6现在也标记竖屏即时显隐状态稳定，而非仅淡入完成。
