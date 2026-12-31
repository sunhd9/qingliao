# 轻聊（QingLiao）iOS v1 开发方案

> 版本：v1.2（2026-12-31 分级修订；v1.1 为 2026-12-28 评审并入；v1.0 同日定稿）
> 状态：方案定稿；L0 代码已交付，待首次 CI 出包与真机验收
> 适用：iPhone 17 Pro / iOS 27；最低部署 iOS 17.0；仅 iPhone、竖屏；个人自用、纯本地、无账号。
> 配套文档：
> - `docs/DESIGN.md`：设计系统与组件规范（UI 验收依据）
> - `docs/storycard-v1.md`：故事卡规范、模板、完整示例（L1 内置卡原文、L2 验收夹具）
> - `docs/preset-library-v1.md`：8 条内置提示词全文、拼装顺序与覆盖规则（L1 验收依据）
> - `docs/optimization-notes-v1.md`：优化建议评审稿（**已并入本版**的 O1–O10、F1–F9、C1–C5、R1–R7 与 v1.1 三项；被排除项见 §19.2）

---

## 0. 已确认决策

| 项目 | 决策 |
|---|---|
| 应用名 | 轻聊 |
| Bundle ID | `com.qingliao.roleplay`（自用，不更换） |
| 真机 | iPhone 17 Pro，iOS 27；最低部署 iOS 17.0 |
| 分发 | 公开 GitHub 仓库；GitHub Actions macOS runner 出未签名 IPA；用户用全能签重签安装；签名时不要改 Bundle ID |
| 使用范围 | 仅自用；仅 iPhone；竖屏；纯本地；无账号、无云同步、无遥测 |
| 模型接入 | 仅 OpenAI-compatible 自定义地址；支持多 Provider 配置、`GET /models` 拉取、手动填模型 ID；不单独做 Anthropic/Gemini 原生协议（可用其 OpenAI 兼容端点或聚合服务） |
| 故事卡 | 自定义 `storycard/v1`，单文件 `.md`（YAML frontmatter + Markdown 正文）；内置规范、模板、校验器、示例卡 |
| 多角色 | 一张故事卡包含世界/背景/人物/世界书/开场；一次 API 只演一个角色；用户点选或 `@` 指定发言者；旁白可选；不做 AI 导演、不做角色自动互相接话 |
| 知识隔离 | 场景内公开对话共享；角色 `secret`、私有示例对白只进本人提示词；世界书按 `visible_to` 过滤；旁白只读公开条目 |
| 提示词 | 8 条内置预设默认全开（防全知、不替用户行动、防崩坏、防魅主[讨好+魅惑]、文风质感、常识与逻辑、反八股、去 AI 味）；内置只读可开关；自定义可增删改排序；故事卡可三态覆盖；Prompt 预览 |
| 记忆 | 额外调用 LLM 整理，可单独配置更便宜的“记忆整理模型”；三层记忆（结构化状态 + 滚动前情 + 事实/片段检索）；可见可编辑；v1 不做向量嵌入 |
| 重新编辑 | 只编辑用户消息并重生成；从该消息截断后续；二次确认；编辑前自动快照，可撤销（安全增强，不改变“A”的范围） |
| Token/费用 | 服务商 usage 优先，缺失时本地保守估算并标注“估算”；拆输入/输出/缓存/记忆整理；单价表可编辑；费用为估算；被删除/重生成消息的真实花费仍计入总账 |
| UI | Apple DESIGN.md（仓库 `design-md/apple/DESIGN.md`）为骨架，参考用户截图（dzmm.ai）的信封式排版；本项目 `docs/DESIGN.md` 为最终依据 |
| 备份 | 完整 JSON 备份恢复（不含 API Key）+ 单会话 Markdown 导出；恢复为整库替换，恢复前自动留本地安全副本 |
| 分级 | L0–L6 共 7 级；每级一个可安装 IPA；用户真机验收通过后再进入下一级；修复走 `Lx-fixN`，不夹带下一级功能。**2026-12-31 修订**：L1 = 最小可玩闭环（模型接入 + 内置示例卡 + 8 条预设默认全开可开关可自定义 + 单角色沉浸对话），详见 §13 |
| 评审并入（v1.2，2026-12-31 用户确认） | ① 多角色“一次只演一个、用户点选或 `@` 指定”确认不做自动轮流；② 分级调整：核心体验提前到 L1，总级数 8→7（L0–L6），原 L1/L3/L4 合并为新 L1，原 L2→L3，原 L5→L4，原 L6→L5，原 L7→L6；③ 故事卡只做 `storycard/v1`，不兼容 SillyTavern（ST 导入器/转换器永久不做）；④ 8 条内置预设默认全开、支持自定义预设（同 v1.1 方案） |
| 评审并入（v1.1） | 全部采纳：诊断页与脱敏日志环（O1/O2）、迁移前 DB 副本（O3）、版本可辨识与交接"升级前检查"（O4/O9）、CI 加固与模拟器解耦（O5/O6）、提示词指纹（O7）、CHANGELOG 与预设版本可见（O8）、测试确定性（O10）；小改动 F1–F9（草稿、显式重试、重生成留旧版、沉浸细节、新建会话页、最近删除、消息收藏、导演指令、模型搜索/星标）；成本 C1–C5（稳定前缀分区、usage 校准估算、摘要增量与上限、世界书常驻/命中分离、采样参数）；风险 R1–R7 |
| v1.1 方向（**v1 不实现**） | ① 会话回溯为独立分支（fork）；② 角色知情账本（facts.known_by）；③ 状态栏变量（storycard status_fields）。详见 §19.1 |
| 明确排除（**任何级别不得实现**） | 语音/朗读/TTS、故事卡版本更新与 diff、行动建议（AI 给回复选项）、SillyTavern 卡导入或转换、长图分享、备份增强（单会话导入导出/自动备份/加密/WebDAV）、用量分析图表与预算提醒、故事卡可视化编辑器、自动标题、点赞点踩、A/B 对比、iCloud 同步、跨会话记忆、价格在线同步。详见 §19.2 |

---

## 1. 产品目标与非目标

### 1.1 v1 必须达成

1. 用户添加自己的 OpenAI-compatible API 地址与 Key，拉取/选择模型，稳定流式对话，可随时打断。
2. 导入 `storycard/v1` 故事卡，识别世界书、人物、开场、初始场景；单角色与多角色都能沉浸对话。
3. 角色台词有独立声音色，叙述保持墨色；说话人清晰；一键快捷符号/动作；编辑、重生成、继续、复制顺手。
4. 内置提示词预设能实际改善“全知、替用户行动、崩坏、魅惑、八股、AI 腔、逻辑跳跃”，可开关、可自定义、可预览最终 Prompt。
5. 长对话不失忆：50 轮真机脚本可回忆早期关键事实；300 轮 Mock 模拟下上下文永远不超预算、压缩可触发、编辑可回滚。
6. Token/费用可解释：每条回复、每次会话、每次记忆整理分别可见；实测与估算不混。
7. 数据安全：API Key 只进 Keychain；备份不含 Key；换证书/重装前有备份路径；**删除会话/故事卡/自定义预设进"最近删除"保留 7 天可恢复；每次数据库迁移前自动留副本，迁移失败可回滚并进入修复页**。
8. 日常手感：**草稿不丢**（切会话/退后台/被杀进程后恢复）；失败或中断的回复**保留已生成部分并可显式重试**；**重生成不覆盖旧回复**（可切换历史版本）；**消息可收藏**；长按与滚动交互不误触。
9. 可观测：**诊断页**（版本/build/sha、schema 版本、Keychain 自检、计数、上次备份时间、上次错误）+ **脱敏日志环**（最近 200 条事件，无 Key、无对话正文）可一键复制；每条 AI 消息带 `prompt_fingerprint`，事后可追溯是预设、模型还是参数变了。
10. 成本：稳定前缀区逐字不变以吃前缀缓存；本地 token 估算用服务商真实 usage 校准；摘要只增量整理且有硬上限。

### 1.2 明确不做（v1 非目标）

- 账号体系、登录、云同步、iCloud、跨设备同步、社区/广场、故事卡市场、在线分享链接。
- 图片生成、语音合成/识别/朗读、通话、视频、直播、角色立绘/背景图、TTS、自定义字体。
- 故事卡可视化编辑器；故事卡版本更新/同步与字段 diff；SillyTavern V2/V3 导入器或离线转换器。
- 行动建议（“我该说什么”三选一）、长图/图片分享、自动生成会话标题、消息点赞点踩、提示词 A/B 对比。
- 备份增强：单会话导入/导出、自动定时备份、备份加密、WebDAV/云盘同步；用量分析图表、CSV 导出、月度预算提醒。
- 会话分支并存（fork 为 v1.1 方向，见 §19.1）、角色知情账本、状态栏变量（均为 v1.1 方向，v1 不做）。
- Widget、Live Activity、App Intents/快捷指令、通知推送、后台常驻整理、App Extension、Watch。
- iPad 适配、横屏专门布局、Mac Catalyst、Android/Web。
- SillyTavern V2/V3 角色卡、PNG 角色卡、JSON 角色卡、正则世界书、递归触发、向量检索、跨会话记忆。
- 多分支时间线、AI 导演、角色自动互相接话、群聊私聊并行、AI 自动发消息。
- 内置模型价格在线同步、账单对账、人民币/美元实时汇率换算。
- 内容审核系统、年龄验证、NSFW 过滤；`content_rating` 仅为元数据。
- App Store 上架、TestFlight、内购、推送证书、任何需要付费开发者账号的 Capability。
- 自动重试计费型聊天请求（避免重复扣费）。

---

## 2. 技术基线

- **UI**：SwiftUI；`@Observable` 状态；少量 UIKit 包装（`UITextView` 输入框、分享面板）。不引入第三方 UI 框架。
- **持久化**：SQLite + GRDB.swift（SPM），WAL 模式；显式 migration；所有多表写入用事务。不使用 SwiftData（迁移、事务、FTS 和复杂查询可控性不足）。
- **密钥**：Keychain（`kSecClassGenericPassword`，service = bundle id，account = provider id）；数据库只存 provider id。
- **网络**：`URLSession.bytes` 解析 SSE；无第三方网络库。只实现 OpenAI-compatible Chat Completions。
- **工程生成**：XcodeGen（`project.yml`）；仓库不保存易冲突的 `.xcodeproj`。L0 验证 Xcode 27 下 XcodeGen 可用；不可用则回退提交 `.xcodeproj`。
- **构建**：GitHub Actions `macos-latest` + 最新稳定 Xcode（需为 Xcode 27）；`CODE_SIGNING_ALLOWED=NO` 归档；手工打 `Payload/` 成未签名 IPA。
- **测试**：XCTest；单元测试 + 用 `URLProtocol` 模拟 SSE/错误的集成测试；Golden Prompt 快照；300 轮预算模拟；不依赖真实 API 的 CI。真实 API 走可选的 `workflow_dispatch` live smoke（GitHub Secrets）或用户真机验收。
- **最低系统**：iOS 17.0；使用系统语义字体、原生导航/表单/材质，在 iOS 27 上自动呈现当前系统外观；不写 iOS 27 专属 API，避免把 App 绑死在单一系统版本。
- **依赖策略**：只引入 GRDB.swift、Yams（YAML 解析）；其余自研。任何新依赖必须在本级交接文档说明原因与许可证。SPM 依赖在 `project.yml` 中**精确锁版本**（不要 `from:` 浮动），避免上游更新让旧 tag 无法复现构建。
- **测试确定性（O10）**：所有 prompt/预算/golden 测试注入固定时钟与固定随机源；UUID 与 `next_seq` 生成可注入；测试中不得依赖真实当前时间、系统随机数或网络。
- **诊断与日志（O1/O2）**：`Features/Diagnostics` 诊断页 + `Infrastructure/Diagnostics/LogRing`。日志环只在内存中保留最近 200 条结构体事件（请求开始/结束、HTTP 状态、降级、重试、错误码、耗时、token 数、finish_reason），**绝不写入 Key、Authorization 头、完整 prompt、完整回复正文、用户消息内容**；不落盘、不跨启动保留；可一键复制到剪贴板。
- **数据安全兜底（O3/R1/R2）**：每次 schema 迁移前用 GRDB 备份 API（或 WAL checkpoint 后复制文件）写 `Application Support/db-backups/v{from}-{timestamp}.sqlite`，保留最近 2 份；迁移抛错时恢复该副本并进入"数据修复"页。冷启动 DB 打开失败同样进入修复页（恢复副本 / 导入备份），不允许白屏或崩溃。

### 2.1 仓库结构（目标）

```text
qingliao/
├─ project.yml
├─ README.md
├─ docs/
│  ├─ CHANGELOG.md        // 用户可感知变更（按级/按 fix）
│  ├─ DESIGN.md
│  ├─ qingliao-v1-plan.md
│  ├─ storycard-v1.md
│  ├─ preset-library-v1.md
│  ├─ optimization-notes-v1.md   // 评审稿（已并入 v1.1）
│  └─ handoff/
│     ├─ L0.md ... L6.md
├─ QingLiao/
│  ├─ App/                 // 入口、依赖容器、根导航
│  ├─ DesignSystem/        // 颜色 token、字体、按钮、胶囊、Toast、重试条、变体切换器
│  ├─ Features/
│  │  ├─ Library/          // 故事库、导入预览、故事详情、最近删除
│  │  ├─ Chat/             // 消息列表、故事面板、输入区、快捷栏、草稿、消息收藏
│  │  ├─ Settings/         // API 服务、模型、预设、记忆、数据、关于
│  │  ├─ Usage/            // 用量与费用
│  │  ├─ Diagnostics/      // 诊断页、日志查看/复制、数据修复页（O1–O3）
│  │  └─ PromptPreview/    // Prompt 预览
│  ├─ Domain/
│  │  ├─ StoryCard/        // 模型、解析、校验、示例卡 fixture
│  │  ├─ Prompt/           // PromptBuilder（稳定区/易变区）、PresetLibrary、TokenEstimator、PromptFingerprint
│  │  ├─ Memory/           // MemoryEngine、Summarizer、Retriever、Revision
│  │  ├─ Chat/             // ConversationEngine、TurnService、Snapshot、VariantService
│  │  └─ Usage/            // UsageLedger、CostCalculator、EstimateCalibrator
│  ├─ Infrastructure/
│  │  ├─ LLM/              // OpenAICompatibleClient、SSE、错误映射
│  │  ├─ Database/         // AppDatabase、migrations、migrationBackup、repositories
│  │  ├─ Diagnostics/      // LogRing、DiagnosticsCollector
│  │  ├─ Security/         // KeychainStore
│  │  └─ Backup/           // BackupService、MarkdownExporter
│  ├─ Resources/
│  │  ├─ Assets.xcassets
│  │  ├─ builtin_presets.json
│  │  └─ DemoCards/        // 2 张内置示例卡（L1 只读种子；原文与 storycard-v1.md 一致）
│  └─ Info.plist
├─ QingLiaoTests/
├─ QingLiaoUITests/        // 轻量 UI 冒烟（L3 起）
└─ .github/workflows/ios-unsigned-ipa.yml
```

---

## 3. 模型接入层（OpenAI-compatible）

### 3.1 配置与 URL 规则

- Provider 字段：显示名、Base URL、API Key（可空，Ollama 等本地服务不需要）、`sendStreamOptions` 兼容开关（默认开）。
- **Base URL 按用户输入原样使用**（仅去尾部 `/`），不自动补 `/v1`，避免出现 `/v1/v1`。UI 提示：“请填写到版本路径，例如 `https://api.deepseek.com/v1`”。
- `GET {base}/models`、`POST {base}/chat/completions`。
- 所有 Provider 配置可增删改；删除 Provider 时级联删除其模型配置；已有对话若引用该 Provider/模型，消息保留，继续对话时要求重新选择模型。
- ATS：仅允许 HTTPS；为局域网 Ollama 开启 `NSAllowsLocalNetworking` 并填写 `NSLocalNetworkUsageDescription`。不允许任意公网明文 HTTP；遇到 `http://` 公网地址在保存前拦截并提示。不设置 `NSAllowsArbitraryLoads`。
- **R2 Keychain 读取失败（重签/换证书）**：全能签重签会改变签名团队前缀，旧访问组下的 Keychain 条目可能读不到，表现为"所有 Provider 突然 401"。处理：①绝不把 Key 降级写入 DB/UserDefaults；②Keychain 读取返回失败或空时，Provider 行显示"Key 需重新填写（可能因重新签名导致）"，设置页提供"批量重填 Key"入口（逐个输入，只写成功才清除错误态）；③诊断页的 Keychain 自检区分"读失败/无条目"，并给出该提示。

