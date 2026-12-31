# 轻聊（QingLiao）

本地优先的 AI 角色扮演沉浸式对话应用（iPhone / iOS 17+，纯本地、无账号）。

- 当前进度：**L1 最小可玩闭环（v0.2.0）**
- Bundle ID：`com.qingliao.roleplay`（安装后请勿更改，否则数据不延续）
- 显示名：轻聊
- 许可：[MIT License](LICENSE)

## 现状（L1）

- 故事库首页：2 张内置示例卡（《雾港茶馆》《雨夜旧书店》），只读；点开可看角色、世界书、开场并开始新对话。
- 模型接入：任意 OpenAI-compatible 服务商（`/models` 拉取 + 手动模型 ID）、模型搜索/星标/最近使用、上下文与采样配置、单价与费用估算。
- 单角色沉浸对话：角色台词声音色 / 叙述墨色 / 旁白独立样式；流式输出、停止、重试、重新生成、继续；快捷符号栏；草稿自动保存；上滑收起顶栏与「回到最新」。
- 提示词系统：8 条内置预设默认全开、可开关、可复制为自定义；自定义预设增删改排序 + 宏；稳定区/易变区分区、世界书常驻与关键词命中、按角色隔离秘密、提示词指纹；只读「查看发送内容」。
- 用量：每条回复 token/耗时/估算费用；会话用量简约视图。
- 仍待后续级别：故事卡导入与完整 Prompt 预览（L2）、编辑/撤销/变体切换/备份（L3）、多角色切换（L4）、长对话记忆（L5）。

L0 的签名链路、诊断页、脱敏日志环继续保留；诊断页已接入真实数据库摘要与最近错误。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/qingliao-v1-plan.md](docs/qingliao-v1-plan.md) | 总方案：架构、数据模型、分级计划 L0–L6（v1.2）、验收清单 |
| [docs/DESIGN.md](docs/DESIGN.md) | UI 设计系统与组件规范 |
| [docs/storycard-v1.md](docs/storycard-v1.md) | 故事卡 `storycard/v1` 规范、模板与示例（L1 内置卡原文、L2 导入） |
| [docs/preset-library-v1.md](docs/preset-library-v1.md) | 8 条内置提示词全文与拼装顺序（L1 使用） |
| [docs/handoff/L1.md](docs/handoff/L1.md) | **本次交接**：L1 范围、实测结果、真机手测清单 |
| [docs/handoff/L0.md](docs/handoff/L0.md) | 上一级交接：出包、签名、安装与真机验收清单 |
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
