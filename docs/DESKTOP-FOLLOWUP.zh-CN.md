[English](DESKTOP-FOLLOWUP.md) | 中文

# 桌面平台功能跟进

2026-11-29 核对上游 `dsh-v0.2.2-rc.5`。本文记录实现和证据，不表示平台能力已完全对齐。

## 稳定基线与公开包

[rc.2 到 rc.5](https://github.com/deepseek-ai/deepseek-harness/compare/dsh-v0.2.1-rc.2...dsh-v0.2.1-rc.5) 共 19 个提交，desktop 目录只修改包版本。共享客户端改进随 rc.5 升级，不代表具备开发线新增的原生壳能力。

`v0.2.1-rc.5-linux.2` 是第一个由完整补丁系列构建并签名的版本；`v0.2.1-rc.5-linux.1` 早于补丁 0007 到 0011。

## 基线迁移到 dsh-v0.2.2-rc.5

固定基线从 `dsh-v0.2.2-rc.1` 迁到 `dsh-v0.2.2-rc.5`，两者相隔 1587 个上游提交；仅 `apps/desktop` 就改动了 171 个文件，其中 `src/` 与 `scripts/` 下的非合并提交有 77 个。新基线把安装渠道从 `latest` 改名为 `stable`，并把更新 HTTP 执行器移到 `src/updates/electron-updater/` 下，因此补丁 0001 改为同时保留这两处变化，而不是直接替换。

系列以六个补丁（0001 到 0006）重新应用到该基线，产出补丁树 `d7fa60c215aa07bec6a5baf09cd0f248eebe2849`；在固定 tag 上对整套系列执行 `git apply --3way` 可在本地复现该树。

rc.2 到 rc.5 这条线主要是共享代码，另有三处桌面外壳领域需要 Linux 构建保持同步：由 Host 驱动的启动外观（主题改为读 Host 设置而不是本地缓存）、设置文件重载与渠道模型（渠道切换后会立即触发强制更新策略检查），以及打包脚本中的分段发布灰度和官网安装包发布。Linux 移植保留自己的发布源，不采用 macOS/Windows 的发布路径。

新基线已自带原先由三个补丁回移的能力，因此它们被移除：插件操作历史（原 0009）、崩溃恢复菜单与更新视图（原 0007），以及更新呈现的拆分。保留下来的是 Linux 专有工作：移植本体、更新门禁、SCNet 配置动作、设置页拥有的更新与 SCNet 动作、签名发布信任链，以及一处打包修复：新基线把 `lib/operation-report-worker.js` 留在 `app.asar` 内，而原生 Worker 线程需要物理文件，因此补丁 0006 解包它并改写入口路径。

本系列在 2026-11-29 任何发布运行之前的本地证据：完整 `pnpm run typecheck` 五道 gate 全部通过；`vitest run apps/desktop packages/client/ui-settings-general` 通过 2438 项测试，另有 1 项 `prepare-runtime-patches` 失败——它只在主机繁忙时超时，在同一棵树上单独运行可通过；`pnpm --dir apps/desktop run check:package` 解析出 `linux-x64 0.2.2-rc.5`；deb 构建为 `deepseek-harness-0.2.2-rc.5-linux-amd64.deb`，295935468 字节，内含 `dsh-scnet@0.6.18`，SHA256 为 `432ace62135d9892f6fb3569dd4368112c605491f2a5b62c360be2f28d928523`，包含 Linux 依赖集、`tray.png`、解包的 `lib/operation-report-worker.js` 与 `landlock-run`，以及 `dsh://` 桌面项。在该 deb 上，`ci/scnet-release-audit.mjs` 在不传版本号的情况下六项检查全部通过（它现在从包内运行时读取 Bundle 版本，56 个 Bundle 文件与签名描述符一致），`ci/desktop-operation-audit.mjs` 成功运行随包管理器、诊断解析器和物理 Worker，解包后的 Electron 以 Node 模式报告 Electron 44.7.0 与 Node 24.21.0，包内清单声明 `com.deepseek.harness`、渠道 `nightly` 和上游 homepage。下一个 tag 的发布运行是把这些证据变成 release 的关口。

## 已发布系列中实现

| 补丁 | 能力 | 验证 |
| --- | --- | --- |
| 0007 | 中英文可见 DevTools 菜单、原生快捷键/F12，保留 Linux 显示窗口/退出和 SCNet 入口 | 菜单测试覆盖 Linux/macOS/Windows 和中英文 |
| 0007 | 获取崩溃报告，区分保存中/失败/已保存，支持慢写入、可见打开失败和保留路径 | 获取本身不停止任务或重启，有定向恢复测试 |
| 0007 | 主窗口内隔离更新视图、不独立激活原生窗口，适配标题栏/原生边框/全屏，清理输入和生命周期，处理取消与强更视图恢复 | 生命周期/导航定向测试，加 Linux 主进程/键盘/更新/SCNet 集成回归 |
| 0008 | 修复配置 SCNet 的外部 Python ASAR 路径，解包完整 Bundle，保留终端输出并拒绝启动失败 | 源码测试和包审计要求物理文件哈希一致，并由外部 Python 执行帮助命令 |
| 0009 | 关联管理操作事件、校验 Host IPC、跨 Host 重启的有界本地记录，以及隔离的诊断报告 Worker | [Run 41293513453](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41293513453) 完整验证：19 组、475 项测试、类型检查、deb 构建、SCNet 审计和安装后 Xvfb 会话 |
| 0010 | Linux 菜单动作：“检查更新”改用 Git release 包路径并在安装前确认，Linux 显示“管理 dsh 命令” | [Run 41300916542](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41300916542) 完整验证：19 组、478 项测试、类型检查、deb 构建和安装后 Xvfb 会话 |
| 0011 | 发布信任链：特权安装前用 Ed25519 校验 `SHA256SUMS`；`desktop-policy.json` 最低支持版本；Linux 角标与紧急通知；Linux 隐藏前先退出全屏 | [Run 41309525902](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41309525902) 完整验证：19 组、486 项测试、类型检查、deb 构建和安装后 Xvfb 会话 |

补丁 0007 在 [Run 41273560891](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41273560891) 通过八组共 254 项测试、全仓类型检查、构建、deb 审计和安装后的 Xvfb 会话；合并后 main 在 [Run 41274912984](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41274912984) 通过。补丁 0008 随后在 [Run 41278271808](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41278271808) 通过十组共 268 项测试、全仓类型检查、deb 构建、SCNet 物理文件与外部 Python 验收，以及安装后会话。26 页双语文档检查和十一项守卫测试通过 [Run 41278271805](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41278271805)。PR #6 已合并为 `c23d3cb6c849307d6eaaa2640016ec9b26436c8c`。补丁 0009 随后在 [Run 41293513453](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41293513453) 通过 19 组共 475 项测试、全仓类型检查、deb 构建和安装后 Xvfb 会话，并合并为 `c4605797d7cdc3b4bdda31c098210b8e26134ec0`。补丁 0010 随后在 [Run 41300916542](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41300916542) 通过 19 组共 478 项测试、全仓类型检查、deb 构建和安装后 Xvfb 会话，并合并为 `66ce96ebc7601c80b48be6b63b9e2f069c135a36`。补丁 0011 随后在 [Run 41309525902](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41309525902) 通过 19 组共 486 项测试、全仓类型检查、deb 构建和安装后 Xvfb 会话，并合并为 `32a509c`。`v0.2.1-rc.5-linux.2` 由该合并提交在 [Run 41311729795](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41311729795) 发布；下载后的字节能通过 `node ci/verify-release-signature.mjs` 用固定公钥校验。

已发布字节随后在 [Run 41317916316](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41317916316) 通过手动验收套件：签名清单下载与安装会话、从 `v0.2.1-rc.5-linux.1` 升级并启用 AppArmor 的启动、无头 Wayland 冒烟、Debian 13 安装，以及候选升级与 profile 迁移。真实焦点、拖拽、托盘、通知和 HiDPI 仍需要在真实桌面用 `ci/real-desktop-acceptance.sh` 验收。

历史仅保存在本地，最多两个 256 KiB 分段；报告收集最多读取 64 KiB/100 条记录，并在独立基础报告保存后追加最多 64 KiB。原始安装参数、凭据和包管理器输出不进入记录。遗漏计数和完成标记说明不完整情况；没有记录不能证明没有操作。

## 仍需跟进

| 能力 | 依赖和出口条件 |
| --- | --- |
| CUA 安装与授权 | [macOS provider](https://github.com/deepseek-ai/deepseek-harness/tree/ce7073d51254c26cd63b22a60835b8f948deb447/packages/experimental/cua-macos) 使用 macOS API；Linux 需要原生控制/权限实现，以及 X11/Wayland 的允许、拒绝、重试和撤销测试 |
| 新文件动作与拖放 | 开发线 file-actions/file-drag 依赖 rc.5 没有的共享文件动作、拖放和 Host 资源 API，需一起回移 provider、consumer 和生命周期，覆盖可信窗口 IPC 和临时文件清理 |
| 真实桌面验收 | 在实际 X11/Wayland 会话运行 `ci/real-desktop-acceptance.sh`，记录焦点、标题栏拖拽/缩放、托盘、通知、CLI、深链、配置和更新确认 |

后续回移必须保留 Linux PolicyKit 安装和 SCNet 集成回归。macOS Dock/红绿灯、Windows 安装器和 Linux 合成器/keyring API 各自有不同实现；不能用类型检查或复制菜单入口替代平台证据。

## 参考

- [固定基线](../ci/upstream-base-tag)
- [Linux 验证流程](../.github/workflows/linux-desktop-verify.yml)
- [发布流程](../.github/workflows/publish-linux-desktop.yml)
- [Linux 指南](../LINUX-DESKTOP.zh-CN.md)
- [桌面平台能力对齐](DESKTOP-PARITY.zh-CN.md)
- [dsh-superagent 附加组件决策](roadmap/ADR-0002-dsh-superagent-bundle.zh-CN.md)
