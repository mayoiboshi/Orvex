# ASS 缺字回退字体修复

- 等级及依据：L，涉及固定版本 MobileVLCKit 的局部源码补丁与重建，不升级播放器版本。
- 状态：已完成
- 当前阶段：Acceptance（已被 `VLCKit 4.x` `vlckit4-ass-fallback.patch` 继承并随 `main` 合入）
- 工作树/分支/基线：隔离 `Orvex_RN_ass_font_fallback` / `implementation/ass-font-fallback` / `f1e7759158a388616604e9d543b933612bcdea36`（Test 28）。保留原候选、原工作树和安装产物。
- 负责人及并发占用：主实施负责原生入口、依赖构建和签名；协作者仅负责字体/许可、本记录和独立源码契约测试。
- 阻碍：完整自定义 framework 构建、候选验证和真机验收尚未完成。
- 下一步：验证固定源码重建产物与签名候选；仅在用户再次明确报告手机连接后考虑安装，不自动启动或重试。

## 需求与范围

修复用户反馈的 ASS 中文字幕方框：为缺失的请求字体/字形提供本地 Noto CJK 回退，不改写用户字幕、不覆盖可用原字体或内联字体标签，不强制字体样式、位置、描边、字号或编码。不改变字幕 Off/手动选择状态、播放会话、目录权限、缩略图或设置页。

本项没有新增 UI，原型为隔离渲染对比。用户供给的 ASS 仅获准本地诊断；原文件、输出画面、用户媒体不得加入仓库或上传第三方。

## 批准与实施边界

| 关卡 | 状态 | 依据与范围 |
| --- | --- | --- |
| A：问题与验证原型 | 已确认 | 用户消息 `本地记录` 明确批准隔离渲染验证与显式 bundled Noto CJK 回退方案；不代表真机已验收。 |
| B：技术方案与阶段 | 已确认（限阶段） | 同一方案授权固定引擎验证与窄补丁；协调主线程已复核主机探针并准许官方固定源码构建、隔离 staging 准备。正式发布/安装、签名身份变化不在此次 staging 权限内。 |

## 技术设计

- VLCKit `a213fd11`，VLC `6de05adc`；保留官方补丁，仅在 libass 解码器新增可选 `ssa-fallback-family` / `ssa-fallback-file`，默认空值保留原行为。不换 libass provider，不添加样式覆盖。
- libass 0.17.5 会复制默认 family/file，解码器调用后释放临时字符串安全。
- `OrvexConfigureASSFallback(VLCMedia *media)` 在实际播放 media 赋值前读取 bundle `Fonts/NotoSansCJKsc-Regular.otf`，可读才添加 `ssa-fontsdir`、family、file；缺失则保持原行为。不应用于缩略图。
- pinned VLCMedia `addOption` 经 libvlc 以 UNIQUE|TRUSTED 传递 app 自有选项，可由子解码器继承；不放宽 unsafe/safe 策略，不引入新的私有播放器实例。
- `Fonts` 为目录资源，含未修改字体、原 OFL 和版权 NOTICE；本次没有注册全局 UI 字体。
- 字体 16,437,364 字节；SHA256 `2c76254f6fc379fddfce0a7e84fb5385bb135d3e399294f6eeb6680d0365b74b`。OFL 1.1 原文 SHA256 `6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2`。Copyright 2014-2021 Adobe，Noto 为 Google 商标。

## 验证与限制

- 隔离 macOS CoreText 探针：libass0.17.5、FreeType2.14.3、FriBidi1.0.12、HarfBuzz14.2.1。原始供给 ASS 在 1205000/176960 ms、合成 fixture 在1000 ms，baseline 与回退各一份。HarfBuzz14.2.1 重跑的六份 PPM 与先前15.1.0结果逐字节一致。
- baseline 在该 Mac 有 PingFangUI 打开错误，但最终可从系统字体资产渲染，不能声称在这台 Mac 重现方框。注册 Noto + 显式 family/file 后走 Noto、无该错误；合成验证保留可用 Helvetica/Times italic 字形选择。
- 原始 ASS 字节未修改；位置/描边处理保留，但替代字体度量导致字形边界变化，不承诺像素相同。回退适用于缺失字体/字形，不限于汉字。
- 明确请求的 CoreText 字体若被选中却不能由 FreeType 打开，此路径仍可能失败，不声称覆盖此独立边界。
- 主机 FreeType 未启用 zlib，探针未使用压缩字体；这不是 iOS 运行或音视频验收。
- `__tests__/nativeAssFallbackContract.test.js` 仅保护入口顺序、无播放状态写入与资源完整性，不证明设备渲染。
- Not Tested：真机实际画面/声音、用户完整 ASS 各事件、iPad、性能、签名候选安装。完整构建及自动检查由主实施补录后再标待验收。

## 阶段计划

- [x] 隔离引擎渲染，原文件不变，记录 baseline 与回退差异。
- [x] 字体/OFL/版权资产及源码契约测试准备。
- [ ] 官方固定源码可重现 framework，依赖来源/补丁/校验清单。
- [ ] staging 全量测试、iOS 签名构建及独立复核。
- [ ] 用户重新报告手机已连接后，在授权内仅同一原设备安装；用户自行启动验收。

## 本次完成记录

固定framework源码、补丁与已验证archive见 [BUILD.md](BUILD.md)。每媒体初始化helper与Fonts资源已接入隔离候选；可用ASS/inline字体优先，缺失字体/字形使用Noto，不重写文件、不覆盖样式、不选轨。65 suites/344 tests、typecheck通过，lint9条既有warning；已完成签名Test29初次构建及codesign验证。最终提交构建/制品校验记录保存在本地候选目录。未安装，iPhone真实字体/轨道/会话验收均Not Tested。