### 3.2 拉取模型

- 请求 `GET /models`，`Authorization: Bearer <key>`（key 为空则不发）。
- 兼容响应：`{ "data": [ { "id": "...", "context_length": 32768 } ] }` 或根数组；`context_length` 等字段能读就读，读不到不猜。
- 失败时保留上次成功列表，并提供“手动添加模型 ID”。不因为 `/models` 失败阻塞聊天。
- 模型列表 UI 可搜索；选中后才把模型写入 `model_configs`；未选中的模型不落库（或只缓存最近一次列表 JSON，实现自定，不入备份）。
- **F9 选择体验**：`/models` 可能返回几百个 → 列表头部固定"最近使用"（按 `model_configs.last_used_at` 或最近 `usage_events` 取 5 个）+ "星标"过滤（`model_configs.is_favorite`）+ 搜索框（按模型 ID 子串，不区分大小写）；手动添加模型 ID 始终可用且不受搜索影响。星标与最近使用随备份迁移。

### 3.3 聊天请求

最小请求体：

```json
{
  "model": "<model_id>",
  "messages": [{"role": "system", "content": "..."}, {"role": "user", "content": "..."}],
  "stream": true,
  "stream_options": {"include_usage": true},
  "temperature": 0.85,
  "max_tokens": 1024
}
```

- `stream_options` 由 Provider 兼容开关控制。若返回 400 且错误体明确包含 `stream_options` / `include_usage`，且尚未收到任何内容 token：自动去掉该字段重试一次，并把该 Provider 的 `sendStreamOptions` 置为 false（避免死循环）。这是唯一允许的聊天自动重试。
- 若 Provider 不支持/忽略 `temperature` 而返回 400，UI 提供模型级关闭"发送 temperature"的兼容开关；L1 至少要有该开关或明确的错误提示。
- **C5 采样参数**：Provider 级 `send_top_p` / `send_penalties` 兼容开关（默认 true）。请求体按"模型默认 → 会话覆盖"合并后，仅发送非空字段：`temperature`、`top_p`、`presence_penalty`、`frequency_penalty`、`seed`、`max_tokens`。任一可选采样参数触发 400 且错误体点名该参数时：将该 Provider 对应 `send_*` 置 false、去掉该字段重试一次（**在未收到任何内容 token 前**，属参数降级，不是自动重试计费）；仍失败则按普通 400 报错。实现上把"可降级字段"做成显式列表，禁止把未知 400 一律当参数错误处理。
- **R6 上下文超限 400**：错误体命中上下文超限特征（`context_length_exceeded` / `maximum context length` / 中文"超出上下文"等，用关键词表匹配并记录原始错误码）时，错误条提供三个按钮：**"把上下文上限减半并重试"**（改 `model_configs.context_window = max(4096, 原值/2)` 后由用户点击触发重发）、"先整理记忆"（有记忆时）或"切换模型"；除用户明确点击外不自动重发。
- SSE 解析：逐行 `data: ...`；忽略空行/注释；`[DONE]` 结束；`choices[0].delta.content` 追加正文；`delta.reasoning_content` 追加到 `reasoning`；最后一个 `usage` 块（可能 `choices: []`）解析 token；`finish_reason` 记录 `stop|length|content_filter|cancelled|error`。非标准但常见的 `delta.content` 为 null 要安全跳过。
- 取消：Task cancellation 立即停止读取；保存已接收内容（空内容不建 AI 消息）；若服务商未返回 usage，按已收内容估算并标 `estimate`。
- 错误映射：401/403 → 认证；404 → Base URL/模型不存在；400 → 请求参数/上下文超限；429 → 限流/额度；5xx → 服务端；超时/断网 → 网络；取消 → 用户停止。错误消息给“下一步动作”（去设置/换模型/重试），不直接回显 Key。
- 不自动重试聊天请求、不做后台重连、不支持切后台继续流式；回前台检测到 `streaming` 但任务不存在 → 标记 `cancelled`，保留已落库部分。

### 3.4 `reasoning_content`

- 支持推理模型把思考内容与正文分开：`delta.reasoning_content` 存 `messages.reasoning`，正文仍只取 `delta.content`。
- UI：故事面板顶部可折叠“思考过程（不进入后续上下文）”，默认折叠，13pt `inkSecondary`，不参与角色声音色渲染。
- 历史请求绝不回传 `reasoning_content`（避免 DeepSeek 等因回传 reasoning 报错或浪费 token）；它计入本次输出的 usage（以服务商口径为准），也出现在备份中，但不参与记忆整理输入。

### 3.5 模型配置默认值

| 字段 | 默认 | 说明 |
|---|---|---|
| `context_window` | 32768 | 可从 `/models` 预填；用户可改；8K 模型必须手动改小，否则预算错误 |
| `max_output_tokens` | 1024 | 角色扮演通常足够；可调 256–4096 |
| `temperature` | 0.85 | 可关闭发送；记忆整理模型固定 0.2（本地配置，不要求服务商支持） |
| `top_p` | 空（不发） | 0–1；空表示用服务商默认 |
| `presence_penalty` | 空（不发） | -2–2；抑制复读与新话题枯竭 |
| `frequency_penalty` | 空（不发） | -2–2；抑制"八股"高频重复用词 |
| `seed` | 空（不发） | 整数；不强求服务商支持 |
| `sampling_preset` | `balanced` | 档位标签：`steady` 稳定叙事 / `balanced` 均衡 / `loose` 更放飞；仅 UI 快捷填值，落库为具体数值 |
| `estimate_ratio` | 1.0 | 本地估算校准系数（§9）；只在收到真实 usage 后更新，用户不可手改 |
| `is_favorite` | false | 星标模型（F9） |
| `last_used_at` | 空 | 最近使用时间（F9） |
| 单价 | 空 | 输入/输出/缓存命中，每 1M tokens；币种 CNY/USD；空则用量页不显示金额 |
| `send_stream_options` | true | Provider 级；自动降级时写回 false |
| `send_temperature` | true | Provider 级兼容开关；若服务商因 temperature 返回 400，可关闭；不发送时使用服务商默认值 |
| `send_top_p` / `send_penalties` | true | Provider 级兼容开关；降级时写回 false |

采样档位建议数值（仅作为一键填值，用户可再改）：`steady` = temperature 0.7 / top_p 0.9 / penalties 0；`balanced` = temperature 0.85 / top_p 0.95 / presence 0.2 / frequency 0.2；`loose` = temperature 1.0 / top_p 1.0 / presence 0.4 / frequency 0.3。档位、Provider 默认、会话覆盖的优先级：会话覆盖 > 故事卡 `generation` 建议值（§5）> 模型默认；"使用默认"即不写覆盖。

模型单价、上下文上限都是用户可编辑的本地配置；应用不内置任何价格表，避免过期误导。首次选用上下文未知的模型时，在输入区显示一次轻提示“上下文按 32K 估算，可在模型设置中修改”；若服务商返回上下文超限错误，错误条直接给“修改上下文上限/先整理记忆/切换模型”入口。

---

## 4. 数据模型（SQLite / GRDB）

> 所有时间用 UTC ISO8601 或 Unix 秒；主键用 UUID 字符串；所有 JSON 字段为 TEXT。`schema_version` 存 `app_meta`。多表写入必须事务。

### 4.1 表清单

| 表 | 关键字段 | 说明 |
|---|---|---|
| `providers` | `id PK, name, base_url, keychain_account, send_stream_options, send_temperature, send_top_p, send_penalties, created_at, updated_at` | Key 不落库 |
| `model_configs` | `id PK, provider_id FK, model_id, display_name, context_window, max_output_tokens, temperature, top_p, presence_penalty, frequency_penalty, seed, sampling_preset, estimate_ratio, is_favorite, last_used_at, input_price, output_price, cache_price, currency, source, created_at, updated_at` | 用户保存的模型配置；`estimate_ratio` 默认 1.0；可选采样参数为 NULL 表示不发送 |
| `story_cards` | `id PK, spec_version, title, author, raw_markdown, parsed_json, source_file_name, imported_at, updated_at, deleted_at NULL` | `id` 即故事卡 `id`；`parsed_json` 为规范化解析结果；`deleted_at` 非空=最近删除（F6）。schema v1（L1）只有前 7 列（内置卡种子，固定 id，如 `builtin-wugang-teahouse`）；`source_file_name`、`imported_at`、`deleted_at` 由 schema v2（L2 首次真实迁移）加入 |
| `presets` | `id PK, title, content, category, is_builtin, builtin_key, enabled_global, sort_order, created_at, updated_at, deleted_at NULL` | 内置 + 自定义；`deleted_at` 仅对自定义预设生效（F6）；`deleted_at` 由 schema v2（L2）加入 |
| `story_preset_overrides` | `story_card_id, preset_id, state, PK(story_card_id,preset_id)` | `follow|on|off`；随故事卡硬删除 |
| `conversations` | `id PK, story_card_id NULL, story_snapshot_json NULL, title, current_provider_id, current_model_id, cast_json, active_speaker_id, next_seq, generation_override_json NULL, draft_text NULL, draft_updated_at NULL, deleted_at NULL, created_at, updated_at, last_message_at, last_memory_error` | `story_snapshot_json` 开场时冻结；`next_seq` 单调递增、绝不复用；`draft_text` 为未发送草稿（F1）；`generation_override_json` 为会话级采样覆盖（C5，NULL=用模型/卡片默认）；`deleted_at` 非空=最近删除（F6） |
| `messages` | `id PK, conversation_id FK, seq, role, speaker_id, content, reasoning, status, finish_reason, prompt_fingerprint NULL, preset_library_version NULL, bookmarked_at NULL, created_at, updated_at, UNIQUE(conversation_id, seq)` | `seq` 单调递增不复用；`speaker_id` ∈ `user|narrator|char_id`；`status` ∈ `completed|streaming|cancelled`；失败尝试不建消息；`prompt_fingerprint` 仅 assistant 消息写（O7，见 §6）；`bookmarked_at` 非空=已收藏（F7） |
| `message_variants` | `id PK, message_id FK, conversation_id, content, reasoning, finish_reason, model_id, prompt_fingerprint NULL, created_at` | 重生成时旧回复移入此表（F3）；`message_id` 为当前生效的那条消息；随消息/会话硬删除级联；按 `created_at` 升序即版本顺序 |
| `quick_snippets` | `id PK, text, sort_order, is_builtin, created_at` | 导演指令快捷片（F8，L4 起使用；schema v3 加入）；文本 1–60 字 |
| `usage_events` | `id PK, conversation_id NULL, message_id NULL, kind, provider_id, model_id, prompt_tokens, completion_tokens, cached_tokens, total_tokens, usage_source, currency, input_price, output_price, cache_price, cost_total, latency_ms, finish_reason, created_at` | `kind` ∈ `chat|summary`；`provider_id`/`model_id` 为事件快照字符串，不做级联；删除消息/恢复快照**不删除**用量事件；`message_id` 可空/可悬空；删除会话时 `conversation_id`、`message_id` 置 NULL（保留总账） |
| `memory_revisions` | `id PK, conversation_id, as_of_sequence, state_json, recap, recap_tokens, origin_model, edited_by_user, created_at` | 最新一条即当前状态/前情；`as_of_sequence` 表示“recap 覆盖所有当前 seq ≤ as_of 的消息”；初始 revision `as_of_sequence = 0` |
| `memory_facts` | `id PK, conversation_id, text, importance, pinned, origin, source_sequence NULL, created_at, updated_at` | `origin` ∈ `auto|manual`；手动新增 `source_sequence = NULL`；自动提取的 `source_sequence` 为其来源消息 seq |
| `memory_episodes` | `id PK, conversation_id, title, summary, keywords_json, source_start_sequence, source_end_sequence, created_at` | 压缩时每批产出一条；供检索 |
| `snapshots` | `id PK, conversation_id, label, reason, payload_json, created_at` | 仅保留每会话最近 3 个；payload 含 conversation 行、messages、`message_variants`、memory 三表；不含 usage_events（F3/§7.4） |
| `app_meta` | `key PK, value` | `schema_version, preset_library_version, last_backup_at, last_migration_backup_at` 等 |

### 4.2 关键不变量

1. **seq 不复用**：`conversations.next_seq` 每次发消息/编辑都递增；删除消息后不回收 seq。这是记忆 revision 失效正确性的基础。
2. 一个会话内 `seq` 唯一，按 `seq ASC` 即对话顺序；允许有空洞（编辑截断/彻底删除造成）；重生成不产生空洞（见第 8 条）。
3. 任何破坏性编辑（编辑旧用户消息、重生成最后回复、继续生成）必须先按 §7.4 使记忆失效，再写入新内容。
4. `usage_events` 只增不减；恢复快照、删除会话也不删除用量事件。删除会话时把该会话用量事件的 `conversation_id`、`message_id` 置 NULL（外键 `ON DELETE SET NULL`），保留总账；恢复快照时保留当前所有用量事件，不随快照回退。费用统计永远反映真实支出。
5. 初始开场消息 `seq = 1..n`；初始记忆 revision 的 `as_of_sequence = 0`，状态来自 `opening.scene`，`recap = ""`；开场白作为“未压缩历史”参与前几轮。
6. 首次进入聊天页时若无会话，必须先选择开场创建会话；不允许空 cast。
7. 所有多步写入（导入、编辑截断、记忆压缩、恢复快照、备份恢复）使用事务。
8. **变体不改 seq（F3）**：重生成时，旧 AI 消息行（含其 content/reasoning/finish_reason）在同事务内复制到 `message_variants`，再更新该行；`seq` 不变、不新增行；变体不参与提示词历史，只有当前消息参与；删除消息/会话时变体级联硬删除。
9. **最近删除（F6）**：会话、故事卡、自定义预设删除即写 `deleted_at`（软删除）。所有常规查询、统计、选择器一律过滤 `deleted_at IS NULL`；会话进"最近删除"后其消息/记忆不级联删除，恢复即原样回来；"最近删除"页可单条恢复或立即彻底删除；启动时清理 `deleted_at` 超过 7 天的记录，**彻底删除时执行级联硬删除**（并清理对应 snapshots/变体）。备份与快照包含软删除行（带 `deleted_at`）。
10. **迁移前副本（O3）**：任何改变 schema 的迁移必须先成功写出 DB 副本并记录 `last_migration_backup_at`，再执行迁移；迁移失败自动用副本还原并将 schema_version 回退到副本值。无副本不得执行迁移（测试覆盖）。
11. **草稿与用量无关**：`draft_text` 不进入提示词、不进 Prompt 预览、不产生 token/费用；发送成功或编辑提交后清空；备份包含草稿。
12. **指纹只增不改（O7）**：`prompt_fingerprint` / `preset_library_version` 在消息写入时确定，之后不改写；恢复快照按快照内容恢复。

---

## 5. 故事卡引擎

