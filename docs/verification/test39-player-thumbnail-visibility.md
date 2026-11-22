# Test 39 播放列表底部缩略图

状态：待验收。S 级局部缺陷修复，基线 Test 38 `965d55e`。

用户报告竖屏播放页「播放列表」底部部分可见行不加载缩略图，轻微下滑后加载。
源码可复现的原因：播放器与下面保留的标签页共用缩略图 scheduler。交互返回保留源页面时，源页面 rootFrame 减去 tabOccupiedInset，播放器错误继承这个较矮的矩形。原相交算法本已接受部分可见行，不需扩大预加载或改变提取队列。

修复：仅播放器子树增加独立 ThumbnailVisibilityProvider，其既有滚动视口作为该 scope 的 root。源页面的 root/inset、交互返回保持不变。注册/布局触发首次可见性刷新，滚动沿用 120ms 合并机制；无越界预加载。未修改原生缓存、VLC、媒体权限或播放会话。

自动检查：73 suites / 425 tests；TypeScript 通过；ESLint 0 errors / 9 既有 warnings；git diff --check 通过。回归覆盖初始零偏移底部部分可见、仅1px可见、刚好触边/完全屏外不可见、滚动后进入可见区，以及实际 App 中独立 provider/root 接线。保留既有滚动合并/卸载监听测试。独立源码复核无阻碍。

构建/签名/安装的精确结果见本地 build/test39-candidate/validation.json 及安装回执。模拟器、真实视频缩略图解码与真实触摸：Not Tested，由用户自行打开真机验收；测试不是用户体验通过。
