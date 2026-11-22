# 同目录字幕推荐与作品范围确认

- 等级：M，已有目录扫描链路的保守匹配修复，独立附加存储。
- 状态：待验收；当前阶段：App/native 接线与隔离自动检查完成，真实 UI / VLC 仍未验收。
- 基线：`f1e7759158a388616604e9d543b933612bcdea36`。
- helper 原树：`Orvex_RN_subtitle_match_trust`；当前全新集成树：`Orvex_RN_subtitle_match_integration`，分支 `implementation/subtitle-match-integration`。
- 集成基线：已复审视觉 chrome `66acbb220298118ab30bd864521848932df90dfa` + helper cherry-picks `6aed06a`、`449feb0`；未修改原树或字体 Test 29。
- 批准：用户 `本地记录` 同意智能匹配修复；协调线程明确限定先交隔离 helper。
- 范围：`0615` 对 `615集…ass` 同集可推荐/手动直接点选；用户明确确认目录属于当前作品后才持久信任。智能开启、完整扫描、无冲突、唯一最高候选且无 manual/off 意图时才允许自动候选。无新增文件权限。

## 已有身份限制

`getConfirmedAnimeSubject` 能提供已有校验后的 `bangumi:<id>`，不是从文件名推测新身份。`buildAnimeLibraryWorks` 的 `local-episodes:` 仅展示分组，不可用作信任。没有有效作品关联时，仅保留推荐/手动，解释需先在媒体库确认作品；不以文件夹名或标题猜测替代。

原生 folder `identityForURL` 使用 volume UUID + document identifier；无法获得时可能退到 `location:<path hash>`。本实现只接受前者并要求与当次 acquire 的 identity 一致。无可靠目录 identity 时同样不开放持久确认。未查询用户媒体或设备来猜测其是否可用。

## helper 与持久化

- `createSubtitleDirectoryTrustScope({media, root, acquiredRootIdentity, records})`：要求当前媒体的 root ID / grant 与现有已授权 root 完全一致，root 与 lease identity 一致，并有当前有效 Bangumi subject。返回 `{rootId, rootIdentity, parent, workId}`，缺少证据返回 undefined。
- parent 来自 `safeSubtitleParent` 的严格路径形式。拒绝 traversal/空分量/编码别名；保留大小写与 Unicode，不合并不同 provider 路径。
- `subtitleDirectoryTrustStore`：独立 `@orvex/subtitle-directory-trust/v1`，未修改 folder/library/metadata schema。首次不存在默认无信任；损坏/未知版本读取 fail closed，写操作报错而非覆盖；明确 clear 可重置该独立 key。没有 backup 回滚，避免恢复已撤销信任。串行 read-modify-write，保存仅四个标识字段，没有 bookmark。
- confirm/revoke/isTrusted 是精确 scope；`revokeSubtitleDirectoryRootTrust(rootId)` 用于移除/替换授权时清理；`clearSubtitleDirectoryTrust` 用于全部撤销。写失败必须显示失败，不得宣称确认/撤销成功。
- `analyzeSubtitleDirectory` 返回已有 rank/reason/autoEligible，加 `recommended`（最高正 rank，可能并列）和受开关/扫描完整性/manual/off 约束的 `autoCandidateId`。recommendation 不等于已选字幕，也不隐式修改智能开关。
- trust 不覆盖明确的片名、季数、集数或已知作品冲突；多语言并列不擅选。精确 basename 既有强匹配继续可用，不要求新增信任。

## 已实施桥接与保留约束

1. App 在现有 lease/当前文件身份验证成功后，使用**当次** root、media、metadata 建 scope，调用 isTrusted，然后 analyze。不要缓存旧作品或 root 信息来造 scope；scoped trust 不是文件权限。
2. `scanComplete` 必须意味着未截断、无列表/条目错误且当次扫描完成。`smartEnabled` 来自当前 native 状态；explicitIntent 由现有 native 会话裁决。native 必须继续独立阻止 manual/off 被自动覆盖。
3. items 保留 `{id,name,rank,reason,recommended}` 到 native。点候选使用原有 `subtitleDirectorySelect` guarded manual 路径，不改 VLC add/register 的隔离防线。
4. 目录确认入口只能在 scope 有效时显示为可用。明确确认的是展示的目录和作品；确认事件必须绑定 session/generation/scan token/完整 scope，并在保存前验证仍为当前范围。开启智能不等于确认目录；关闭智能不删除确认，但阻断 pending auto。
5. 确认/撤销与 root 删除需提升扫描/意图代际、取消 pending 自动应用；异步读取/保存完成后再次核对 session/generation/token。撤销后重新读取不得复活旧缓存结果；不能将已失效 root 的确认写回。
6. root 授权移除/替换清理对应 trust；首次接入已有授权不回填信任。root identity/parent/work 变化必须重新确认；新 work 未映射时不自动继承旧目录确认。
7. 不读取/复用另一个隔离字幕选择记忆功能，不修改普通字幕恢复策略或生产旧 schema。