- 规范、模板、校验规则、完整示例见 `docs/storycard-v1.md`。
- 卡片可选 `generation` 块（`temperature/top_p/max_tokens/presence_penalty/frequency_penalty`）作为**建议采样值**（C5）：优先级 会话覆盖 > 卡片建议 > 模型默认；只作为"建议"，用户会话设置可覆盖；Prompt 预览中显示最终取值来源。校验：temperature 0–2、top_p 0–1、penalties -2–2、`max_tokens` 64–8192 整数；越界为 Error，未知键为 Warning。
- v1 **不支持** `status_fields`（状态栏变量，v1.1 方向），解析时遇到按未知字段留在 `extensions` 并给 Warning，不报错、不生效。
- 解析：读取 UTF-8（处理 BOM）→ 拆分 frontmatter/body → Yams 解析 YAML → 规范化为 `StoryCard` Swift 模型 → 校验引用/限制 → 生成错误/警告列表。
- 校验器必须是纯函数，可单元测试；错误带 `path` 与中文说明；导入任何 Error 即整体拒绝。
- 导入入口：文件选择、粘贴 Markdown；预览页显示结构摘要、预估固定 token、错误/警告、前 3 条开场；重复 `id` 时选择替换或作为副本。
- 对话创建时冻结 `story_snapshot_json`：之后替换故事卡不影响旧对话。
- 删除故事卡时若存在会话，确认后把卡片与其会话一并**软删除**进"最近删除"（`deleted_at` 同一时间戳；消息/记忆/快照不删），可从最近删除整组恢复；彻底删除时级联硬删除会话、messages、message_variants、snapshots 与 memory 三表（usage 事件保留策略同 §4.2）。
- 世界书激活、排序、预算、`visible_to`、`position` 严格按 `storycard-v1.md §4` 实现（常驻进稳定区、不占 20% 预算）；Prompt 预览必须显示“常驻 / 命中 / 因预算跳过 / 因 visible_to 不适用”。
- 两张演示卡（L1 作为只读种子进 `story_cards`，L2 导入测试夹具）：
  1. `docs/storycard-v1.md §9` 的《雾港茶馆》（双角色 + 3 条世界书 + 多开场 1 套；L1 先单角色模式验证（只由初始角色回应），L4 验证多角色隔离）。
  2. 一张单角色短篇（例如雨夜书店/旧宅来信，1 角色 + 2 条世界书 + 1 套开场），由实现者原创，不放任何受版权保护的角色。

---

## 6. 提示词系统

完整文本与拼装规则见 `docs/preset-library-v1.md`。实现要点：

- `PromptBuilder.build(conversation, snapshot, speaker, history, memory, query)` 为**纯函数**，返回：
  - `systemPrompt: String`（唯一 system 消息）
  - `messages: [ChatMessage]`（system + 交替 user/assistant）
  - `blocks: [PromptBlock]`（每块的标题、内容、估算 token、来源；供预览）
  - `worldbookHits: [WorldbookHit]`（id、触发词、状态：注入/超预算/不可见）
  - `budget: PromptBudget`（context、outputReserve、usable、estimatedTotal、breakdown）
- 同一函数同时用于真实发送与 Prompt 预览；发送前做“预览逐字等于实际 system 消息”的测试。
- **C1 稳定区 / 易变区分区（v1.1 修订）**：system 内按下列顺序装配，**稳定区必须位于最前且逐轮逐字不变**；任何逐轮变化的内容只能出现在易变区。
  1. 基础契约（固定文本）
  2. 故事与风格（标题/副标题/`style_guide`/`background`/用户身份/本轮篇幅提示）
  3. 当前发言者角色卡（含 secret/relationships/knowledge_rules/example_dialogue）
  4. 其他在场角色（仅 name + role，按 cast 顺序）
  5. **常驻世界书**（`constant: true`，按 `priority DESC, id ASC` 固定排序）
  6. 启用的预设（按 `sort_order ASC`）
  7. —— 以下为**易变区**（每次请求可变）——
  8. 命中的世界书 `position: setting` 条目（按 `priority DESC, insertion 顺序`）
  9. 记忆：`state` → `recap` → 检索 facts/episodes 与 pinned（顺序见 §8.1）
  10. 命中的世界书 `position: director` 条目（紧邻最终指令）
  11. 最终指令（角色版或旁白版）
- **C1 硬规则**：稳定区禁止出现当前时间、日期、消息条数、seq、随机数、`request_id`、unread 状态等每轮都会变的内容；世界书常驻条目不得因为"这轮有没有命中"而改变顺序或增删；历史消息只追加、不回改（编辑/重生成/继续按 §7.4 处理）。这条与 `preset-library-v1.md §2` 的顺序一致（以本节为准，二者必须同步改）。
- **C4 世界书预算分区**：`worldbookBudget` 只用于**命中条目**的装载；常驻条目属于固定内容（与基础契约同级），不参与 20% 预算裁剪，但它的 token 计入固定内容并影响"上下文不足"判断。裁剪时先裁命中条目中 `priority` 最低者，常驻条目最后才在"固定内容本身超 usable"时报上下文不足。
- 唯一 system 消息；历史严格 user/assistant 交替；连续的角色/旁白消息合并为一个 assistant 块并加 `说话人：` 前缀。
- 最终指令按当前发言者选择角色版/旁白版；`{{speaker}}` 替换显示名。
- 若固定内容本身超 usable，直接报“上下文不足”，不截断用户最新消息。
- 宏只用于自定义预设：`{{char}}`、`{{user}}`、`{{story}}`；未知宏保留。
- **L1 起即接入完整内置预设库**（v1.2 修订）：基础契约 + 8 条内置预设（`builtin_presets.json`，默认全开、可开关、可复制为自定义）+ 最终指令一层承担；不存在“先硬规则、后预设”两套并存。世界书在 L1 只做常驻 + 关键词命中 + `visible_to` 过滤，完整规则与预算裁剪在 L2；记忆在 L5 进入易变区。
- **提示词指纹（O7）**：每条 assistant 消息写入 `prompt_fingerprint = SHA256(最终 system 原文 + preset_library_version + model_id + 采样参数规范 JSON + cast + active_speaker_id)`（字段间用 `\n\x1e\n` 分隔，采样参数按固定键序、空字段省略）。相同设置与发言者、未改配置时，连续两轮同一会话的指纹**必须相同**（时间、seq、消息条数不得进指纹）；改预设/换模型/改采样/改卡/改 cast 则必变。指纹只写入 assistant 消息与 `message_variants`，不发给服务商。
- **前缀稳定性测试（必须自动化）**：同一会话、同一发言者、未改任何配置，构造第 N 轮与第 N+1 轮请求，断言两次 system 的稳定区前缀逐字节相等、且易变区起点位置相同；把 `Date()`/随机源替换后结果不变。

---

## 7. 多角色与回合

### 7.1 发言者模型

- `cast_json`：当前在场角色 id 列表；新建会话时取 `opening.scene.present`。
- 会话设置允许调整在场角色（至少 1 个）。从 cast 移除的角色不再可选；重新加入后从当前时间点知道公开场景（共享 recap），但永远拿不到其他角色 secret。
- 初始 `active_speaker_id`：开场消息中最后一个在 cast 内的角色 → 否则 `settings.default_speaker` → 否则 `present[0]`。
- 发言方式：
  - **点选**：输入区上方的发言者胶囊（cast 数量 > 1 时显示）选择角色或“旁白”。
  - **`@` 前缀**：用户消息以 `@别名 ` 或 `@显示名 ` 开头时，若匹配当前 cast 内某角色（按 name/aliases，忽略大小写），该角色为本轮发言者，并将该前缀从存入的用户消息中去除；匹配不到则视为普通文本，使用当前发言者。
  - **1:1**：cast 只有 1 个角色时自动由该角色回应，隐藏发言者行。
- 每个用户回合只产生一条 AI 消息（一个发言者）；不做 AI 导演、不做同轮多角色、不做自动互相接话。用户每轮都掌握“谁来说”和“是否继续”。
- 旁白作为内置 `narrator` 发言者：只输出场景、环境、NPC 可见反应；不替用户决定；不读取角色 secret；不直接揭示未公开秘密。旁白不进入 cast 数量判断（cast 为角色集合）。

### 7.2 每次请求的上下文

- 只取当前发言者角色卡（含 secret、relationships、knowledge_rules、example_dialogue）。
- 其他在场角色仅给 `name` + `role`。
- 世界书按当前发言者做 `visible_to` 过滤；旁白只读 `visible_to == []`。
- 历史包含本场所有公开消息（包括其他角色与旁白），因为它们在场景内公开发生；这正是“场景共享、秘密隔离”的边界。
- 不提供“只和 A 的私聊”与“和 B 的私聊共享同一记忆”；v1 一个会话就是一个连续场景。若要不同对象聊天，新建会话。

### 7.3 为什么要“一次只演一个角色”

- 严格防全知：模型在扮演 A 时根本看不到 B 的秘密，而不是“请忽略 B 的秘密”。
- 口吻稳定：每个角色独立 system 与示例对白，不会串味。
- 可归因：每条消息明确属于一个 speaker，颜色、记忆、重生成都确定。
- 成本：比一次生成多角色台词贵（每轮多一次 system 前缀，但只是单次调用，不是多角色各调用一次）；可通过提示词前缀缓存和世界书预算控制。

### 7.4 编辑、重生成、继续与记忆失效

设被编辑的用户消息原 seq 为 `S`：

1. 校验新文本非空、长度上限（建议 8,000 字符）。
2. 创建 snapshot（payload：conversation 行、当前全部 messages 与其 message_variants、memory 三表全部；保留最近 3 个）。
3. 事务内：
   - 删除 `messages WHERE conversation_id = ? AND seq >= S`。
   - 删除 `memory_revisions WHERE conversation_id = ? AND as_of_sequence >= S`。
   - 删除 `memory_facts WHERE conversation_id = ? AND source_sequence IS NOT NULL AND source_sequence >= S`；手动事实（source NULL）保留，由用户自行判断是否过时。
   - 删除 `memory_episodes WHERE conversation_id = ? AND source_end_sequence >= S`。
   - 插入新用户消息：`seq = next_seq++`，`role=user`；清空错误态。
4. 用新消息 + 当前发言者发请求；回复写入新 `seq = next_seq++`。
5. UI 显示撤销条 8 秒；会话设置保留“恢复编辑前版本”。恢复 snapshot 时：事务内删除该会话当前 messages/message_variants/memory 三表，回填 snapshot 数据，恢复 conversation 的可变字段（next_seq、cast、active_speaker、title、model、采样覆盖），不恢复 usage_events 与草稿；恢复前再确认，并保留当前状态为一个新的 snapshot（可再撤销）或直接覆盖——实现采用“恢复前自动生成一个 `pre-restore` snapshot”，避免二次误操作。
6. **重生成最后一条 AI 消息（seq = A，F3）**：不删除该消息行、不改 seq。同事务内：把旧 `content/reasoning/finish_reason/prompt_fingerprint` 写入 `message_variants(message_id = 该消息, conversation_id, model_id, created_at)`；清空该行内容与 status 为 streaming；删除 `memory_revisions.as_of_sequence >= A`、`source_sequence >= A` 的自动事实、`source_end >= A` 的片段；不删用户消息；新回复写回同一行（同 seq）。旧回复与其新回复的 usage 事件都保留。允许重生成的对象：**最后一条 assistant 消息**（含被中断/被取消但已有内容的）；失败态（无内容）不产生消息，不需要变体。
7. 继续生成最后一条 AI 消息（seq = A）：先生效同样的记忆失效（因为该消息内容将被扩展），保留原消息文本作为 prompt 的一部分，请求“从现有结尾继续，不重复”；把增量追加到原消息 content（不新建消息 seq），usage 记新事件；若中途停止，保存已追加部分。继续不产生变体。
8. 重命名、切换模型、切换发言者、调整 cast 不触发记忆失效；切换模型后下一轮重新计算预算，必要时先同步压缩。
9. 编辑旧消息（第 3 步）删除 `seq >= S` 的消息行时，其 `message_variants` 级联删除；快照 payload 含变体，恢复快照时一并恢复。

### 7.5 草稿、重试、版本切换与导演指令（F1/F2/F3/F8）

- **F1 草稿**：输入框文本 `onChange` 防抖 500ms 写 `conversations.draft_text`（新建会话页的草稿先存内存；会话创建时写入首条草稿可省略）。进入会话恢复草稿与光标到末尾；发送/编辑提交成功时清空；草稿不参与上下文、不产生 token。切会话、退后台（`scenePhase` 变 inactive 立即落库一次）、被杀进程后都能恢复。
- **F2 显式重试与中断保留**：①请求失败且**未收到任何正文**时，不创建 AI 消息；用户消息保留；在消息流末尾显示内联错误条（按 §3.3 错误映射给出按钮：重试 / 去设置 / 换模型 / 上下文减半并重试）。②"重试"是用户显式点击，不算自动重试，会用**同一条用户消息**重新发送（不重复插入用户消息）。③流式中断/取消/断流：已收内容保存为 `cancelled` 消息（若为空则不建）；气泡尾部显示"已中断"小标；错误条提供"重新生成"（按 F3 变体规则）或"继续"。④回前台发现 `streaming` 无对应任务 → 标 `cancelled` 并显示"已中断"。
- **F3 版本切换**：气泡下方有第 `1/3` 版切换器（`message_variants` 按 `created_at` 升序 + 当前消息为最后一版）。切到旧版本时，当前内容与该旧版本**交换**（当前写入 variants、旧版本回到消息行），并同步更新该消息的 `prompt_fingerprint`、`finish_reason`、`model_id` 与 `updated_at`；不新增 seq、不影响历史顺序。切换后若该消息曾被压缩进记忆（`as_of >= A`），按 §7.4 第 6 条先做记忆失效再切换，避免"记忆里留着旧版本剧情"。切版本后显示一次轻提示"已切到第 N 版；后续回复将基于这一版"。
- **F8 导演指令快捷片（L4 起）**：`quick_snippets` 表存内置 3 条 + 用户自定义（≤8 条）；点按把文本插入输入框光标处（不自动发送）。内置："@旁白 推进场景，描写环境与在场者的反应"、"@旁白 时间跳到下一刻，简要交代过渡"、"@旁白 让在场角色各自作出反应"（第三条依赖 L4 的 @ 解析；用户可改）。不新增请求类型、不新增上下文规则——就是替用户打字。

---

## 8. 长对话记忆系统

### 8.1 三层结构

| 层 | 内容 | 是否常驻 | 预算（默认） |
|---|---|---|---|
| L1 故事状态 `state` | 时间、地点、在场角色、关系变化、开放线索、重要公共事实 | 常驻系统块 | ≤ 400 tokens |
| L2 前情 `recap` | 对“已压缩消息”的连续滚动摘要 | 常驻系统块 | ≤ 600 tokens |
| L3 事实/片段 | 原子事实（pinned/自动）与阶段片段；按相关性检索 | 仅命中时注入 | 事实 ≤ 6 条/300 tokens；片段 ≤ 2 条/350 tokens |

- `state + recap + 检索结果` 共享 `memoryBudget = 25% × usable`；超出时优先保留 `state` 和 pinned facts，其次 recap（截断尾部），再裁检索结果。实际用量进入 Prompt 预览与 usage 事件。
- **注入位置（C1）**：记忆全部位于 system 的**易变区**（§6 第 9 位），属于"每轮可能变"的块；`state`、`recap` 逐字取自最新有效 revision（不做每轮改写），检索结果按 §8.5 排序。稳定区（基础契约/故事/角色/常驻世界书/预设）里**不得**出现任何记忆内容。
- **摘要硬上限（C3）**：`recap` ≤ 600 字；`state` 各字段合计 ≤ 400 字（`present` 只存 id）；`new_facts` 每次 ≤ 5 条、每条 ≤ 80 字；`new_episode.summary` ≤ 200 字、`keywords` ≤ 8 个。越界由整理器裁剪并记 warning，不因为超长重试。
- 初始：`state` 来自 `opening.scene`；`recap = ""`；revision `as_of_sequence = 0`。开场白属于未压缩历史，会被纳入第一次压缩。
- 角色秘密不进 state/recap/facts，除非它已经在公开对话中被说出；整理模型只接收公开对话片段，不接收角色卡 `secret`。

### 8.2 上下文预算

设 `C = context_window`，`M = max_output_tokens`，`safety = 512`：

```text
outputReserve = min(M, max(512, floor(C × 0.15)))
usable = C - outputReserve - safety
worldbookBudget = floor(usable × 0.20)
memoryBudget = floor(usable × 0.25)
```

- 发送前用 `TokenEstimator`（中文按 1 token/字、非中文按 4 字符/token 的保守上界，另加每条消息固定开销 4）估算总 prompt；预算判断用**校准值** `estimate × estimate_ratio`（C2，见 §9）。界面展示与 Prompt 预览仍显示原始估算并标注"估算"。
- 若 `estimatedTotal > usable`：先同步触发一次记忆压缩（若还有可压缩的消息）；仍超出则阻止发送，弹出：“上下文仍超出模型上限。请切换更大上下文模型、调高上下文上限、关闭部分预设或世界书，或清理记忆。” 绝不静默丢弃最新用户消息。
- 世界书超预算按 `storycard-v1.md §4` 裁；被裁条目在 Prompt 预览可见。
- 达到 `0.70 × usable` 作为“软触发”阈值：回复完成后在后台（前台异步）尝试压缩，不阻塞当前展示；若失败，只记录 `last_memory_error`，不打断聊天。

