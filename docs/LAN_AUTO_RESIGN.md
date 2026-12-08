# 局域网 7 天极速自动重签与 Test / Prod 双开指南

本文档面向 **Apple 免费个人开发账号（7 天签名）**，实现：
1. 手机/iPad 同机并存 **正式版 `Orvex`**（`dev.orvex.orvex.rn`）与 **测试版 `OrvexRN Test`**（`dev.orvex.orvex.rn.test`），沙盒与 Keychain 相互独立，日常开发互不影响。
2. 同局域网下通过 **iOS 快捷指令 + Mac `LaunchAgent` 极速纯重签**（仅刷新 7 天 `embedded.mobileprovision` 并 `codesign` 无线覆盖安装，约 10–25 秒，**不重编代码、不卸载、不丢失本地文件夹书签或 Keychain 登录状态**）。

---

## 一、双版本与槽位说明

| 版本 | 显示名 | Bundle ID | 产生时机 |
| --- | --- | --- | --- |
| **正式版** | `Orvex` | `dev.orvex.orvex.rn` | 验收合并回 `main` 后执行 `make install-device-release`（继承原有桌面数据与授权） |
| **测试版** | `OrvexRN Test` | `dev.orvex.orvex.rn.test` | 日常在功能/修复分支执行 `make install-device-fast` |

- Apple 免费账号每台设备最多同时激活 **3 个**自签 App；`Orvex` + `OrvexRN Test` 共占 **2 个槽位**（如之前装过旧名称但不同 ID 的测试应用且满 3 个槽位，需先清理多余 App，**切勿卸载正在使用的 `Orvex`**）。
- **重要红线**：如果哪天过了 7 天打不开，**绝对不要手动卸载重装**（卸载会清空沙盒下载与目录书签）。保持原图标直接跑一次续签覆盖安装即可原地复活且数据全保留。

---

## 二、Mac 端一次性准备

### 1. 开启远程登录（供 iOS 快捷指令免密 SSH）
1. 在 Mac 打开 **系统设置 → 通用 → 共享 → 远程登录（SSH）**，设为开启并允许当前用户访问。
2. 确认局域网主机名：在终端运行 `scutil --get LocalHostName`（假设为 `MyMac`，局域网地址即 `MyMac.local`）。

### 2. 安装 Aqua 会话后台守护代理（解决锁屏下 SSH 钥匙串权限 + 每 6 小时兜底续签）
```bash
# 仅自动续签正式版 Orvex（推荐，默认，节省免费账号每 7 天 10 个 App ID / 签名配额）
./scripts/install-lan-resign-agent.sh --variant prod

# 如需连带 Test 版一起自动续签
./scripts/install-lan-resign-agent.sh --variant both
```

查看状态 / 手动触发：
```bash
./scripts/resign-lan.sh --status
./scripts/resign-lan.sh --variant prod --force   # 立即强制刷新满 7 天
```

---

## 三、iPhone / iPad 快捷指令配置

### 1. 创建个人快捷指令「续签 Orvex」
1. 打开手机 **快捷指令** App，新建快捷指令，命名 **`续签 Orvex`**。
2. 添加操作 **「通过 SSH 运行脚本」**：
   - **主机**：`<你的 Mac 名称>.local`（如 `MyMac.local`）
   - **端口**：`22`
   - **用户**：你的 Mac 用户名（终端 `whoami` 查看）
   - **认证**：选择 **SSH 密钥**（点开复制 iPhone 生成的 Ed25519 公钥，追加到 Mac 的 `~/.ssh/authorized_keys`，保证免密执行）
   - **脚本**（填入以下内容）：
     ```bash
     /Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/resign-lan.sh --via-agent --variant prod
     ```
     > 如果经常想连带续签开发版，可将 `--variant prod` 改为 `--variant both`；想在快捷指令里一键强制重签，末尾追加 `--force`。
3. （可选）添加操作 **「显示通知」**，正文选择上一步返回的 **「Shell 脚本结果」**。

### 2. 添加触发自动化（推荐「每天」/「回家 Wi-Fi」+ 脚本冷却守卫）
脚本内置 **48 小时阈值守卫**（剩余有效期 > 2 天会在 0.1 秒内直接返回 `无需续签`，剩余 ≤ 2 天才真正重签）：
1. 切换到快捷指令 App 底部的 **「自动化」** 标签，点 `+`：
   - **自动化 A**：选择 **「特定时间」** → 每天固定你在家时间（例如 `22:30`）→ 选择 **「立即运行」**（关闭“运行时通知”可无打扰）→ 运行快捷指令 **`续签 Orvex`**。
   - **自动化 B（强烈建议）**：选择 **「无线局域网」** → 连接家里的 Wi-Fi 时 → **「立即运行」** → 运行快捷指令 **`续签 Orvex`**。

> 为什么不要设成“刚好每 7 天跑一次”？因为单次若碰巧不在家或手机久锁屏（CoreDevice 4016），错过就得再等一周；设为**每天/连 Wi-Fi 触发 + 脚本冷却守卫**，实际上还是约 5 天才真正续签 1 次，且有第 5、6、7 天连续自愈容错窗口。
