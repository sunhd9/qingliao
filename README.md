# 轻聊（QingLiao）

本地优先的 AI 角色扮演沉浸式对话应用（iPhone / iOS 17+，纯本地、无账号）。

- 当前进度：**L0 签名链路与环境自检（v0.1.0）**
- Bundle ID：`com.qingliao.roleplay`（安装后请勿更改，否则数据不延续）
- 显示名：轻聊
- 许可：[MIT License](LICENSE)

## 现状（L0）

- SwiftUI 壳：环境自检首页、设置、关于、诊断页。
- 诊断页：版本 / build / 短 sha、Bundle ID、系统与机型、Keychain 自检结果、数据摘要占位、最近事件；一键复制诊断信息。
- 内存日志环：最近 200 条，自动脱敏（Authorization / Bearer / `sk-` / `api_key=` / URL 查询参数 / JWT 等），不落盘、不含 Key 与对话正文。
- 设计 token 雏形：语义色、角色声音色、字体阶梯、间距/圆角、主次按钮、状态徽标。
- GitHub Actions 出未签名 IPA（动态选择 Xcode 与 iPhone 模拟器，不用硬编码设备名）。

L0 **不包含** API 请求、数据库、故事卡、聊天、预设与记忆；这些从 L1 起按级交付。

**分级（v1.2，2026-12-31 修订）**：L0 签名链路 → **L1 最小可玩闭环**（模型接入 + 内置示例卡 + 8 条预设默认全开可开关可自定义 + 单角色沉浸对话）→ L2 故事卡导入/Prompt 预览 → L3 编辑/版本/用量/备份 → L4 多角色 → L5 记忆 → L6 打磨（v1.0.0）。详见方案 §13。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/qingliao-v1-plan.md](docs/qingliao-v1-plan.md) | 总方案：架构、数据模型、分级计划 L0–L6（v1.2）、验收清单 |
| [docs/DESIGN.md](docs/DESIGN.md) | UI 设计系统与组件规范 |
| [docs/storycard-v1.md](docs/storycard-v1.md) | 故事卡 `storycard/v1` 规范、模板与示例（L1 内置卡原文、L2 导入） |
| [docs/preset-library-v1.md](docs/preset-library-v1.md) | 8 条内置提示词全文与拼装顺序（L1 使用） |
| [docs/handoff/L0.md](docs/handoff/L0.md) | **本次交接**：出包、签名、安装与真机验收清单 |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | 用户可感知变化 |

## 出包（无需 Mac）

1. 把本仓库推送到 GitHub 公开仓库（不要提交任何 Key / 证书 / `.ipa`）。
2. 打开 **Actions → ios-unsigned-ipa → Run workflow**（推送 `main` 也会自动触发）。
3. 等待 `build` 成功，在 run 页面的 **Artifacts** 下载 `QingLiao-0.1.0-build<N>-unsigned-ipa`，解压得到 `QingLiao-0.1.0-build<N>-<shortsha>-unsigned.ipa`。
4. 用全能签导入该 IPA，使用自己的证书签名并安装；**不要修改 Bundle ID**。

工作流细节见 `.github/workflows/ios-unsigned-ipa.yml`，逐步说明与验收项见 `docs/handoff/L0.md`。

## 目录结构

```text
project.yml                     XcodeGen 工程定义（.xcodeproj 不入库）
QingLiao/
├─ App/                         入口、根导航、AppInfo、DeviceEnvironment
├─ DesignSystem/                颜色 token、字体、间距、动效、基础组件
├─ Features/                    Home（环境自检）、Settings、Diagnostics
├─ Infrastructure/
│  ├─ Diagnostics/              LogRing（日志环与脱敏）、DiagnosticsReport
│  └─ Security/                 KeychainStore、KeychainSelfCheck
├─ Resources/                   Assets.xcassets、PrivacyInfo.xcprivacy
└─ Info.plist
QingLiaoTests/                  单元测试（日志脱敏、Keychain 自检、AppInfo、诊断文本）
.github/workflows/              ios-unsigned-ipa.yml
docs/                           方案、设计规范、故事卡与预设规范、handoff
```

## 本地开发（可选，需要 Mac）

```bash
brew install xcodegen
xcodegen generate
open QingLiao.xcodeproj
```

版本号规则：级别 → `0.x.0`（L0 0.1.0、L1 0.2.0 … L5 0.6.0、L6（v1.0.0）= 1.0.0）；修复 → `0.x.y`；`CFBundleVersion` 等于 GitHub Actions run number。