### 8.3 压缩算法

触发条件（同时满足）：

1. 自动整理开启（默认开）；
2. 当前未压缩消息（`seq > latestRevision.as_of_sequence`，状态 completed/cancelled）数量 ≥ 8；
3. 用当前历史构建的 prompt 估算 > `0.70 × usable`（或发送前 > usable 强制触发）。

执行步骤：

1. 设未压缩消息数 N，保留最近 `K = N <= 10 ? 4 : 6` 条为原样窗口；取前 `N - K` 条为待压缩块；`cutoff = 待压缩块最后一条的 seq`。若待压缩块按估算超过记忆模型 `usable` 的 60%，只取最前面能放下的若干条（至少 2 条）为本批，`cutoff` 取本批最后一条 → 剩余未压缩消息留到下一轮继续压缩；**不重发更早的原文**，每次只发上一版 `state/recap` + 本批新消息。
2. 以 `previousState`、`previousRecap`、本批消息（按 `说话人：内容` 展开；旁白标注“旁白”）作为输入，调用记忆模型，要求输出 JSON（见 §8.4）。输入不包含任何角色卡 secret，也不包含 reasoning。
3. 解析并校验 JSON（字段类型、present 只能取 cast id 或忽略；§8.1 的硬上限；超长字段截断并记 warning）。失败则用同一模型重试一次，温度 0.2，并在提示中附“只输出合法 JSON，不要代码块”；`finish_reason = length` 也按失败处理（不解析半截 JSON）；仍失败：不写任何记忆表，`last_memory_error` 记录错误，保留原记忆；用户可在记忆面板手动重试。
4. 成功则事务内：
   - 插入 `memory_revisions(as_of_sequence=cutoff, state_json, recap, recap_tokens, origin_model)`（**只插入本批的 revision，不修改旧 revision**）；
   - 插入 0–5 条 `memory_facts`（`origin=auto, source_sequence=本批最后一条消息的 seq`，pinned 按输出但默认 false）；写入前与现有 facts 去重：归一化（去空白/标点、转小写）后完全相同，或 bigram Jaccard ≥ 0.7 的视为重复跳过；已存在 pinned 同义事实不再新增；
   - 插入 1 条 `memory_episodes`（覆盖本批 seq 范围）；
   - 更新 `conversations.last_memory_error = NULL`；
   - 记录一条 `usage_events(kind=summary)`。
5. 压缩完成不删除任何历史消息；只是让后续 context 不再逐条带它们，而由 recap/facts 代表。

记忆模型：

- 设置里可选“跟随对话模型”或指定 Provider + 模型（推荐用同服务商便宜模型）；`max_tokens` 默认 1600（用户可调 800–2400，必须大于输出 JSON 长度），温度 0.2（若服务商不支持则忽略）。
- 记忆调用采用非流式（`stream: false`）以简化 JSON 解析；也允许流式但最终拼接；v1 采用非流式。
- 失败不影响聊天主流程。

### 8.4 整理输出 JSON（严格）

```json
{
  "state": {
    "time": "子夜",
    "location": "归潮茶馆",
    "present": ["chen", "aheng"],
    "facts": ["……"],
    "threads": ["……"],
    "relationships": [
      {"character": "chen", "with": "user", "status": "表面客气，暗中提防"}
    ]
  },
  "recap": "……不超过 600 字的连续前情……",
  "new_facts": [
    {"text": "……", "importance": 1, "pinned": false}
  ],
  "new_episode": {
    "title": "……",
    "summary": "……",
    "keywords": ["……", "……"]
  }
}
```

- `importance` 1–5；`pinned` 默认 false（模型只有在“长期身份/承诺/关键秘密”时才建议 true，仍受预算约束）。
- 长度硬上限（C3，整理提示与本地校验都要写）：`recap` ≤ 600 字；`state.facts` ≤ 8 条、`state.threads` ≤ 6 条，每条 ≤ 60 字；`new_facts` ≤ 5 条、每条 ≤ 80 字；`new_episode.summary` ≤ 200 字、`keywords` ≤ 8 个、`title` ≤ 20 字。
- `recap` 必须是**全量前情**（从故事开始到 cutoff 的连续摘要），不是仅本批增量；系统提示要明确“合并旧前情与本批新内容，去重，按时间顺序，保留因果、承诺、物品、关系变化”。
- 输出必须为 JSON 对象，不要 Markdown 代码块；解析器允许剥离首尾的 JSON 代码围栏作为容错，但提示中要求不要围栏。

### 8.5 检索（无向量）

- 查询文本 = 最新用户消息（当前轮）；无用户消息（例如开场空白）不检索。
- 归一化：中文取连续 2 字 bigram，拉丁取小写单词；去除空白与高频停用 bigram（如“什么”“怎么”“一个”可选）。
- 打分：
  - fact：`2 × bigramOverlap(query, text) / sqrt(len)` + `0.5 × importance` + `0.2 × recency`（recency = 距今天数衰减或“最新 20 条事实内 +0.2”）。
  - episode：`2 × bigramOverlap(query, title + keywords + summary)` + `0.2 × recency`。
- 只取 overlap > 0 的条目；事实最多 6 条、片段最多 2 条，按分数降序填预算；同文本去重；避免与 recap 中已明显重复的句子（可选）。
- **pinned facts 永远优先**（手动或模型置顶），最多 8 条/250 tokens；若超预算按创建时间保留最新 pinned？不，pinned 是用户强意图，应提示“置顶事实过多，已超出记忆预算”，并允许用户取消置顶；实现可先截断最旧的 pinned 并在 Prompt 预览标注 skipped。
- 不命中就不注入，不为“可能相关”硬塞，省 token。

### 8.6 记忆面板与手动编辑

- 展示：当前 state（可编辑字段）、recap（可编辑文本）、facts 列表（pin/unpin、新增、编辑、删除）、episodes（展开、删除）、“立即整理”按钮、上次整理时间/模型/错误。
- 保存 state/recap 的编辑：更新当前最新 revision（`edited_by_user = true`），不改 `as_of_sequence`；若无 revision 则以 `as_of=0` 创建。
- 手动新增 fact：`origin=manual, source_sequence=NULL`，可置顶；不随编辑失效，除非用户删除。
- 手动修改后，下一条消息生效；不回溯改历史。
- 删除当前会话时：进"最近删除"（F6）——消息与 memory 三表**不**级联删除；彻底删除（立即或在最近删除里清理）时才级联删除 memory 三表、变体与 snapshots。

### 8.7 编辑失效与 revision（与 §7.4 联动）

- `as_of_sequence` 是“当前保留消息里 ≤ 该 seq 的所有消息都已被 recap 覆盖”的标记。编辑 seq = S 的用户消息时，删除 `as_of_sequence >= S` 的 revisions、`source_sequence >= S` 的自动 facts、`source_end_sequence >= S` 的 episodes；剩余最新 revision（as_of < S）仍准确。
- 新插入的编辑消息与后续回复使用更大的 `next_seq`，永远 > 旧 revision 的 as_of；后续压缩会在旧 revision 基础上合并新块。
- 快照恢复必须同时恢复 memory 三表与 `next_seq`，否则 revision 会错位。
- 测试必须覆盖：压缩后编辑早期消息 → 旧摘要被清 → 再次压缩 → recap 不包含被删除的旧情节。

### 8.8 失败与降级

- 记忆模型失败不阻塞聊天；`last_memory_error` 在记忆图标/面板显示黄色小点；用户可切换回对话模型或重试。
- 发送前强制压缩失败且仍超限 → 阻止发送并给操作按钮“重试整理 / 切换模型 / 关闭部分预设”。
- 手动把模型上下文设得过小导致固定内容都放不下：在 Prompt 预览与发送前提示“模型上下文设置过小或故事卡过长”，不崩溃。

### 8.9 记忆验收

- **Mock 300 轮**：脚本模拟不同长度、含编辑/重生成/继续；断言：每次请求估算 ≤ usable、触发阈值后产生 revision、cost/用量事件计数正确、编辑后无过期 revision 被使用、所有 seq 单调不复用。
- **真机 50 轮脚本**：用真实模型（推荐 DeepSeek 或用户主用模型）按预置剧本聊 50 轮，中间包含 3 次编辑、1 次重生成；结束后做 8 个探针（早期承诺、人物关系、物品、地点、线索、身份、称呼、未解决事件），至少 7 个回答正确；记忆面板可见并修正。
- 真机脚本与探针清单在 `docs/handoff/L5.md` 提供，不写死在代码里。

---

## 9. Token 与费用

- 所有成功/取消的聊天与摘要调用都写 `usage_events`；若服务商返回 usage：`usage_source = provider`，token 字段用返回值（prompt/completion/total/cached；缓存字段兼容 `prompt_tokens_details.cached_tokens`、`prompt_cache_hit_tokens`、`cache_read_input_tokens`）；否则用估算：`usage_source = estimate`，prompt 用本地估算、completion 用流式累计文本估算。UI 对 estimate 标“估算”（`warning` 文字，非红色）。
- 费用计算（仅当模型配置了价格）：`cost = (prompt - cached)/1e6×input_price + cached/1e6×cache_price(未填则 input_price) + completion/1e6×output_price`。保存事件当时的单价快照，之后改价不追溯历史。汇总按事件币种分别显示，不做汇率换算。
- UI：
  - 每条 AI 消息长按/点击“本轮用量”显示输入/输出/缓存/费用/来源（或统一在用量页按轮列表）。
  - 用量 sheet：会话总览 + 按轮明细 + 记忆整理开销分行；顶部显示“费用为估算，以服务商账单为准”。
  - 设置里可看全部历史累计（简单总览即可，L6 可完善）。
- 不自动重试聊天请求；自动降级的 `stream_options` 重试仅发生在 400 参数错误且未产生内容时，不产生用量事件（若最终成功只记一次）。
- 被删除/重生成/截断的消息，其用量事件保留：总账是真实花费，不随消息删除而消失。
- **C2 估算校准（estimate_ratio）**：每个模型维护 `model_configs.estimate_ratio`（默认 1.0）。每次聊天/摘要拿到**真实 usage** 后，记 `r = prompt_tokens / 本地估算(请求 messages)`；仅在 `prompt_tokens ≥ 200` 且 `0.3 ≤ r ≤ 3.0` 时更新：`ratio = clamp(0.8 × ratio + 0.2 × r, 0.5, 2.0)`（一阶指数滑动，避免单次异常拉爆）。预算（§8.2 的 usable 判断、发送前是否压缩）使用 `估算 × ratio`；界面展示的 token 数仍为原始估算并标"估算"，不显示校准后的数字，避免两个数字互相矛盾。`usage_source = provider` 时展示真实值，不参与校准以外的任何换算。
- **不做**（明确排除）：用量图表/CSV 导出/月度预算提醒（§19.2）。用量页保持"会话总览 + 按轮明细 + 记忆整理分行 + 全部历史累计"四块，不加新页。

---

## 10. UI / UX 实现

以 `docs/DESIGN.md` 为唯一设计依据，主要页面与交互：

1. **故事库**：空状态/列表、导入菜单（文件/粘贴/规范/示例）、卡片进入详情、最近删除入口。
2. **导入预览**：摘要、错误/警告、固定 token 估算、重复 ID 处理。
3. **故事详情**：角色、开场、世界书只读、预设覆盖入口、开始新对话（F5：多开场先选 + 用户身份/称呼确认 + 本次模型 + 是否继承卡片预设覆盖）、历史会话（按卡分组）。
4. **聊天页**：导航、模型胶囊 + 工具胶囊、消息列表（含变体切换器、收藏标记、已中断标记）、用户气泡、故事面板、旁白、流式、操作行、发言者行（多角色）、输入区与草稿恢复、快捷栏与导演指令片（L4）、撤销条、错误内联条（F2）、最近删除/恢复提示。
5. **模型选择 / Provider 编辑**：搜索、最近使用、星标、拉取、手动模型、测试连接、批量重填 Key（R2）、采样参数高级区（C5）。
6. **设置**：API、预设、记忆、外观、数据、关于、诊断（O1）。
7. **用量 sheet**、**记忆面板**、**Prompt 预览**、**故事卡规范页**（展示精简规范 + 复制模板 + 示例）、**最近删除**（F6）。
8. **编辑 sheet / 会话设置 sheet**（含会话级采样覆盖、草稿? 不，草稿在输入区）。
9. **诊断页**：版本/build/sha、iOS、Bundle ID、schema 版本、Keychain 自检、DB 大小、计数、上次备份时间、上次错误、最近事件日志（脱敏）；"复制诊断信息"；`L0` 即为空壳可复制。
10. **数据修复页**：DB 打开失败/迁移失败时自动进入；显示失败原因、可用副本（时间/schema）、"恢复副本"、"从备份文件恢复"；不显示崩溃白屏。

关键交互验收：

- 发送后用户气泡立刻出现；首 token 到达后故事面板出现；停止按钮生效且保存部分；重新生成/继续/复制不误触。
- 快捷符号插到光标处，不丢键盘；有选区时替换选区；`OOC` 插到冒号后；`旁白` 切发言者；`继续` 触发继续。
- 编辑旧用户消息：确认 → 快照 → 重生成 → 撤销条 → 恢复快照后消息、记忆、next_seq 全部回退，usage 不回退。
- 多角色：切换发言者颜色和名字变化；`@` 前缀生效；旁白样式正确。
- 深色模式、Dynamic Type（至少到 accessibility1）、VoiceOver 标签、Reduce Motion 达标。
- 无阴影/无渐变/无 `.medium` 字重/业务层无硬编码 hex（自动检查脚本或 grep 验收）。
- **F1 草稿**：输入一半切到别的会话再回来，文本与光标都在；退后台被杀进程后重启仍在；发送后清空。
- **F2 重试**：错误 Key 失败后输入区上方出现错误条，点"重试"用同一条用户消息重发（不重复气泡）；断流/停止后消息带"已中断"标，可"重新生成"或"继续"。
- **F3 变体**：重生成后气泡出现 `2/2` 切换器；切回第 1 版显示旧内容与旧指纹；再切回第 2 版无丢失；历史顺序与 seq 不变。
- **F4 沉浸**：列表向上滚动时顶栏与工具胶囊收起，轻点或回顶恢复；发送后键盘不收起；上滑后出现"回到最新"浮标，点按滚到底。
- **F7 收藏**：长按收藏；会话内可筛"仅收藏"；Markdown 导出可选"仅收藏"。
- **O1 诊断**：诊断页可复制出含版本、schema、Keychain、计数、上次备份时间的文本；脱敏检查：人为制造一次 401 后日志只出现状态码与耗时，不出现 Key 或消息正文。

---

## 11. 备份、恢复与导出

### 11.1 备份 JSON

```json
{
  "format": "qingliao.backup",
  "version": 1,
  "exported_at": "2026-12-28T12:00:00Z",
  "app_version": "1.0.0 (100)",
  "schema_version": 4,
  "data": {
    "providers": [],
    "model_configs": [],
    "story_cards": [],
    "presets": [],
    "story_preset_overrides": [],
    "conversations": [],
    "messages": [],
    "message_variants": [],
    "quick_snippets": [],
    "usage_events": [],
    "memory_revisions": [],
    "memory_facts": [],
    "memory_episodes": [],
    "snapshots": [],
    "settings": {}
  }
}
```

- 上例是 v1.0.0 最终形态；L3 只导出当时已有的表，之后每级增加表时升级 `version` 并写 migration/兼容说明。导入只接受当前版本可识别的备份；旧版本备份按实现时提供的升级器处理，不做跨大版本猜测。
- **不包含 API Key**；`providers` 中只保留 provider 配置。导入后对应 Provider 标记“需要填写 API Key”，直到用户补填。
- 备份文件通过系统分享/存到“文件”导出，文件名 `QingLiao-Backup-YYYYMMDD-HHmm.json`。
- 导入：选择文件 → 校验 format/version/schema → 显示计数摘要 → 确认“将覆盖本机全部轻聊数据”。恢复前把当前数据自动写一份到 App 沙盒 `Documents/SafetyBackups/pre-restore-*.json` 并告知路径（可在设置里再次导出）。然后单事务替换全部表；重建内置预设（保留备份中的全局开关）；不恢复 Keychain。
- v1 不做合并导入；不做加密备份（明文 JSON，UI 在导出前提示妥善保管）。备份文件大小上限 100MB，超出提示；解析失败不改动现有数据。
- 备份必须覆盖：故事卡、所有会话/消息/变体/收藏、草稿、记忆三表、快照、自定义预设（含已软删除行与其 `deleted_at`）、故事卡覆盖、导演指令片、用量事件、Provider/模型配置（含星标/最近使用/估算系数与采样参数）、设置（含 `last_backup_at`）。L3 的备份版本随表增加升级（backup version 与 schema_version 独立，但导入需校验兼容）。**备份包含"最近删除"里的软删除行**，导入后仍可在最近删除里恢复或清理。
- 备份成功导出后写 `app_meta.last_backup_at`（O1 诊断页显示"上次备份时间"）；恢复前自动安全副本同样更新该时间。**不包含** `db-backups/` 与 `SafetyBackups/` 本体。

