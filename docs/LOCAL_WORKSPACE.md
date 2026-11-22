# OrvexRN 本地工作区

推荐只保留一个工作目录（可命名为 `OrvexRN`），用 Git 分支区分日常测试与开发候选。不需要为每个 Build 建一个常驻源码副本。

| 版本 | 源码标识 | 状态 |
| --- | --- | --- |
| Test 50 | `9310f64`，本地稳定分支 `stable/test50` | 已用于设备测试；不是系统画中画候选。 |
| 画中画候选 | `feature/system-pip-integration`，Build 4 应用代码基线 `085b896` | Build 3 有过真机测试；Build 4 只在 Mac 构建和检查，未装机。详见 [验证状态](verification/STATUS.md)。 |

- `build/support/` 用于可复用的本机依赖、构建输入与本地验证脚本；`build/retained/` 用于需要保留的包、匹配的符号和证据。它们不属于源码提交，远程克隆时也不会带出。
- 不提交下载缓存、Pods、`node_modules`、绝对路径配置、签名材料、安装包、设备回执或私人媒体。产物与空间规则见 [BUILD_ARTIFACTS](BUILD_ARTIFACTS.md)。
- 已退出工作区的旧视觉原型和独立探针不影响应用源码。仍在 `prototypes/modern-*` 下的补丁和用例用于候选引擎构建、回放或回归检查，不等于生产应用已接入。
