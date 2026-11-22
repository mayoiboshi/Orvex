# OrvexRN 本地工作区

使用单个主工作目录 `orvex_rn`，通过 Git 分支区分协作流程，不再长期维护多份冗余克隆：

| 分支 | 用途 | 状态 |
| --- | --- | --- |
| `main` | 稳定集成主线 | 含已验收合入的 Orvex Glass V2、目录重扫清理与 P0–P3 阶段成果，与 `origin/main` 同步 |
| `feature/<slug>` | 新功能开发与同分支原型（`prototypes/<slug>/`） | 按需求从 `main` 切出，验收后合回 `main` |
| `bugfix/<slug>` | 缺陷与稳定性修复 | 按需求从 `main` 切出，验收后合回 `main` |
| `chores/<slug>` | 流程、文档、工具链、重构 | 按需求从 `main` 切出，验收后合回 `main` |

- `build/`（含 `VLCKitASSFallback/` 与 `DerivedData/`）及 `local_pods/MobileVLCKit/MobileVLCKit.xcframework/` 均已在 `.gitignore` 中忽略，切换分支不会删除已编好的 MobileVLCKit 产物。
- 不提交下载缓存、Pods、`node_modules`、绝对路径配置、签名材料、安装包、设备回执或私人媒体。产物与空间规则见 [BUILD_ARTIFACTS](BUILD_ARTIFACTS.md)。
- `prototypes/modern-*` 下的补丁与探针用于独立系统画中画候选研究，不代表默认版已启用系统 PiP。