### 11.2 单会话 Markdown 导出

- 标题、故事名、模型名、时间范围；按顺序输出 `**角色名**：内容` / 用户消息 / 旁白；不含 reasoning（可选项后置）与 API Key。
- 导出选项（F7）：`全部消息` / `仅收藏消息`；仅收藏时在标题下标注"收藏摘录"。
- 通过系统分享 sheet 导出/复制。

### 11.3 故事卡导出与清空数据

- 从故事详情分享原始 Markdown（`raw_markdown`）。
- 设置中的“清空全部数据”：二次确认后删除数据库全部表内容（含最近删除与草稿）、Keychain 中所有 Provider Key、本地安全备份 `SafetyBackups/`、迁移副本 `db-backups/` 与快照；不删除 GitHub 仓库/构建产物/系统文件 App 本体。清空前提示先导出备份。
- 故事卡导出仍为原始 Markdown（`raw_markdown`）；不做故事卡版本更新/diff（§19.2）。

---

## 12. GitHub Actions 与出包

### 12.1 工作流（L0 初版；L1 起逐步加测试）

```yaml
name: ios-unsigned-ipa
on:
  workflow_dispatch:
  push:
    branches: [main]
    tags: ['v*']
permissions:
  contents: read            # 公开仓库：最小权限；不使用 pull_request_target
concurrency:
  group: ios-${{ github.ref }}
  cancel-in-progress: true
env:
  # 以下两项在 L0 探测后固定写死（runner 镜像 + Xcode 路径），见本节说明
  XCODE_PATH: ""            # L0 实测：留空=自动选已安装的最新 Xcode（优先 27.x）；首次运行后固定为实际路径
  APP_VERSION: "0.1.0"
jobs:
  build:
    runs-on: macos-latest
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@v4
      - name: Select Xcode (must be 27.x; log exact version)
        run: |
          ls /Applications | grep '^Xcode' || true
          if [ -d "$XCODE_PATH" ]; then sudo xcode-select -s "$XCODE_PATH"; fi
          xcodebuild -version
          swift --version
      - name: Install XcodeGen
        run: brew install xcodegen
      - name: Generate Xcode project
        run: xcodegen generate
      - name: Cache SwiftPM
        uses: actions/cache@v4
        with:
          path: ~/Library/Caches/org.swift.swiftpm
          key: spm-${{ runner.os }}-${{ hashFiles('project.yml', '**/Package.resolved') }}
      - name: Resolve pinned packages
        run: xcodebuild -resolvePackageDependencies -project QingLiao.xcodeproj -scheme QingLiao
      - name: Pick an available iPhone simulator (no hardcoded device name)
        id: sim
        run: |
          DEST=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];n=[x['name'] for v in d.values() for x in v if x['name'].startswith('iPhone')];print(('platform=iOS Simulator,name=%s,OS=latest'%sorted(n)[0]) if n else 'generic/platform=iOS Simulator')")
          echo "dest=$DEST" >> "$GITHUB_OUTPUT"
          echo "using destination: $DEST"
      - name: Run unit tests
        run: |
          set -o pipefail
          xcodebuild test -project QingLiao.xcodeproj -scheme QingLiao \
            -destination "${{ steps.sim.outputs.dest }}" \
            -resultBundlePath "$RUNNER_TEMP/Test.xcresult" \
            CODE_SIGNING_ALLOWED=NO | tee "$RUNNER_TEMP/test.log"
      - name: Upload test results (always)
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-xcresult-build${{ github.run_number }}
          path: ${{ runner.temp }}/Test.xcresult
          if-no-files-found: ignore
          retention-days: 14
      - name: Archive unsigned app
        run: |
          xcodebuild archive \
            -project QingLiao.xcodeproj -scheme QingLiao \
            -configuration Release -destination 'generic/platform=iOS' \
            -archivePath "$RUNNER_TEMP/QingLiao.xcarchive" \
            CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
      - name: Package unsigned IPA (versioned file name)
        run: |
          SHORT_SHA="${GITHUB_SHA::7}"
          IPA="QingLiao-${APP_VERSION}-build${GITHUB_RUN_NUMBER}-${SHORT_SHA}-unsigned.ipa"
          APP="$RUNNER_TEMP/QingLiao.xcarchive/Products/Applications/QingLiao.app"
          test -d "$APP"
          rm -rf "$RUNNER_TEMP/Payload" && mkdir -p "$RUNNER_TEMP/Payload"
          cp -R "$APP" "$RUNNER_TEMP/Payload/"
          cd "$RUNNER_TEMP"
          zip -qry "$IPA" Payload
          echo "IPA_NAME=$IPA" >> "$GITHUB_ENV"
          ls -lh "$IPA"
      - uses: actions/upload-artifact@v4
        with:
          name: QingLiao-${{ env.APP_VERSION }}-build${{ github.run_number }}-unsigned-ipa
          path: ${{ runner.temp }}/${{ env.IPA_NAME }}
          if-no-files-found: error
          retention-days: 30
```

- **O5 说明**：`permissions: contents: read`；不使用 `pull_request_target`；不用 `secrets` 于 `push`/`pull_request` 触发（live smoke 只在 `workflow_dispatch` 的单独 workflow 里，并使用 Environment 保护）；SPM 版本在 `project.yml` 中 `exact` 锁定，提交 `Package.resolved`；`xcresult` 无论成败都上传（失败可下载定位，不靠翻日志）；**UI 冒烟测试拆成独立 workflow `ios-ui-smoke.yml`（`workflow_dispatch` + 可选 nightly），不阻塞每级出包**。
- **O6 说明**：不硬编码 `name=iPhone 17 Pro`；测试目标用上面"Pick an available iPhone simulator"动态选择（按 UDID 指定）。找不到 iPhone 模拟器时直接报错终止——`xcodebuild test` 需要具体模拟器，无法使用 `generic/platform=iOS Simulator`。L0 首次运行把实际 Xcode 路径、runner 镜像、模拟器名回填进 `docs/handoff/L0.md` 并固定 `XCODE_PATH`（实际工作流见 `.github/workflows/ios-unsigned-ipa.yml`，以该文件为准）。
- **O4 说明**：`CFBundleVersion` = GitHub run number（单调递增，CI 通过 `agvtool` 或 `INFOPLIST_KEY_CFBundleVersion` 注入）；`CFBundleShortVersionString` 随级递增；IPA 文件名与 artifact 名带版本、build 号、短 sha；App 内"关于/诊断页"显示同一组值（`GITHUB_SHA` 短 sha 通过编译设置写入）。
- **O1/O2 说明**：诊断页与日志环从 L0 起就在包里，每级只增加字段，不另起新入口（设置 → 诊断）。
- L0 需先检查 runner 上的 `xcodebuild -version` 与可用模拟器；若 `macos-latest` 不是 Xcode 27，改用 `maxim-lobanov/setup-xcode` 指定实际可用版本（并固定 `XCODE_PATH`）。**将确认后的 Xcode 版本与 runner 镜像写进 workflow 注释，尽量固定。**
- 不用 `xcpretty`（非预装）；测试日志由 xcodebuild 直接输出。
- 归档后可用 `xcrun simctl` 跑 UI 冒烟与截图（L3 起可选，不阻塞出包）；截图作为 artifact 附上，便于不安装先看 UI。
- 可选 live smoke：单独 job，仅 `workflow_dispatch` 且仓库配置了 `LLM_TEST_BASE_URL` / `LLM_TEST_API_KEY` / `LLM_TEST_MODEL` 时运行；不打印 Key/完整响应正文；失败不阻塞主构建。L1 可后置。
- 产物命名与版本：`CFBundleShortVersionString` 随级递增（L0 0.1.0，L1 0.2.0，L2 0.3.0，L3 0.4.0，L4 0.5.0，L5 0.6.0，L6 1.0.0）；`CFBundleVersion` = GitHub run number（CI 注入，单调递增、不复用）；分支/标签 `v0.x.0`、修复 `v0.x.y`；artifact 与 IPA 文件名都必须带版本与 build 号（O4）。
- `docs/CHANGELOG.md`（O8）：每级/每次修复合并时追加"用户可感知变化"；不写内部重构细节。
- 仓库公开：不提交任何真实 API Key、.p8、证书、描述文件；`.gitignore` 排除 `*.ipa`、`*.xcarchive`、DerivedData、密钥文件、本地环境文件。
- 无签名、无 Entitlements、无 Capabilities、无 App Groups、无 Push、无 Keychain Sharing；Keychain 用默认 access group。Info.plist：`CFBundleDisplayName=轻聊`，`UISupportedInterfaceOrientations` 仅竖屏，`TARGETED_DEVICE_FAMILY=1`，`NSAllowsLocalNetworking=true`，`NSLocalNetworkUsageDescription`。
- 隐私：不加第三方分析 SDK；不申请 IDFA/ATT；`PrivacyInfo.xcprivacy` 声明不追踪、不收集数据，列出所用 required-reason API（如有）。

### 12.2 用户验收流程（每一级）

1. **先看 `docs/handoff/Lx.md` 的"升级前检查"头（O9）**：是否含 schema 迁移、是否建议先备份、Keychain 是否可能失效、能否直接覆盖安装；若建议备份，先按设置 → 数据 → 导出备份 存一份到"文件"。
2. 用户打开 GitHub Actions 对应 run → 下载 `QingLiao-<version>-build<run>-unsigned-ipa` artifact → 解压得到 `.ipa`。
3. 全能签导入 IPA，用现有证书签名；**不要修改 Bundle ID**；安装覆盖旧版本（保留数据；若提示无法覆盖，先导出备份再卸载）。
4. 按该级 `docs/handoff/Lx.md` 的手测清单逐项验证；把失败项、截图/录屏、机型系统版本发回；**优先附上诊断页"复制诊断信息"的文本**（已脱敏）。
5. 通过后明确回复“Lx 通过”；有 bug 则进入 `Lx-fixN`，修完重新出包，只修本级范围，不提前加下一级功能。

---

## 13. 分级开发计划（L0–L6）

> 每个 Level 是一个独立可验收的安装包。每级只实现本级范围；后续级的表/接口可以预留，但不做半成品 UI。修复构建不改变级别。
> **v1.2 分级修订（2026-12-31 用户确认）**：总级数由 8 级改为 7 级（L0–L6）。原 L1（模型接入）+ 原 L3（故事卡/单角色沉浸）+ 原 L4（预设系统）合并为新的 **L1 最小可玩闭环**，第一次安装就能判断“演得像不像”；故事卡导入/完整世界书/Prompt 预览为 **L2**；编辑/版本/用量/备份为 **L3**；多角色为 **L4**；记忆为 **L5**；打磨与 v1.0.0 为 **L6**。版本号：L0 0.1.0、L1 0.2.0、L2 0.3.0、L3 0.4.0、L4 0.5.0、L5 0.6.0、L6 1.0.0。

### L0 — 签名链路与环境自检（v0.1.0）

**目标**：先证明“GitHub 出包 → 全能签签名 → iPhone 17 Pro / iOS 27 启动”这条链路 100% 可行，再写功能。

**范围**
- 建公开仓库（`CHANGELOG.md`、`docs/` 四份文档 + handoff 目录、MIT License、.gitignore）、XcodeGen 工程（SPM `exact` 锁版本）、SwiftUI 空壳、Bundle ID/显示名、竖屏 iPhone、最低 iOS 17.0、无 entitlements。
- 设计 token 基础（颜色资产、字体辅助、按钮/胶囊雏形）。
- **诊断页（O1）**：版本/build/短 sha、Bundle ID、iOS/机型、Keychain 写入/读取/删除结果、当前外观、最近错误（暂无）、上次备份时间（暂无）；"复制诊断信息"；**日志环（O2）**：`LogRing` 内存 200 条 + 脱敏规则 + 单元测试；诊断页可查看最近事件。
- 关于页显示 `v0.1.0 (build N) · sha`，与 CI 注入的 `CFBundleVersion`/短 sha 一致（O4）。
- GitHub Actions 工作流按 §12.1（O5/O6）：`permissions: contents: read`、动态选模拟器、SwiftPM 缓存、`xcresult` 上传、artifact 名带版本与 build 号、1 个单元测试（含日志脱敏测试）、未签名 IPA。
- 交接文档 `docs/handoff/L0.md`（含"升级前检查"头）：如何下载/签名/安装、验证清单、已知问题。

**不做**：API、网络请求、数据库、故事卡、聊天、预设、记忆；UI 冒烟 workflow 留到 L3。

**验收清单**
- [ ] Actions 成功；artifact 名为 `QingLiao-0.1.0-build<N>-unsigned-ipa`，IPA 文件名为 `QingLiao-0.1.0-build<N>-<shortsha>-unsigned.ipa`，内部有 `Payload/QingLiao.app`。
- [ ] 日志显示实际 Xcode 路径/版本（27.x）与**动态选中的模拟器 destination**（workflow 中无硬编码 `iPhone 17 Pro`）。
- [ ] 用户用全能签签名（不改 Bundle ID）安装后能启动，看到“轻聊”和环境自检页；关于页显示的 build 号与 Actions run number 一致。
- [ ] Keychain 自检显示 PASS；杀掉重开仍 PASS。
- [ ] 诊断页一键复制的文本含版本/build/短 sha、Bundle ID、iOS 版本、Keychain 结果，**不含任何 Key**；日志脱敏单测通过（写入带假 `Authorization: Bearer sk-test` 的事件后日志文本不含 `sk-test`）。
- [ ] 浅色/深色切换下自检页颜色正确（跟随系统），无崩溃。
- [ ] 用户能描述完整的出包→安装流程，确认后续每级可复用。

**风险出口**：若 XcodeGen/Xcode 27/模拟器/Keychain 任一失败，在 L0 内修复；不把问题带入 L1。

---

### L1 — 最小可玩闭环：模型接入、内置示例卡、预设与单角色沉浸对话（v0.2.0）

**目标**：第一次安装就能走通“配 API → 拉模型 → 打开内置示例卡 → 选开场/称呼 → 与单个角色沉浸对话（流式、可打断、可重试、可重生成）→ 开关/自定义预设 → 本地保存”，在最早一轮真机验收里判断“演得像不像”。本级是核心体验级，范围刻意偏大；宁可在本级多花一次出包，也不要把“演得像不像”的风险留到后面。

**范围**

数据与安全
- 数据库 schema v1 与 migration 基础设施：providers、model_configs、story_cards、presets（`enabled_global`、`builtin_key`）、story_preset_overrides（预留）、conversations（`cast_json`、`active_speaker_id`、`generation_override_json`、`draft_text`、`draft_updated_at`、`deleted_at` 预留）、messages（`prompt_fingerprint`、`preset_library_version`、`bookmarked_at` 预留）、**message_variants（F3 数据层：重生成时旧回复移入，切换 UI 在 L3）**、usage_events、snapshots（预留，L3 启用）、app_meta（`last_backup_at` 等）；GRDB 接入；**迁移前自动副本（O3）与迁移失败回滚机制先实现并测试**（L1 自身无迁移，首次真实迁移在 L2）。
- KeychainStore；Provider 列表/新增/编辑/删除/测试并拉取模型；**Keychain 读失败提示与批量重填入口（R2）**；模型列表**搜索 + 最近使用 + 星标**（F9）、手动添加模型 ID；模型配置（上下文/最大输出/采样参数高级区/单价/币种/采样档位）。

模型接入
- OpenAI-compatible 客户端：SSE 流式、`stream_options` 自动降级、可选采样参数降级、`reasoning_content` 折叠展示（不回传历史）、usage 解析、取消、错误映射、**上下文超限一键减半并重试（R6）**；ATS 本地网络配置。