## 独立 helper 阶段验证（历史）

- focused Jest：2 suites / 17 tests 通过。
- `npm run typecheck`：通过。
- `npm run lint`：0 errors / 9 既有 warnings。
- `npm test -- --runInBand`：65 suites / 353 tests 通过，退出 0；曾提示延迟退出（open handles），`npm test -- --runInBand --detectOpenHandles` 再次 65 suites / 353 tests 通过，退出 0，无诊断出的遗留 handle。
- 独立安全复审：通过；修复 currentWork 与 trustedWork 混同问题，并覆盖未确认目录的异作品 veto / 同作品不构成确认两项回归。
- `git diff --check`：通过。
- iOS 构建、App/native integration、真实触控、实际 ASS / 字幕加载、真机：Not Tested。本提交不构建 VLC、不查询/安装设备、不读取用户媒体/日志。


## 接线实施与中断恢复

- `subtitleDirectoryController.ts` 复用已有 lease acquire/list/release；每次只列视频直接父目录，再查 root/grant/lease identity、视频唯一身份与当前作品。会话、原生代际、可见性、当前资料或新请求变化均使旧结果失效；目录条目错误/截断禁用自动。
- `App.tsx` 接收 native scan/trust/invalidate，保留序号和命令 ack 串行队列，native 一直保留最终 smart/manual/off 检查。同目录身份缺失仍推荐/手动；原 exact-name 路径不强制目录确认。
- native 子浮层展示推荐/原因，点选仍使用原 guarded manual load；确认通过系统 Alert 明示作品与直接目录，只有确认后才发送 action；撤销立即废弃 pending 自动应用。信任 token 与一次自动 load 的 scan token 分离，自动应用后仍能撤销。
- 退出子层、关闭菜单、关闭智能、手动选择、来源变化、切会话取消确认上下文。首次新 generation 没有活跃扫描时，不多发送干扰现有命令的 invalidate。
- 重新授权现有 root 先撤销其 trust；清空媒体记录同时清理所有目录确认，不改变其他设置。移除/替换授权同步通知进行中的 controller 失效，不等待持久写完成才取消。
- 新增独立 `@orvex/subtitle-directory-trust/pending-v1` 未完成确认标识，仅含精确 scope。在加入新确认前持久写 marker；若保存后已过期，移除该 scope。回滚失败保留 marker，后续读/重启先移除该 scope；永不还原旧完整信任快照。marker 损坏/恢复失败时 fail-closed。明确清空移除两 key 并验证。
- **提交边界**：最后一次 `isCurrent` 检查通过、开始删除 marker 时，用户明确确认正式提交。此后关闭面板属于导航，不撤销已经提交的同意；明确“撤销目录确认”仍进入同一串行队列执行。保存/恢复失败不宣称成功。
- 独立安全复审通过，修复首次保存成功但回滚写失败的遗留信任风险；新故障测试涵盖恢复再次失败、marker 损坏与只删除目标 scope。
- 集成自动检查：`npm run typecheck` 通过；`npm run lint` 0 errors / 9 既有 warnings；66 suites / 372 tests 通过、exit 0（既有延迟退出提示）。无签名 generic iOS Simulator 构建通过（命令见下）。
- 仍未进行模拟器交互/截图/VoiceOver 或真机验证；未查询、安装、启动任何手机，未重编译 VLC，未读取用户媒体。该集成树使用 stock 依赖作无签名编译，不包含字体 Test 29 修复。


## 最终接线交接

- 精确撤销不依赖重新获得文件系统权限：先撤销已展示 scope，再扫描；provider 离线时仍可正确报告“已撤销，但目录不可访问”。
- revoke 的 scope/root/all 都先设置运行时 deny，再持久写同一待删除 marker；失败后禁止旧保存记录恢复自动资格，仅明确重新确认且保存成功才解除。revocation epoch 防止先前确认/clear 完成时抹掉较新撤销。
- 如果首次 marker 写入本身失败，无法保证重启后继续保持撤销。UI 明示撤销未保存，本次运行已停用目录信任，需重试；不宣称持久撤销成功。
- 合成回归明确覆盖：同一 grant、同一个直接 parent，作品 A 的确认不传给作品 B；作品 A 下一集只有唯一最高候选才自动，ASS/SRT 并列不自动。没有查询用户实际目录布局。
- 最终构建命令：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -jobs 2 CODE_SIGNING_ALLOWED=NO build`。锁定 stock 依赖在本树独立克隆，`pod install --project-directory=ios --deployment --silent`，Podfile.lock/package-lock.json 未变。
- 验证日志（本树忽略目录）：`build/typecheck.log`、`build/lint.log`、`build/jest.log`、`build/native-compile-final.log`。编译并不代表视觉、点击、VoiceOver 或实际字幕加载通过。
- 尚不合并字体 Test 29，不签名、不查询或安装手机、不推送。后续由协调线程决定组合候选及用户验收安排。