内置示例卡与提示词
- `storycard/v1` 解析/校验核心（Yams 解析 YAML frontmatter → 规范化为 `StoryCard` → 校验引用/限制 → 错误/警告带路径）：L1 只用于内置卡与测试，导入 UI 在 L2。
- 内置 2 张示例卡（`Resources/DemoCards/`，固定 id，原文与 `docs/storycard-v1.md` 一致）：《雾港茶馆》（双角色 + 世界书 + 开场；L1 只由初始角色回应，多角色在 L4 开放，界面给开发期提示）+ 一张原创单角色卡。首启种子进 `story_cards`，只读不可删改。
- `builtin_presets.json`：8 条内置预设**默认全开**、只读、可逐条开关、可“复制为自定义”、“恢复默认”（只重置 8 条内置的全局开关，不删自定义）；`preset_library_version` 在关于/诊断页可见（O8）。
- 自定义预设：新增/编辑/删除/排序/启用；宏替换（`{{char}}`/`{{user}}`/`{{story}}`，未知宏保留）；内容 1–2000 字；持久化。L1 删除为立即删除（二次确认）；“最近删除”恢复在 L2 统一提供。
- `PromptBuilder` v1（纯函数，同时用于真实发送与“查看发送内容”）：基础契约 + 故事与风格 + 当前角色完整卡（含 secret）+ 常驻世界书 + 启用的预设（默认 8 条全开）+ 最终指令 + 最近历史；唯一 system、交替历史；**遵守 §6 稳定区/易变区规则**；`prompt_fingerprint` 初版（system + `preset_library_version` + 模型/采样 + 当前发言者）。世界书 v1：常驻 + 关键词命中 + 当前发言者 `visible_to` 过滤；完整规则（排除词/优先级/`position`/预算裁剪/命中调试）在 L2。`TokenEstimator` 初版。
- **查看发送内容（只读）**：按块展示实际发送的 system 与 messages，逐字一致；完整 Prompt 预览 UI（分区标注、token 明细、世界书逐条状态、采样来源）在 L2。

单角色沉浸对话
- 聊天页（按 DESIGN.md）：故事面板、模型/工具胶囊、speaker 行、角色声音色台词、旁白、用户气泡、输入区、**快捷符号栏**（`* “” （） …… —— 【】 ↵ 旁白 OOC 继续` 中的可用项，插入光标处、有选区替换、键盘不收起）、快捷操作（继续/重新生成/复制）、长按菜单（复制/重新生成）、发送/停止、重新生成（最后一条）、简单错误内联；**草稿持久化与恢复（F1）**；**显式重试与中断保留（F2）**。
- **沉浸细节（F4）**：列表上滑收起顶栏与工具胶囊、轻点恢复；发送后键盘不收起；上滑后“回到最新”浮标。
- **渲染性能（R4）**：流式期间按 8–12fps 合并刷新，**只对最后一段重新解析台词着色**；流结束/中断时整段重排一次；不得每帧对整条消息做正则/AttributedString 全量重建。
- 入口：内置卡详情（只读：角色、开场、世界书、开始新对话）；**新建会话（F5 基础版）**：多开场时选开场、确认/修改用户称呼与身份（预填 `user_persona`）、选择本次模型 → 创建会话并冻结 `story_snapshot_json`、开场白写入消息（`seq=1..n`）、初始化 `cast` 与 `active_speaker`。
- **Token 基础**：usage 事件完整记录（取消/估算标 estimate）；每条 AI 消息显示本轮 token（输入/输出/缓存，实测/估算分开标注）与耗时；会话用量简约视图（输入/输出/缓存/估算费用，无单价显示“未设置单价”）。完整用量页、按轮明细、全部历史累计与估算校准（C2）在 L3。
- 流式落库（节流 ≤500ms，结束最终落库）；重启后历史恢复；中断的 streaming 标记 cancelled。
- **日志环事件填充（O2）**：请求开始/结束、HTTP 状态、降级、重试、耗时、token、finish_reason；诊断页同步扩展字段（schema 版本、计数、最近错误）。

测试
- 单元/集成：内置卡解析/校验夹具、Mock SSE（文本流、usage、reasoning、空 delta、[DONE] 缺失、401/429/断流、停止）、采样参数进入请求体与降级、草稿与重试状态机、预设开关/排序/自定义/宏/内置只读、Golden Prompt 单角色（8 条默认全开）、稳定区前缀连续两轮一致、指纹稳定（不含时间/seq）、世界书常驻/命中/`visible_to`、迁移副本回滚、日志脱敏；Keychain 不写日志。

**不做**：故事卡导入/故事库/规范页/多开场编辑（L2）；编辑用户消息、快照撤销、变体切换 UI、会话最近删除、收藏、完整用量页与估算校准、备份、Markdown 导出（L3）；世界书完整规则与预算裁剪、Prompt 预览完整 UI（L2）；多角色同场、`@别名`、导演指令快捷片（L4）；记忆（L5）；故事卡在线编辑、版本更新/diff（永不）。

**验收清单**
- [ ] 添加一个真实 Provider（如 DeepSeek / OpenRouter / 自建代理），成功拉取模型；`/models` 失败时仍能手动添加模型并聊天。
- [ ] 故事库出现 2 张内置示例卡；打开《雾港茶馆》→ 选开场/称呼/模型 → 进入聊天，开场白按角色色与叙述色渲染。
- [ ] 发送消息后流式显示，仅当前角色回应；点停止立即停，已生成部分保留并显示“已停止/已中断”；断网/停止后错误条可“重试 / 重新生成 / 继续”，**重试用同一条用户消息、不重复气泡**。
- [ ] 重新生成最后一条 AI 回复成功；旧回复进入 `message_variants`（切换 UI 在 L3），用量事件保留。
- [ ] 切换模型后下一轮生效；重启 App 历史仍在；输入一半切会话或杀进程重开，草稿仍在；发送后清空。
- [ ] 设置里 8 条预设默认全开，可逐条关闭；关闭“防全知”后“查看发送内容”中该段消失；复制“防魅主”为自定义并加一句，下一轮生效且原内置不变；自定义可排序/启停/删除；恢复默认不删自定义。
- [ ] “查看发送内容”与实际请求的 system/messages 逐字一致（单测）；连续两轮稳定区前缀逐字节一致；指纹未改设置时相同、改预设后改变。
- [ ] 内置卡世界书常驻条目与关键词命中（如“后巷”）进入 system；`visible_to` 不含当前角色的条目不进入（单测断言）。
- [ ] 错误场景（错误 Key、错误 Base URL、断网、429、上下文超限）有可行动的中文提示；上下文超限时出现“把上下文上限减半并重试”按钮且点击后生效；不崩溃、不卡死输入。
- [ ] 采样参数：设置 `presence_penalty` 后请求体含该字段；切换采样档位生效；关闭兼容开关后请求体不含对应字段。
- [ ] 模型列表可搜索、可星标、最近使用置顶；推理模型思考内容折叠显示，后续请求不携带 reasoning。
- [ ] 每条 AI 消息可见本轮 token（实测/估算区分）与耗时；会话用量简约视图数字正确；无单价时显示“未设置单价”。
- [ ] 快捷符号插入光标、有选区替换、键盘不收起；`OOC` 插入正确；`旁白` 切发言者；`继续` 触发继续；上滑收起顶栏与工具胶囊、“回到最新”浮标可用。
- [ ] 流式 50 字/秒以上的长回复（≥2000 字）滚动与输入不卡顿；浅/深色与 Dynamic Type 基本正常；真机键盘不遮输入框。
- [ ] 诊断页显示最近错误（如“401 认证失败”）且不含 Key；日志环可复制；`preset_library_version` 可见。

**风险出口**：若 L1 真机验收发现“演得不像”，优先迭代预设文本/最终指令/内置卡（bump `preset_library_version`），不动架构；一次只改一类变量，并把结论写进 handoff。

---

### L2 — 故事卡完整系统、世界书规则与 Prompt 预览（v0.3.0）

**目标**：从“内置卡的演示体验”升级为“导入自己的故事卡、看见完整的提示词装配、在同一张卡下管理多条会话”。

**范围**
- 故事卡导入：文件选择（`.md`）与粘贴 Markdown；解析/校验（沿用 L1 核心）→ 导入预览（结构摘要、固定 token 估算、错误/警告、前 3 条开场）→ 重复 `id` 时选择替换或另存副本；任何 Error 整体拒绝、不写入半截数据；成功后写 `story_cards`。
- **故事库**：列表（内置 + 导入）、故事详情（角色、开场、世界书只读、预设覆盖入口、开始新对话、该卡的历史会话分组）、分享原始 Markdown（`raw_markdown`）；**故事卡规范页**（精简规范 + 复制模板 + 查看/复制内置示例卡原文）。
- **最近删除页（F6 v1）**：故事卡删除即软删除（存在会话则连同会话一并软删除），恢复整组回来、彻底删除级联硬删；自定义预设删除进最近删除可恢复；启动清理 7 天前记录（固定时钟测试）。
- 故事卡引擎补全：`generation` 建议块生效（优先级 会话覆盖 > 卡片建议 > 模型默认）；对话冻结 `story_snapshot_json` 后替换卡片不影响旧会话；多开场。
- **世界书完整规则**：常驻/关键词/排除词/优先级/`position`（setting/director）/`visible_to`/预算裁剪（**常驻条目不占 20% 预算，C4**）；命中调试数据（注入/常驻/超预算/不可见）。
- **Prompt 预览完整 UI**（`DESIGN.md §7.8`）：分区标注（稳定区/易变区）、系统块、预设启用与 token、世界书逐条状态与估算 token、历史消息、预算条、采样参数最终取值与来源、可复制；**与发送内容逐字一致（测试）**。
- **故事卡三态预设覆盖**（跟随/开/关）UI：故事详情 + 会话内入口；导入时 `recommended_presets` 作为初始建议；替换故事卡保留用户覆盖。
- **新建会话页完整版（F5）**：多开场选择、称呼/身份、本次模型、本卡预设覆盖（默认跟随）；标题 = `故事名 · 开场名`；同一张卡的多条会话分组显示。
- 指纹补全（O7）：`prompt_fingerprint` 纳入完整 system（含预设）+ `preset_library_version` + 模型/采样参数 + cast + 当前发言者。
- **schema v2 迁移（O3 首次真实迁移）**：`story_cards` 增 `source_file_name`、`imported_at`、`deleted_at`；`presets` 增 `deleted_at`；迁移前自动副本 + 失败回滚 + 数据修复页（恢复副本 / 从备份恢复）。
- 测试：导入往返（导出 raw 再导入一致）、坏卡错误路径、重复 ID、软删除/恢复/级联/7 天清理、世界书全套规则与预算（常驻不裁）、Golden Prompt（命中/裁剪/常驻/预设开关）、预览=发送、稳定区、指纹、迁移与回滚注入。

**不做**：编辑用户消息/快照撤销/变体切换 UI/收藏/完整用量页与费用校准/备份/Markdown 导出（L3）；多角色同场调度与 `@别名`（L4）；记忆（L5）；故事卡在线编辑、故事卡版本更新/diff（永不）。

**验收清单**
- [ ] 从文件导入与粘贴导入示例卡均成功；坏卡（缺字段/重复 ID/无效引用/`generation` 越界）被拒且错误路径可读；不写入任何部分数据。
- [ ] 重复 ID 导入时可选替换或另存副本；替换后旧对话仍按冻结快照工作。
- [ ] 故事库/详情展示正确；新会话可选第二套开场、改称呼、选模型；同一故事多会话分组显示。
- [ ] 卡片 `generation` 建议值生效：会话未覆盖时请求体为卡片建议值；会话覆盖后以会话为准（Mock 断言）。
- [ ] 世界书“后巷”条目命中；`visible_to: [chen]` 的账册条目只在陈掌柜视角可能命中、旁白不加载；Prompt 预览逐条显示状态与 token；常驻条目不被 20% 预算裁掉。
- [ ] Prompt 预览与发送内容逐字一致（单测/调试比对）；显示稳定区/易变区分界与采样参数来源。
- [ ] 故事卡三态覆盖生效并在预览显示生效路径；开关即时反映到预览与 token。
- [ ] 删除故事卡进最近删除、恢复后其会话一起回来；彻底删除后不可恢复；自定义预设删除可恢复；7 天清理（固定时钟测试）。
- [ ] 迁移：用 v1 数据库启动自动升级 v2 且 `db-backups/` 出现 v1 副本；注入迁移失败测试自动回滚并进入数据修复页，原数据完整。
- [ ] 规范页可复制模板与示例；导入报错显示路径。
- [ ] L1 验收清单相关项（流式/停止/重试/重生成/草稿/预设/用量简约视图）仍通过；浅/深色截图对照 DESIGN.md 无明显偏差。

---

### L3 — 编辑、版本、用量与备份（v0.4.0）

**目标**：补齐“可重新编辑 + 可完整分析 token/费用 + 数据可备份恢复 + 删了能找回”四个日常闭环。

**范围**
- 编辑用户消息 sheet：确认、截断、重生成、快照、撤销条、恢复编辑前版本；`next_seq` 单调不复用；快照保留最近 3 个；用量事件不随删除消失。
- **重生成保留旧版本（F3，补 UI）**：气泡版本切换器（数据层 L1 已有 `message_variants`）；切换旧版即交换当前内容并同步指纹/结束原因/模型；被压缩后切换按 §7.5 做记忆失效（L3 尚无记忆，规则先写成注释与测试骨架）。
- **最近删除扩展**：会话软删除、恢复、彻底删除（级联消息/变体/快照）；与 L2 的故事卡/自定义预设共用同一页面与 7 天清理规则；启动时清理。
- **消息收藏（F7）**：长按收藏/取消；会话内“仅收藏”筛选；Markdown 导出支持“仅收藏”。
- Token/费用完整：usage 事件完整化（取消/估算标 estimate）、`CostCalculator`、每条消息用量明细、会话用量 sheet（含记忆整理分行位预留）、设置内全部历史累计；**本地估算校准（C2）**：`EstimateCalibrator` 读写 `estimate_ratio`，预算判断使用校准值。
- **备份 v1**：JSON 导出/导入（当前已有表：providers 不带 Key、models、story_cards、presets、story_preset_overrides、conversations（含草稿、`deleted_at`）、messages（含收藏/指纹）、message_variants、usage_events、snapshots）；恢复前自动写 `SafetyBackups/` 安全副本并更新 `last_backup_at`；导入损坏/不兼容文件报错且不改动现有数据；单会话 Markdown 导出（全部/仅收藏）。
- 轻量 UI 冒烟 workflow（独立、非阻塞）+ 截图 artifact（可选）；handoff 手测清单。
- 本级无 schema 变更（`deleted_at`、`bookmarked_at`、`snapshots` 已在 schema v1 预留）。

**不做**：多角色调度、`@别名`、导演指令片（L4）；记忆整理（L5）；故事卡编辑/版本 diff（永不）。

**验收清单**
- [ ] 编辑旧用户消息：二次确认出现；确认后从该条起重生成；后续旧消息消失；撤销条 8 秒内可恢复；会话菜单可再次恢复；恢复后消息/输入/模型状态与编辑前一致（用量记录保留）。
- [ ] 编辑后 `next_seq` 继续递增；再次发送正常。
- [ ] 重生成后气泡出现版本切换器（`1/2`）；切回第 1 版内容正确、再次切到第 2 版不丢；消息条数与 seq 不变；两次生成的花费都在总账。
- [ ] 用量页显示本次会话总 token、输入/输出/缓存、估算费用；无单价时显示“未设置单价”；来源区分实测/估算；重生成/被删除消息的花费仍在总账。
- [ ] Mock 返回的 `prompt_tokens` 与本地估算差 1.5 倍时，`estimate_ratio` 向 1.5 收敛（单测），且预算判断使用的是校准值。
- [ ] 删除会话 → 进入“最近删除” → 恢复后消息/用量/快照完整；彻底删除后不可恢复；启动清理（固定时钟测试）删除 7 天前记录。
- [ ] 收藏一条消息后可筛选“仅收藏”并导出“仅收藏”Markdown。
- [ ] 导出备份 → 清空数据/换新安装 → 导入备份：故事卡、会话、消息、变体、收藏、草稿、预设、用量、Provider 配置恢复；API Key 为空并被提示重新填写；Key 不出现在备份 JSON 中（文本搜索验证）；最近删除中的行导入后仍可恢复。
- [ ] 导入损坏/不兼容备份文件：报错且现有数据不变。
- [ ] 单会话 Markdown 导出内容顺序正确、角色名正确。
- [ ] 无痕回归：L1/L2 验收清单中的流式、停止、重试、草稿、预设、预览、导入仍通过。

---

### L4 — 多角色同场与知识隔离（v0.5.0）

**目标**：一张卡里的多个角色真正“同场”，并且从上下文层面防全知。

**范围**
- 发言者行（当前角色胶囊 + 旁白）；点选发言者；`@别名` 前缀解析与去除；多角色时默认发言者保持；1:1 时自动隐藏。
- cast 管理：会话设置查看/调整在场角色；增删；至少 1 人；从 cast 移除后不可发言；加入后从当前公开场景开始。
- 多角色 Prompt：当前角色完整卡（含 secret）；其他在场仅 name+role；世界书 `visible_to` 过滤；旁白只读公开；历史合并 assistant 块含所有角色与旁白；每个角色独立 system；**稳定区仍在前**（切换发言者会改变稳定区第 3 块，缓存从该块起失效，属预期）；指纹纳入 cast 与当前发言者。
- 多角色渲染：每个角色声音色（自动分配/卡片色校验）、旁白；同场景消息排序；切换发言者后新消息颜色正确。
- **导演指令快捷片（F8）**：`quick_snippets` 表（**schema v3 迁移**）+ 内置 3 条 + 自定义（≤8 条，可排序/删除）；点按插入输入框光标处，不自动发送；`{@旁白 …}` 类文本走既有 `@` 解析；空文本或超 60 字拒绝保存；随备份迁移。
- 删除 L1 的“多角色在 L4 开放”开发期文案；示例卡全功能可用。
- 测试：角色 A/B 的 system 中不出现对方 secret/example；旁白 system 无任何 secret；`@` 解析；cast 增删与指纹变化；颜色分配；多角色 Golden Prompt；导演指令插入/上限/备份恢复；v2→v3 迁移与回滚。

**不做**：AI 导演、自动轮流、一键让多角色连续对话、角色私聊/秘密会话、跨会话记忆共享。

**验收清单**
- [ ] 用《雾港茶馆》开场；初始发言者为陈掌柜；切换阿蘅后，阿蘅的语气/称呼符合卡；陈掌柜不再出现于本轮。
- [ ] 以陈掌柜问“你听说过青石板下的账册吗？”能看到规则条目触发；切到阿蘅问同样问题，阿蘅不知道账册（Prompt 与回复均验证）。
- [ ] 让旁白描写后巷：旁白不暴露账册与阿蘅的白鸟秘密。
- [ ] 输入 `@阿蘅 后巷有什么？` 自动切到阿蘅，消息正文不包含 `@阿蘅` 前缀。
- [ ] cast 移除阿蘅后，发言者行不再出现她；重新加入后可选；移除/加入后指纹改变。
- [ ] 角色 message 的声音色/名字在浅深色下正确；旁白无角色色；无引号时不上色。
- [ ] 多角色编辑/重生成/继续正常，后续发言者状态正确。
- [ ] 导演指令片点击后文本进入输入框（未发送）、可编辑、可增删；“@旁白”片发送后消费发言者不残留 `@旁白` 前缀；重启后自定义片仍在。

---

### L5 — 长对话记忆系统（v0.6.0）

**目标**：长对话不失忆、省 token、可解释、可修正，并且编辑不会留下“假记忆”。

**范围**
- 表（**schema v4 迁移**）：memory_revisions、memory_facts、memory_episodes；`usage_events.kind=summary`；备份升级纳入三表与 snapshots。
- MemoryEngine：预算计算（用 `估算 × estimate_ratio` 校准值，C2）、触发条件、压缩（非流式、JSON 校验、重试一次、**增量分批 + 硬上限 + 事实去重（C3）**、`finish_reason=length` 视为失败）、revision 插入、facts/episodes 插入、usage 事件、`last_memory_error`。
- 记忆模型设置：跟随对话 / 指定；记忆面板：状态、前情、事实、片段、立即整理、编辑/置顶/删除、错误与重试。
- PromptBuilder v3：在**易变区**注入 state/recap/检索 facts/episodes（§6 第 9 位）；预算裁剪与预览展示；发送前强制压缩；世界书/预设/记忆总预算；稳定区不得混入任何记忆或时间信息。
- 编辑/重生成/继续/切版本（§7.5）的记忆失效（§7.4）；快照 payload 扩展为含记忆三表；恢复后 next_seq 与 revision 对齐。
- 测试：Mock 300 轮；触发/不触发；手动编辑；pinned；检索命中；编辑失效；切版本失效；快照恢复；revision 与 seq 对齐；预算永不超限；摘要单次输入不含更早原文、recap ≤ 600 字、事实去重、输出截断按失败处理；v3→v4 迁移与回滚。

**不做**：向量嵌入/语义向量库、跨会话长期记忆、角色私有记忆（场景共享公开）、自动识别重要情节并弹窗、记忆版本历史 UI（仅保留当前有效 revision 链）、角色知情账本与状态栏变量（v1.1 方向，见 §19.1）。

**验收清单**
- [ ] 50 轮真机脚本：至少触发 2 次整理；记忆面板有 state/recap/facts；8 个探针至少 7 个正确。
- [ ] 用量页单列“记忆整理”token/费用；重新整理/多次整理后总账正确。
- [ ] 手动改 state/recap/置顶事实：下一条请求 Prompt 预览出现修改；可删除错误事实。
- [ ] 在一段已整理的长对话中编辑第 5 轮消息：后续旧摘要失效，重新整理后的 recap 不包含被删除情节；撤销可恢复。
- [ ] 一条已压缩进记忆的 AI 消息被切到旧版本后：旧版本的剧情不再出现在 recap/facts 中（或触发记忆失效后重新整理），不出现“记忆里留着被换掉的版本”。
- [ ] 记忆模型失败（如临时错误 Key）：聊天不中断，记忆面板显示错误与重试；发送前超限时有明确阻断与操作。
- [ ] Mock 300 轮测试通过；校准后估算总 prompt 始终 ≤ usable；无 seq 复用；重复事实不重复入库；单次摘要输入只含上一版 state/recap + 本批消息。
- [ ] 切换更小上下文模型时触发压缩或明确提示；切换更大模型不丢记忆。

---

### L6 — 打磨、全量验收与 v1.0.0（v1.0.0）

**目标**：把所有核心功能串成稳定的日常可用版本，完成真机全量验收与发布包。

**范围**
- 视觉与交互打磨：对照 DESIGN.md 逐屏走查（浅/深色、Dynamic Type、VoiceOver、Reduce Motion、触控热区、无阴影/渐变/medium）；空/错/加载态补齐；新手引导（3 步以内，可跳过）；App 图标定稿（简洁对话气泡/引号母题，无渐变）。
- 性能：长会话滚动、流式渲染（只重解析尾段，见 R4）、DB 查询/写入节流、内存占用；Instruments 检查（如可）；启动时间。
- 数据修复与迁移演练：人为制造 DB 损坏 / 迁移失败，确认进入修复页、恢复 `db-backups/` 副本、导入备份三条路径都能把数据救回来；“清空全部数据”确认删除迁移副本与安全副本。
- 备份 v-final：全表（含变体/收藏/草稿/最近删除/导演指令/预设/记忆） + 校验 + 安全副本 + 恢复后重启一致性；单会话 Markdown 导出（全部/仅收藏）；故事卡导出。
- 隐私与安全审计：Key 不出现在日志/备份/崩溃信息；无硬编码密钥；备份明文提示；删除数据二次确认；依赖许可证；诊断信息与日志环全文搜索不含 Key/正文。
- UI 冒烟自动化（若成本可控）+ 截图集；README/使用说明（安装、签名、添加 API、导入故事卡、备份）。
- 全量验收脚本：从全新安装开始，一条完整路径跑完所有核心功能。

**不做**：新功能；v1.1 方向（§19.1）与排除项（§19.2）一律不做。

**验收清单（最终）**
- [ ] 全新安装 → 签名启动 → 添加 API → 拉模型 → 导入两张故事卡 → 单角色聊天 → 多角色切换/旁白/@ → 预设开关/自定义 → 编辑/撤销/重生成（切版本）/继续 → 触发记忆并验证探针 → 收藏与导出 → 导出备份 → 清空/重装 → 恢复 → API Key 重填 → 继续聊天。全流程无崩溃、无死路。
- [ ] 草稿、错误重试、最近删除恢复、版本切换、诊断页复制、日志脱敏在 L6 全量路径中各走一遍。
- [ ] 真机 50 轮记忆脚本通过；Mock 300 轮通过。
- [ ] 浅/深色各主要页面截图对照 DESIGN.md 通过；VoiceOver 走查核心路径。
- [ ] 备份文件全文搜索不包含任何 API Key 字符串；诊断页复制文本与日志环同样不含 Key 与消息正文。
- [ ] GitHub 仓库无密钥/证书；README 能让他人（或未来的自己）重新出包；v1.0.0 IPA 可安装。
- [ ] 用户明确回复“v1 验收通过”。

---

## 14. 需求追溯矩阵

| 用户要求 | 落点 |
|---|---|
| 添加 API、拉取模型、选择模型 | L1 |
| 点故事卡就聊、识别世界书/人物/开场 | 内置示例卡 L1；导入 L2（规范见 `storycard-v1.md`） |
| 导入并识别 Markdown 故事卡 | L2（解析/校验核心 L1；导入预览、重复处理、规范页 L2） |
| AI 扮演一个或多个角色 | 单角色 L1；多角色/旁白/知识隔离 L4 |
| 沉浸式对话、人物台词其他颜色、简洁 | L1（单角色），L4（多角色），L6 打磨 |
| 可打断 | L1 |
| 可重新编辑 | L3（编辑用户消息 + 截断 + 快照撤销）；L5 扩展到记忆失效 |
| 分析 token 用量、费用 | L1（每条/会话简约视图）；L3（完整用量页、费用、校准）；L5 增加记忆整理开销 |
| 快捷栏添加符号 | L1 |
| 内置多条提示词预设，默认全开、可开关、可添加自定义 | L1（全文见 `preset-library-v1.md`）；故事卡三态覆盖 L2 |
| 统一故事卡格式要求，方便创作 | `storycard-v1.md` + L1 内置卡；L2 规范页/模板/校验器/导入预览 |
| 总结系统：长对话不失忆 + 省 token | L5 |
| GitHub 云编译、未签名 IPA、全能签安装 | L0 起所有级 |
| Apple 风格 UI + 参考截图 | `DESIGN.md`；L0/L1/L2/L6 |
| 备份恢复 | L3 起；L5 扩展记忆；L6 完整验收 |
| 审阅类需求：诊断与可观测（O1/O2/O4） | L0（诊断页、日志环、版本可辨识）起，每级扩展 |
| 迁移安全与可恢复（O3/R1/R3） | L1（机制）→ L2 首次真实迁移 → L4/L5 迁移 → L6 演练 |
| 草稿、显式重试、重生成留旧版、最近删除、收藏 | L1（草稿/重试/变体数据层）→ L2（故事卡/预设最近删除）→ L3（变体 UI/会话最近删除/收藏） |
| 模型搜索/最近/星标、采样参数、Keychain 重填、上下文超限 | L1；故事卡 `generation` 建议值 L2 |
| 稳定前缀分区 / 世界书常驻分离 / 指纹（C1/C4/O7） | L1（初版）→ L2（完整）→ L5（记忆入易变区） |
| 估算校准（C2） / 摘要上限（C3） | L3（校准）→ L5（摘要） |
| 导演指令快捷片（F8） | L4 |
| Prompt 查看 / 预览 | L1（只读“查看发送内容”）→ L2（完整预览：分区、命中、预算、采样来源） |

---

## 15. AI 分级执行协议

每一级交给实现 AI 时，使用下面的固定协议；不允许“顺手把后面也做了”。

### 15.1 每级提示词模板

```text
你是「轻聊」iOS 项目的实现工程师。仓库根目录为当前仓库。

开始前必须完整阅读：
- docs/qingliao-v1-plan.md（重点：§13 的 Lx 小节，以及 §3–§12 中与 Lx 相关的约束）
- docs/DESIGN.md（UI 级必须逐条对照）
- docs/storycard-v1.md（L1 起）
- docs/preset-library-v1.md（L1 起）
- 上一级的 docs/handoff/L{x-1}.md 与已知问题

本次只实现 Lx：<粘贴该级目标/范围/验收>。
硬性要求：
1. 不实现 Lx 之后的任何功能；不实现 §19.1（v1.1 方向）与 §19.2（明确排除）中的任何项；不添加没有验收要求的 UI 占位。
2. 不修改 docs/DESIGN.md 的 token、不修改已确认的产品行为；如发现文档矛盾，先列出矛盾并选择对用户影响最小的方案，写进交接文档。
3. 不引入未声明依赖；不提交真实 Key/证书；不在日志打印 Key 或完整请求头。
4. 完成实现与自动化测试，确保 GitHub Actions 构建成功并产出未签名 IPA。
5. 更新 docs/handoff/Lx.md：变更摘要、测试结果、真机手测清单、已知问题、下一级注意事项。
6. 不伪造“已真机验证”；真机验收由用户完成。构建/测试未通过前不要声称完成。
7. 遵守 §4.2 不变量与 §6 稳定区/易变区规则：seq 不复用、变体不改 seq、软删除一律过滤 `deleted_at`、任何 schema 迁移前先落副本；新增日志事件必须脱敏（无 Key、无正文）。
8. 完成时追加 `docs/CHANGELOG.md`（用户可感知变化），并在 `docs/handoff/Lx.md` 顶部填写"升级前检查"。
```

### 15.2 Definition of Done（每级）

- 代码合并到 `main`；CI 绿灯；artifact 可下载。
- 该级验收清单中可由自动化覆盖的项全部有测试；其余项写入 `docs/handoff/Lx.md` 手测清单。
- 无新增编译器警告（或已说明原因）；无硬编码密钥；无占位内容出现在用户可见界面。
- 浅色/深色、Dynamic Type 基本检查通过（UI 级）。
- **任何 schema 迁移：先落迁移副本机制，迁移失败回滚测试通过（O3）；交接文档"升级前检查"头写明是否含迁移。**
- **诊断页与日志环随本级新功能更新字段；日志脱敏测试仍通过（新事件不得带 Key/正文）。**
- **`docs/CHANGELOG.md` 已追加本级"用户可感知变化"；内置预设/规则变更时 `preset_library_version` 已 bump（O8）。**
- `docs/handoff/Lx.md` 完成，包含"升级前检查""已知问题/未做项"。
- 版本号/构建号按 §12.1 更新。

### 15.3 交接文档模板（`docs/handoff/Lx.md`）

```markdown
# Lx 交接（版本 0.x.0 / build N）
## 升级前检查（O9，放最前）
- 是否含数据库迁移：是/否（含则列 from→to schema 与 migration 列表）
- 装机前是否必须先导出备份：是/否
- Keychain 是否可能失效（需要重填 Key）：是/否
- 能否直接从上一级覆盖安装：能/不能（不能则写清操作步骤）
- IPA 文件名 / Actions run 链接
## 本次范围（对应方案 §13-Lx）
## 实际改动（文件/模块/表结构/迁移）
## 自动化测试结果（用例数、失败项、覆盖的验收点）
## CI 与产物（run 链接、artifact 名称、Xcode 版本、IPA 大小）
## 真机手测清单（按顺序、可勾选、含预期结果）
## 已知问题与未做项（明确写出，不藏）
## 下一级注意事项 / 数据迁移说明
## 回滚方式（如适用）
```

### 15.4 修复构建规则

- `Lx-fixN` 只修用户报告的 Lx 范围问题；版本号 `0.x.y+1`。
- 每次修复在 handoff 追加“修复记录与根因”；若修复改变数据表，提供 migration 与备份兼容说明。
- 连续两次修复仍不能通过，暂停并回到方案层做取舍，不无限打补丁。

### 15.5 设计/文档变更

- 任何 token、交互、数据模型、提示词内置文本的变更，先更新对应文档并提升版本/变更记录，再改代码。
- 内置预设文案如需优化，提升 `presetLibraryVersion`；内置种子更新不得覆盖用户自定义预设。

---

## 16. 测试策略

| 层级 | 内容 | 何时 |
|---|---|---|
| 单元测试 | StoryCard 解析/校验（含 `generation`）、世界书激活、Tokenizer 估算与 `estimate_ratio` 校准、CostCalculator、PromptBuilder 各块与稳定/易变分区、Preset 覆盖、Memory 检索/预算/上限/去重、seq 与 revision 不变量、变体交换、软删除与 7 天清理、指纹稳定、日志脱敏、迁移副本回滚 | 每级 |
| 集成测试 | URLProtocol Mock SSE：正常流、usage、reasoning、空 delta、[DONE] 缺失、401/429/断流/取消/上下文超限；`stream_options` 与采样参数降级；草稿与重试状态机；备份 roundtrip（含变体/软删除/草稿）；编辑截断事务 | L1 起 |
| Golden 快照 | 关键场景的完整 system 与 API messages：单角色、多角色、旁白、预设全开/部分关、世界书命中/裁剪/常驻、记忆注入、编辑后、变体切换后；同时断言稳定区前缀字节级一致 | L1 起（单角色/预设全开），L2 扩充（世界书/覆盖），L4–L5 扩充（多角色/记忆） |
| 预算模拟 | Mock 300 轮，校验永不超 usable、触发压缩、分批增量摘要、revision 链、编辑与切版本失效、快照恢复 | L5 |
| UI 冒烟（独立 workflow，非阻塞） | 关键路径的 XCUITest（可轻量）+ 截图 artifact | L3 起可选，L6 必做 |
| 真机手测 | 每级 `docs/handoff/Lx.md` 清单；L5 的 50 轮脚本；L6 全量路径 | 每级 |
| Live smoke（可选） | 独立 `workflow_dispatch` workflow，用 GitHub Environment + Secrets 调一次 `/models` 与极短请求；不进 push 触发 | L1 起可选 |

测试数据与隐私：仓库内 fixture 不含真实 Key、真实个人对话；演示卡与测试对话均为原创虚构。CI 日志关闭请求体/响应体完整打印（避免用户对话/Key 泄露到公开日志）。

---

## 17. 风险与应对

| 风险 | 影响 | 应对 |
|---|---|---|
| GitHub runner 无 Xcode 27 / 无 iPhone 17 Pro 模拟器 | L0 构建失败或测试目标不存在 | L0 先探测并固定 Xcode/runner/模拟器名称；必要时 setup-xcode 指定版本 |
| 全能签重签后 Keychain / App 容器异常 | 无法启动或 Key 丢失 | L0 Keychain 自检；不申请额外 entitlements；备份提示；不依赖 Keychain 存非密钥数据 |
| 自定义 OpenAI-compatible 端点差异大 | 拉模型/流式/usage 失败 | 最小请求体；`stream_options` 自动降级；手动模型 ID；错误可行动；不自动重试计费请求 |
| 用户手填上下文窗口偏大 | 服务端返回上下文超限 | 错误提示 + 发送前预算 + 便宜模型建议；上下文窗口在模型配置中显眼可改 |
| 模型输出无中文引号 | 台词不上色 | 基础契约 + 最终指令要求；无引号时全部按叙述，不猜测；可在预设里加强（用户自定义） |
| 世界书/故事卡过长 | 挤爆小模型上下文 | 导入预估 token 警告；世界书 20% 预算按优先级裁剪；Prompt 预览显示跳过项 |
| 多角色泄露秘密 | 防全知失效 | 上下文隔离（角色只拿自己 sheet；世界书 visible_to；旁白只读公开）；Golden 测试断言 system 不含他人 secret |
| 记忆摘要失败或陈旧 | 失忆或“假记忆” | 失败不写库、不阻塞、可重试；revision 按 seq 失效；编辑/快照恢复测试 |
| 用户编辑早期消息后记忆错位 | 剧情矛盾 | 编辑前快照；删除 as_of/source ≥ S 的记忆；恢复快照连 memory 与 next_seq 一起恢复 |
| Token 估算不准 | 预算误判/费用显示偏差 | 估算只用于预算，保守上界；展示标“估算”；服务商 usage 为准；费用脚注 |
| 侧载证书过期/更换丢数据 | 数据不可恢复 | L3 起备份；设置显示上次备份时间；README 提醒换证书前备份；备份不含 Key |
| 流式高频写库/重绘卡顿 | 长对话卡顿 | 节流落库；只更新最后一条消息；LazyVStack；L6 Instruments 检查 |
| 公开仓库泄露隐私 | 日志/密钥 | 无硬编码 Key；CI 不打印完整请求/响应；隐私说明；Secrets 仅 optional live smoke |
| 范围膨胀 | 延期/每级调试面过大 | 7 级拆分（L1 刻意合并为核心体验级）；非目标清单；修复不夹带新功能；改进池后置 |
| **R1** 覆盖安装换证书/被清容器导致数据全丢 | 全部会话与故事卡丢失 | 诊断页显示"上次备份时间"；交接文档"升级前检查"；设置 → 数据 → 导出备份两步可达；升级前固定提示 |
| **R2** 重签后 Keychain 读不到（签名团队前缀变化） | 全部 API 突然 401，误以为服务商故障 | Provider 显示"Key 需重新填写（可能因重新签名导致）"；批量重填入口；绝不把 Key 降级写入 DB/UserDefaults |
| **R3** 坏迁移损坏数据库 | 全部数据不可用 | O3 迁移前副本 + 自动回滚 + 数据修复页（恢复副本 / 导入备份）；每次迁移有失败注入测试 |
| **R4** 流式重绘卡顿（每 token 全量重解析着色） | 长回复输入卡、掉帧 | 流式按 8–12fps 合并刷新、只重解析最后一段、结束后整段重排；L6 Instruments/长回复实测 |
| **R5** 公开仓库 Actions 被 fork PR 滥用或供应链风险 | 额度被刷 / Secrets 泄露 | `permissions: contents: read`；不用 `pull_request_target`；Secrets 只在 `workflow_dispatch` 的 live smoke；依赖 exact 锁定 |
| **R6** 用户把上下文上限填得比真实大 | 服务端 400 context length | 首次命中时错误条给"上下文上限减半并重试"（用户点击才发） |
| **R7** 预设/提示词悄悄改动导致体验漂移 | 误判模型变笨 | `prompt_fingerprint` + `preset_library_version` + `CHANGELOG` + 诊断页可见 |

---

## 18. 相对原始需求的改进（专业建议）

这些已经融入方案，不是额外加功能：

1. **把“防全知”从提示词升级为三层闸门**：上下文隔离（他人秘密不进 prompt）+ 世界书 `visible_to` + 提示词预设。提示词会被模型忽略，上下文隔离不会。
2. **一次只演一个角色**：看似比“一次写多角色台词”贵，但换来口吻稳定、可归因、可严格防全知；每轮仍只有一次调用。
3. **场景共享、秘密隔离**：同一场对话公开共享，角色私密只进本人提示词；不做私聊共享记忆，避免复杂且易泄漏的“谁知道什么”矩阵。
4. **唯一 system + 交替历史**：把多条角色消息合并成 assistant 块，兼容要求严格交替的服务商（如部分推理模型/代理），同时利好吃前缀缓存。
5. **编辑前自动快照 + 撤销**：即使你选了 A，也建议保留一次性安全网。编辑早期消息是长对话最大数据风险点（历史、记忆、seq 全部会动）。
6. **记忆采用 revision 而非单条可变摘要**：每个摘要绑定 `as_of_sequence`；编辑后按 seq 失效，自然避免“摘要里还留着被删剧情”。
7. **三层记忆而非只做“摘要”**：状态（谁在哪、关系、线索）+ 连续前情 + 可检索事实/片段；状态短而稳，recap 保连贯，retrieval 补细节。只做一份摘要会两头不讨好：短了失忆，长了费 token。
8. **整理模型可单独配置**：摘要不需要用最贵的聊天模型；这是最直接的省钱杠杆。
9. **触发式压缩而非每轮总结**：达到 70% 预算才整理，每轮不多花一次调用；最小 8 条未压缩消息、保留最近 4–6 条原文，避免频繁整理。
10. **用量账本不随消息删除而回滚**：被重生成/删除的回复也花过钱；总账必须真实。估算和实测必须分开标注。
11. **故事卡导入的“冻结快照”与错误路径**：替换/更新故事卡不影响旧对话；校验错误给路径，不导入半截数据。
12. **Prompt 预览 + 世界书命中调试**：让“预设有没有生效、为什么这轮花了这么多 token、哪条世界书被跳过”可见，而不是玄学调 prompt。
13. **Apple 单强调色与角色色的职责分离**：界面只用 Action Blue；角色声音色只染内容层，并且名字始终可见，避免为了“多角色颜色”把界面做成调色盘。
14. **对话色只染台词、不染叙述**：保留截图的“橙色对白 + 黑色叙述”节奏，同时用 speaker 行补足截图缺失的说话人信息；颜色不是唯一识别方式。
15. **不自动重试聊天请求**：聊天是计费请求，断流后自动重试可能双扣；只允许 `stream_options` 这类未产生内容前的参数降级重试一次。
16. **ATS 仅放行局域网 HTTP**：满足 Ollama 等本地模型，又不把公网明文 Key 暴露出去。
17. **推理模型兼容**：`reasoning_content` 单独存储/折叠展示、不回传历史，避免浪费 token 与协议报错。
18. **把“故事卡备注正文”排除在提示词外**：frontmatter 才是机器契约，Markdown 正文只给人看；避免作者笔记悄悄烧 token 或污染角色。
19. **多角色 `@别名` 前缀自动去除**：减少点击成本，又保持消息正文干净；匹配不到时当普通文本，不吞用户内容。
20. **CI 不使用真实 Key 也能验证核心逻辑**：Mock SSE + Golden Prompt + 300 轮预算模拟，公开仓库日志不泄露对话；真实体验由真机验收。

---

## 19. v1.1 方向与明确排除（2026-12-28 评审定稿）

> 原“改进池”已按用户确认重写：只有 §19.1 三项是已采纳的 v1.1 方向（**v1 不实现**）；其余曾记录的候选与评审新增候选一律进 §19.2，**任何级别不得实现**。若未来改变主意，必须先改本文档并升版本，实现 AI 不得自行加回。

### 19.1 v1.1 方向（已采纳，v1 不做；L6 之后再拆 L7+）

建议实现顺序：① → ② → ③（依赖逐项增加）。

1. **会话回溯为独立分支（fork）**：从任意一条消息"从这条另开会话"。新 `conversations` 行：复制 `story_snapshot_json`、cast、active_speaker、模型/采样覆盖；复制 `seq ≤ cutoff` 的消息（连同其 `message_variants`、`bookmarked_at`、`prompt_fingerprint`）；不复制草稿；`next_seq` 从 `max(seq)+1` 继续；记忆取 `as_of_sequence ≤ cutoff` 的最新有效 revision 链与 `source_sequence ≤ cutoff` 的 facts/episodes（手动 facts 保留，由用户自行清理）；新会话标题追加"（分支）"；原会话完全不受影响；用量事件不复制（总账唯一）。验收要点：分支后编辑原会话不影响分支；分支内继续聊天正常压缩；seq 无复用。
2. **角色知情账本（防全知延伸到长对话记忆）**：`memory_facts` 增 `known_by_json`（角色 id 数组；NULL=公开）与 `told_at_sequence`。整理模型输出 `new_facts[].known_by`（缺省=公开，仅当整理提示明确该事实是私下获知时填角色）；注入时按当前发言者过滤：公开 facts + `known_by` 含当前发言者的 facts；旁白只取公开；pinned 公开事实永远注入，pinned 私有事实只在本人视角注入。用户可在记忆面板改 `known_by`；需 schema 迁移与备份版本升级。验收要点：A 私下获知的事实，切到 B/旁白时 golden prompt 中不出现；编辑使 `told_at_sequence ≥ S` 的私有事实失效。
3. **状态栏变量（状态栏）**：故事卡可选 `status_fields`（≤8 个，`key/label/type: number|text|enum/initial/min/max/step/options/visible_to`），聊天页顶部可折叠展示，可手动编辑与"锁定"（锁定字段整理不得改）；整理输出 `state_updates` 只允许已定义字段、数值单次变化幅度受限（实现时定，建议 ≤1 或 ≤总量 10%）；读取时并入提示词的易变区（不破坏稳定区缓存）；故事卡规范新增可选字段（向后兼容，文档升 revision）。验收要点：字段越界拒绝、锁定字段不被整理修改、未定义字段忽略、Prompt 预览可见。

---

### 19.2 明确排除（用户确认非需求，**任何级别不得实现**）

- **语音与多媒体**：语音朗读/TTS、语音输入、通话、图片生成、视频、角色立绘/背景图、自定义字体与主题商店。
- **故事卡创作**：故事卡可视化编辑器、故事卡版本更新/同步与字段 diff、SillyTavern V2/V3 导入器或离线转换器、PNG/JSON 角色卡、正则世界书、递归触发/冷却、向量检索与嵌入。
- **会话玩法**：行动建议（AI 给 3 条回复/行动选项）、AI 导演/自动轮流/自动群聊、角色私聊与"谁知道什么"矩阵、多分支并存时间线、自动生成会话标题、消息点赞点踩、提示词 A/B 对比与输出质量统计、长图/图片分享。
- **备份与数据**：单会话导入/导出（Markdown 导出保留，属现有范围）、自动定时备份、备份加密、WebDAV/云盘同步、导入合并模式、iCloud 同步、多设备、跨会话长期记忆。
- **用量**：用量图表、CSV 导出、月度预算提醒、价格在线同步/账单对账/汇率换算。
- **平台与商业化**：iPad、横屏专门布局、Mac Catalyst、Android/Web、账号体系、社区/广场/故事卡市场、在线分享链接、Widget、Live Activity、App Intents/快捷指令、通知推送、后台常驻整理、App Extension、Watch、内购、App Store 上架/TestFlight。

---

## 20. L0 启动前最终确认（默认按此执行）

- Bundle ID：`com.qingliao.roleplay`；产品名 `QingLiao`；显示名 `轻聊`。
- 最低 iOS 17.0；仅 iPhone、竖向；公开仓库。
- 是否允许仓库使用 MIT License（无异议默认加，便于说明复用边界；不加也可）。
- 演示卡《雾港茶馆》使用 `docs/storycard-v1.md §9` 原文；第二张单角色卡由实现者原创。
- L0 范围已按 v1.1 扩展为：**SwiftUI 壳 + 诊断页（O1）+ 日志环（O2）+ 版本可辨识（O4）+ CI 加固与动态模拟器（O5/O6）+ `CHANGELOG.md` + 带"升级前检查"头的 handoff**；不含 API/DB/故事卡/聊天。
- 实现 L0 时先探测并固定：可用 Xcode 版本与路径、runner 镜像、可用 iPhone 模拟器；结果写进 workflow 注释与 `docs/handoff/L0.md`。
- v1.1 方向（§19.1 三项）与明确排除（§19.2）已确认；实现任何级别都不得提前做、也不得加回排除项。
- L0 成功后，用户提供实际下载安装反馈（含任意报错截图或诊断页复制文本）；确认链路后才开始 L1。

### 20.1 2026-12-31 讨论定稿（v1.2）

- **多角色**：一次只演一个角色，用户点选或用 `@别名` 指定；旁白可选；不做 AI 自动轮流接话。已确认。
- **分级**：按 §13 的 v1.2 修订执行——L1 即交付最小可玩闭环（内置示例卡 + 8 条预设默认全开、可开关、可自定义 + 单角色沉浸对话 + Prompt 只读查看），总级数 7 级（L0–L6）。
- **故事卡**：只做 `storycard/v1`；不兼容 SillyTavern，不做导入器/离线转换器（已列入 §19.2“故事卡创作”排除项）。
- **预设**：8 条内置默认全开、只读、可开关；支持自定义预设（增删改排序、宏、复制为自定义、恢复默认）。
- **当前状态**：L0 代码与文档已就位（v0.1.0），尚未在 CI 真实编译；待用户推送仓库、首次 Actions 出包并真机验收 L0 后，按新 L1 范围开工。
