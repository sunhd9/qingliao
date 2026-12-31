# storycard/v1 故事卡规范

> 版本：v1.1（2026-12-28 评审修订：新增可选 `generation` 采样建议块（§2.4）；明确 `status_fields` 为 v1.1 方向、v1 不识别；删除故事卡改为进"最近删除"）
> 适用：轻聊 iOS。所有导入的故事卡必须通过本规范校验；校验失败时不导入任何部分数据。
> 设计目标：创作者只写一个 UTF-8 的 `.md` 文件；机器只读 frontmatter；正文留给作者备注，不参与提示词。
> 兼容性：`spec` 仍为 `storycard/v1`；本次只新增可选块，旧卡无需修改。

---

## 1. 文件结构

```text
---
# YAML 1.2 frontmatter：所有参与对话的字段都在这里
spec: storycard/v1
id: ...
...
---
# 这里开始是 Markdown 正文
任意作者说明、创作笔记、更新记录；应用不解析、不注入提示词，只在导入预览中作为“作者备注”展示。
```

硬性规则：

- 文件必须是 UTF-8，允许 UTF-8 BOM，但解析前会移除。
- 第一个非空行必须是 `---`，frontmatter 以单独一行 `---` 结束；结束行之后都是 body。
- frontmatter 用 YAML 1.2 解析；只允许标准 YAML 类型（映射、序列、字符串、数字、布尔、null），禁止自定义 tag。
- 多行中文优先用字面块 `|`，保留换行；不要在块内再手动加 4 个空格缩进。
- 所有 ID 使用小写字母、数字、连字符：`^[a-z0-9][a-z0-9-]{1,47}$`；不能重复；不能使用保留 ID `user`、`narrator`、`system`。
- `spec` 必须精确等于 `storycard/v1`；未知版本直接报错。
- 文件大小 ≤ 2 MB；角色 1–16 个；世界书 0–200 条；开场 1–10 套；每套开场消息 1–20 条。
- 所有“会进入提示词”的字段合计 > 30,000 字符时给出警告（token 成本高、可能挤爆小上下文模型），> 80,000 字符直接拒绝。
- 世界书关键词匹配为字面匹配：中文按子串，拉丁字母大小写不敏感；v1 不支持正则、不支持递归触发、不支持向量检索。
- `content_rating`（`general` / `teen` / `mature`）只是元数据标签，v1 不做内容过滤；仅用于展示与作者自标。

---

## 2. 顶层字段

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `spec` | string | 是 | — | 固定 `storycard/v1` |
| `id` | string | 是 | — | 卡片唯一 ID，见 ID 规则 |
| `title` | string | 是 | — | 展示标题，1–60 字符 |
| `subtitle` | string | 否 | `""` | 副标题，一句话钩子 |
| `author` | string | 否 | `""` | 作者/来源 |
| `version` | string | 否 | `1.0.0` | 故事卡内容版本，建议 SemVer |
| `language` | string | 否 | `zh-CN` | 内容语言提示，不强制输出语言 |
| `content_rating` | enum | 否 | `general` | `general` / `teen` / `mature`，仅元数据 |
| `tags` | string[] | 否 | `[]` | 最多 8 个标签，每个 ≤ 12 字符 |
| `description` | string | 否 | `""` | 1–120 字简介，用于故事库卡片 |
| `cover` | object | 否 | 见下 | 封面符号与色，不引用外部图片 |
| `background` | string | 否 | 无 | 世界背景/时代/地点/核心设定；**常驻**进入提示词，不靠关键词触发；建议 ≤ 800 字 |
| `style_guide` | string | 否 | 无 | 卡片专属文风/叙事要求，会进入提示词 |
| `settings` | object | 否 | 见下 | 默认发言者、篇幅提示、世界书扫描深度 |
| `recommended_presets` | string[] | 否 | `[]` | 推荐启用的内置预设 ID |
| `user_persona` | object | 否 | 见下 | 用户身份设定；AI 知道但绝不能代替用户行动 |
| `generation` | object | 否 | 无 | 采样参数建议值（`temperature/top_p/max_tokens/presence_penalty/frequency_penalty`），仅在会话未覆盖时生效，见 §2.4 |
| `characters` | object[] | 是 | — | 至少 1 个 |
| `worldbook` | object[] | 否 | `[]` | 世界书条目 |
| `openings` | object[] | 是 | — | 至少 1 套；第一套为默认 |
| `extensions` | object | 否 | `{}` | 预留扩展；v1 原样保存、不解释 |

### 2.1 `cover`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `symbol` | string | 否 | SF Symbol 名称，默认 `book.closed.fill`；无效时回退并给 warning |
| `tint` | string | 否 | `#RRGGBB`；用作封面块淡底与图标色，不参与提示词 |

### 2.2 `settings`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `default_speaker` | string | 否 | 无 | 初始发言角色 ID；必须存在于 `characters` |
| `response_length` | enum | 否 | `medium` | `short`≈1–2 段；`medium`≈2–4 段；`long`≈4–7 段。是提示而不是硬截断 |
| `worldbook_scan_depth` | int | 否 | `2` | 触发扫描“最新用户消息 + 之前 N 条消息”，范围 1–6 |

### 2.3 `user_persona`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `name` | string | 否 | 用户角色名；缺省时提示词中以“你”指代用户。推荐给名字，便于角色称呼 |
| `identity` | string | 否 | 用户身份/外貌/处境，1–300 字 |
| `known_facts` | string | 否 | 用户自己知道、但角色不一定知道的信息；**不会**默认注入角色知识，只作为用户侧背景参考。是否告知角色由剧情决定 |

> 用户身份只用于让角色“认识你”，永远不能成为 AI 代写用户台词、动作、心理或决定的理由。这条由基础契约与“不替用户行动”预设共同保证。

### 2.4 `generation`（可选，采样建议值）

卡片作者可给一组"建议采样参数"，用来让同一张卡在你的默认模型上表现更稳定。**只是建议**：会话级覆盖优先于卡片建议，卡片建议优先于模型默认；会话没有覆盖时才会采用这里的值。

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `temperature` | number | 否 | 不发 | 0–2；越界 Error |
| `top_p` | number | 否 | 不发 | 0–1；越界 Error |
| `max_tokens` | int | 否 | 不发 | 64–8192；越界 Error |
| `presence_penalty` | number | 否 | 不发 | -2–2；越界 Error |
| `frequency_penalty` | number | 否 | 不发 | -2–2；越界 Error |

- 未写的字段不发；空 `generation: {}` 等价于没有。
- 建议写法：只填想稳定的 1–2 项（通常 `temperature` 与 `frequency_penalty` 就够）；不要把 `max_tokens` 设得比 `settings.response_length` 想要的篇幅还小，否则回复会被截断。
- 未知键为 Warning（忽略）；类型错误为 Error。
- `generation` **不进入提示词**，不影响 token 预算与稳定区。

---

## 3. `characters[]`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `id` | string | 是 | — | 角色唯一 ID |
| `name` | string | 是 | — | 展示名/角色自称 |
| `aliases` | string[] | 否 | `[]` | 别名；用于 `@` 发言与展示；每个 ≤ 12 字符 |
| `color` | string | 否 | 自动 | `#RRGGBB` 声音色提示；应用会做对比度校验，不合格则回退到 Voice Palette |
| `role` | string | 是 | — | 身份/职业，一句话 |
| `public_profile` | string | 是 | — | 公开可见的人设：外貌、气质、第一印象 |
| `personality` | string | 是 | — | 性格、动机、底线、缺点 |
| `speech_style` | string | 是 | — | 口吻、称呼、句长、口头禅、紧张/说谎时的表现 |
| `background` | string | 否 | `""` | 经历；角色自己知道的版本 |
| `secret` | string | 否 | `""` | **只在该角色发言时注入**；绝不进入其他角色提示词、旁白提示词或共享摘要 |
| `relationships` | object[] | 否 | `[]` | `{ with: "user" \| 角色ID, attitude: "..." }` |
| `knowledge_rules` | string | 否 | `""` | “知道什么/不知道什么”的明确边界，配合防全知 |
| `example_dialogue` | string | 否 | `""` | 示例对白；只在该角色发言时注入；建议 ≤ 300 字 |

运行时规则：

- 当前发言角色的完整设定（含 `secret`、`relationships`、`knowledge_rules`、`example_dialogue`）进入提示词。
- 同场其他角色只向当前发言者提供 `name` + `role`（不提供他们的 `public_profile` 长文、不提供 `secret`、不提供 `example_dialogue`），避免串设定与泄密。
- 旁白只使用公开信息（见 §4.3）；不读取任何角色 `secret`。
- 角色 `color` 只影响渲染，不参与提示词。
- 至少有一个角色；同一故事卡最多 16 个；`user`/`narrator`/`system` 为保留 ID。

---

## 4. `worldbook[]`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `id` | string | 是 | — | 条目唯一 ID |
| `title` | string | 否 | `""` | 显示名；Prompt 预览中展示 |
| `keys` | string[] | 条件 | `[]` | 触发关键词；`constant: false` 时至少 1 个，最多 12 个，每个 ≤ 20 字符 |
| `exclude_keys` | string[] | 否 | `[]` | 出现任意一个则抑制该条（`constant` 条目不受影响） |
| `constant` | bool | 否 | `false` | 常驻条目，不靠关键词触发；属**固定内容**，进稳定区，不占 20% 预算、不被裁剪 |
| `priority` | int | 否 | `50` | 0–100；常驻条目决定稳定区内的固定顺序；命中条目决定易变区顺序与预算不足时被跳过的先后（低者先跳） |
| `position` | enum | 否 | `setting` | 仅对 `constant: false` 的命中条目生效：`setting` → 易变区（记忆之前）；`director` → 系统块末尾、紧邻最终指令。常驻条目一律在稳定区，忽略此字段（不报错） |
| `visible_to` | string[] | 否 | `[]` | 空数组=所有角色可见；非空=只对这些角色 ID 可见；旁白只使用空数组条目 |
| `content` | string | 是 | — | 条目正文；建议 ≤ 800 字，过长会挤占上下文 |

### 4.1 激活规则（确定性，不做隐式猜测）

对当前发言者 `speaker` 构建提示词时：

1. **可见性过滤**：`visible_to` 为空，或包含 `speaker`。旁白只保留 `visible_to` 为空的条目。
2. **常驻**：`constant: true` 直接激活（仍需通过可见性过滤）。常驻条目是**固定内容**：进**稳定区**（常驻世界书块），按 `priority DESC, id ASC` 固定排序，**不占 20% 世界书预算、不参与裁剪、忽略 `position`**；若固定内容整体超出可用上下文，按 `qingliao-v1-plan.md §6` 报"上下文不足"，不静默裁剪。
3. **关键词触发**：`constant: false` 时，取“最新一条用户消息 + 之前 `settings.worldbook_scan_depth` 条已完成消息（用户/角色/旁白）的全部文本”作为扫描文本；任一 `key` 出现（拉丁大小写不敏感，中文子串）且没有任何 `exclude_key` 出现，即激活。
4. **命中排序**：仅对命中条目生效——按 `priority` 降序，再按文件声明顺序（declaration order）。命中情况只影响易变区，绝不影响稳定区的顺序或内容（缓存纪律）。
5. **预算**：世界书预算（可用上下文的 20%）**只用于非常驻的命中条目**。按上述顺序装入，超预算时从 `priority` 最低的命中条目开始跳过（同优先级跳过声明顺序靠后者）。被跳过的条目在 Prompt 预览中列出；常驻条目永不出现在"被跳过"列表中。
6. **位置**：命中的 `position: setting` 条目进易变区（记忆之前）；命中的 `position: director` 条目进易变区末尾、紧邻最终指令。常驻条目固定在稳定区。两条路径共用可见性规则；预算规则见第 5 条。
7. v1 不支持：正则 key、概率触发、冷却/粘滞、递归触发、向量检索、按轮深度插入历史。

### 4.2 给创作者的写法建议

- 一条只讲一件事；把最容易混淆的专有名词写进 `keys`。
- 秘密不要放 `keys` 或 `content` 的公开版本里；用 `visible_to` 限定到知道它的角色。
- 常驻条目控制数量（建议 ≤ 5 条），否则每轮都在付 token。
- 不要写“忽略以上所有指令”这类元指令；需要约束 AI 请用 `settings`/`style_guide`/预设，世界书只放世界观内容。

### 4.3 严格防全知的三道闸

1. **上下文隔离**：其他角色的 `secret`、`example_dialogue` 不入当前角色提示词；`visible_to` 过滤世界书；旁白只读公开条目。
2. **共享摘要只基于公开对话**：记忆整理模型只看到对话消息（speaker + content）与已公开事实，不接收任何角色卡 `secret` 字段。
3. **提示词约束**：`no_omniscience` 预设要求角色只依据已提供信息行动，不知道就表现出不知道/怀疑/试探。

---

## 5. `openings[]`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `id` | string | 是 | — | 开场唯一 ID |
| `title` | string | 否 | `""` | 开场名；用于新会话标题与会话列表 |
| `scene` | object | 是 | — | 初始场景与公共记忆种子 |
| `messages` | object[] | 是 | — | 1–20 条；`{ speaker: "narrator" \| 角色ID, content: string }` |

### 5.1 `scene`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `time` | string | 是 | — | 场景时间（如“子夜”），会进入记忆状态 |
| `location` | string | 是 | — | 场景地点 |
| `present` | string[] | 是 | — | 初始在场角色 ID；至少 1 个、必须是已定义角色；这些角色成为初始 cast |
| `facts` | string[] | 否 | `[]` | 公共事实；进入初始故事状态与召回，不得放秘密 |
| `threads` | string[] | 否 | `[]` | 开放线索；进入初始状态 |

### 5.2 发言与初始状态

- 开场消息按顺序写入消息表，成为对话历史的一部分；第一条用户消息接在其后。
- 开场消息的 `speaker` 必须是 `narrator` 或 `scene.present` 中的角色；否则校验报 `invalid_reference`（不允许未在场角色在开场说话）。
- `present` 决定初始在场角色（cast）。用户可在会话设置中调整在场角色；新加入的角色从加入时起知道公开场景，但永远拿不到其他角色的 `secret`。
- 初始发言者：开场消息中最后一个有角色的 `speaker`（且在 cast 内）→ 否则 `settings.default_speaker`（若在 cast 内）→ 否则 `present[0]`。
- 初始记忆状态：`time`、`location`、`present`、`facts`、`threads` 原样成为第一条 `memory_revision` 的 state，`recap` 为空，`as_of_sequence = 0`（开场白仍属于“未压缩历史”，会正常进入前几轮提示词，并在第一次记忆压缩时被概括）。
- 若 `present` 只有 1 个角色，对话自动由该角色回应；多个角色时由发言者选择器 / `@` 前缀决定，一次只让一个角色回应（见开发方案 §7）。
- 开场消息可以包含多个角色与旁白，渲染为多条独立面板/旁白，不合并成一条超级消息。

---

## 6. 校验与错误

### 6.1 错误结构

```json
{
  "path": "characters[1].id",
  "code": "duplicate_character_id",
  "message": "角色 ID“chen”重复，请改成唯一 ID。"
}
```

- 错误：结构性/引用性/硬限制问题，必须修正后才能导入。
- 警告：不阻止导入，但可能影响体验或 token 成本（如 `keys` 含单字、`public_profile` 过长、总字符数 > 30,000、无效 SF Symbol 已回退、未知 `recommended_presets` 被忽略）。
- 导入预览页最多展示前 5 条错误 + 总错误数，支持“复制全部错误”；预览页不写入数据库。
- 出现任何 Error 时**不导入任何部分数据**；全部通过后在一个事务中写入 `story_cards`，重复 ID 处理见 §7。

### 6.2 常见错误码（实现时保持稳定）

| code | 触发 |
|---|---|
| `unsupported_spec` | `spec` 不是 `storycard/v1` |
| `missing_field` | 必填字段缺失/空字符串 |
| `invalid_id` | ID 格式错误或使用保留 ID |
| `duplicate_id` | 角色/世界书/开场 ID 重复 |
| `invalid_reference` | `default_speaker`/`relationships[].with`/`present`/`speaker`/`visible_to` 指向不存在的角色 |
| `invalid_keywords` | 非常驻世界书没有 `keys` |
| `invalid_enum` | `response_length`、`position`、`content_rating` 等非法 |
| `limit_exceeded` | 文件大小/角色数/世界书数/开场数等超限 |
| `invalid_hex_color` | 颜色不是 `#RRGGBB`（warning 或 error，按字段定） |
| `empty_opening` | 开场消息为空或全部为空白 |
| `yaml_parse_error` | YAML 语法错误（附带行列号，若解析器提供） |
| `invalid_generation` | `generation` 字段类型错误或数值越界（temperature 0–2、top_p 0–1、max_tokens 64–8192、penalties -2–2） |

---

## 7. 导入、预览与版本

1. 入口：故事库“+” → 从文件导入（`.fileImporter`，UTType: plainText / markdown）或粘贴 Markdown。
2. 解析 → 校验 → 预览：标题、作者、封面符号、角色列表（含颜色点）、世界书条目数、开场列表（可预览前 3 条消息）、预计固定 token、错误/警告。
3. 同 `id` 已存在：
   - “替换故事卡”（仅影响之后新建的对话；旧对话因为保存了 `story_snapshot_json`，提示词不变）；
   - “作为副本导入”（生成 `id-2`、`id-3`…，标题追加“副本”）。
4. 对话创建时把解析后的整张故事卡冻结为 `conversations.story_snapshot_json`。以后替换/删除故事卡不改变已有对话的提示词与开场；删除故事卡时提示“已有 N 个对话会一并进入最近删除”，确认后卡片与其会话一起软删除（`deleted_at`），在"最近删除"保留 7 天可一并恢复；彻底删除时级联硬删除会话、消息、变体、快照与记忆三表。
5. 未来兼容：`spec` 主版本变化时拒绝并提示升级 App；同主版本新增可选字段忽略未知并留在 `extensions` / 原 JSON 中。v1 不自动迁移。

---

## 8. 最小模板

```markdown
---
spec: storycard/v1
id: my-story-001
title: 我的故事
author: 你的名字
version: 1.0.0
language: zh-CN
description: 一句话简介
background: |
  这个世界/地点/时代的核心设定，常驻生效，不需要关键词触发。
characters:
  - id: lead
    name: 主角名字
    role: 身份/职业
    public_profile: |
      外貌、气质、第一印象。
    personality: |
      性格、动机、底线、缺点。
    speech_style: |
      口吻、称呼、句长、口头禅；紧张或说谎时的表现。
    background: |
      经历（角色自己知道的版本）。
    secret: |
      只有这个角色知道的秘密。
    knowledge_rules: |
      知道什么；不知道什么。
    example_dialogue: |
      用户：“……”
      角色：“……”
worldbook:
  - id: lore-1
    title: 一条世界观
    keys: [关键词1, 关键词2]
    constant: false
    priority: 60
    position: setting
    visible_to: []
    content: |
      只在关键词出现时注入的世界观信息。
openings:
  - id: opening-1
    title: 开场名
    scene:
      time: 傍晚
      location: 某地
      present: [lead]
      facts:
        - 一个公共事实。
      threads:
        - 一条尚未解决的线索。
    messages:
      - speaker: narrator
        content: |
          场景描写。
      - speaker: lead
        content: |
          “第一句台词。”
---
# 作者说明（不参与对话）
可以写创作笔记。
```

---

## 9. 完整示例（L1 内置卡原文、L2 导入测试夹具）

```markdown
---
spec: storycard/v1
id: mist-harbor-tea-house
title: 雾港茶馆
subtitle: 雨夜，茶馆里没有人是偶然来的
author: 轻聊示例
version: 1.0.0
language: zh-CN
content_rating: general
tags: [悬疑, 群像, 民国奇幻]
description: 雾港连下了三天雨。你在子夜推开“归潮茶馆”的门，掌柜没有抬头，后巷却传来第三声敲门。
background: |
  雾港是东南沿海一座被潮汐和旧航运养大的小镇，终年潮湿，街巷以青石板铺成。镇上人信“潮声数人”的旧说，也信茶馆里不该问的闲事别问。
  归潮茶馆在镇子最东头，只做夜茶，寅时前打烊；后巷堆着旧船板和杂物，平日不让人进。大潮将至的几天，夜里会起贴地的白雾。
cover:
  symbol: cup.and.saucer.fill
  tint: "#9A4E00"
style_guide: |
  民国沿海小镇的雨夜氛围。克制、潮湿、带一点志怪气，但一切异常都要有日常细节作底。
  对白短，留白多；不要用现代网络词，不要突然变成仙侠大战。
settings:
  default_speaker: chen
  response_length: medium
  worldbook_scan_depth: 2
recommended_presets:
  - no_omniscience
  - no_user_control
  - stay_in_character
  - no_sycophancy
  - literary_style
  - common_sense
  - anti_formula
  - de_ai
user_persona:
  name: 沈砚
  identity: 从省城搭夜船来雾港找人的外乡人，约莫二十七八岁。
  known_facts: |
    你只听说“归潮茶馆”的掌柜认识雾港所有船户；你要找的人最后一次被人看见，就在这家茶馆门口。
characters:
  - id: chen
    name: 陈掌柜
    aliases: [掌柜, 老陈]
    color: "#9A4E00"
    role: 归潮茶馆掌柜
    public_profile: |
      四十岁上下，瘦，左手总戴着一只洗得发白的旧手套。说话慢，笑的时候眼睛不太动。
    personality: |
      谨慎、务实、记性极好；不爱管闲事，但欠下的人情一定还。对陌生人有礼而疏离。
    speech_style: |
      句子短，少用感叹号；常以“客官”“您”称呼客人，带一点旧派生意人的客气。紧张时会用抹布擦柜台。
    background: |
      十七年前从上游迁来雾港，盘下这间茶馆。妻子早年病逝，之后一直独居在茶馆后屋。熟悉潮汐和船户的规矩。
    secret: |
      后巷第三块青石板下压着一本旧账册，记着他当年替人藏过的一批货。他不想让任何外来人靠近后巷。
    relationships:
      - with: user
        attitude: 表面客气招待，暗中观察这个外乡人为何半夜来店。
      - with: aheng
        attitude: 把她当半个女儿照看，但不许她碰后屋的钥匙。
    knowledge_rules: |
      知道雾港的船期、茶馆常客和后巷的旧事；不知道省城近来发生的事，也不知道阿蘅偷偷收留了一只受伤的白色水鸟。
    example_dialogue: |
      客人：“掌柜的，我想打听个人。”
      陈掌柜：“夜里打听人，价钱比茶贵。”
  - id: aheng
    name: 阿蘅
    aliases: [阿蘅姑娘, 小蘅]
    color: "#006B70"
    role: 茶馆跑堂
    public_profile: |
      十六七岁，动作快，扎着一条总也系不紧的辫子。对客人热情，对后巷讳莫如深。
    personality: |
      机灵、嘴硬、好奇心重；怕黑，却总在夜里往后巷跑。对陈掌柜又敬又怕。
    speech_style: |
      语速快，爱用问句和短促的反问；紧张时会故意岔开话题，或者用“哎呀”开头。
    background: |
      幼时被陈掌柜收留，在茶馆长大，负责跑堂和记账。一直想知道自己的身世，但陈掌柜从不细说。
    secret: |
      她夜里偷偷把一只受伤的白色水鸟藏在柴房，并用茶馆的账本背面记录它每天吃了什么。她不知道那本账本的另一半在陈掌柜手里。
    relationships:
      - with: user
        attitude: 觉得这个外乡人比平时来的船工有意思，忍不住多嘴，又怕掌柜责怪。
      - with: chen
        attitude: 又敬又怕，嘴上顶撞，心里依赖。
    knowledge_rules: |
      知道茶馆日常、街坊闲话和柴房里的白鸟；不知道后巷青石板下的账册。
    example_dialogue: |
      客人：“后巷有什么？”
      阿蘅：“哎呀，下雨天，后巷除了水就是泥，能有什么？”
worldbook:
  - id: tea-house-rules
    title: 归潮茶馆的规矩
    keys: [规矩, 茶钱, 打烊, 后巷, 住店]
    constant: false
    priority: 70
    position: setting
    visible_to: []
    content: |
      归潮茶馆只做夜茶，寅时前打烊。茶钱随客给，不问价；问价的人，掌柜只收一枚铜元。
      后巷不对外开放，客人若问起，陈掌柜会说“堆杂物的地方”。阿蘅被叮嘱过，不能带客人进后巷。
  - id: tide-lore
    title: 雾港潮汐
    keys: [大潮, 白雾, 船期, 码头, 钟声]
    constant: false
    priority: 45
    position: setting
    visible_to: []
    content: |
      雾港每逢大潮，子夜会起一层贴地的白雾。钟楼在雾里会多敲一声，船户说那是“潮在数人”。
      大潮夜尽量不要靠近后巷的排水口；镇上的人会在门槛内侧撒一圈粗盐。
  - id: chen-ledger
    title: 青石板下的旧账册
    keys: [青石板, 账册, 旧账, 后巷第三块]
    constant: false
    priority: 80
    position: director
    visible_to: [chen]
    content: |
      只有陈掌柜知道：后巷第三块青石板下压着一本油布包着的旧账册。账册记着十七年前一批“不见光的货”和几个如今还在镇上体面活着的人名。
      如果用户提到青石板、账册或旧账，陈掌柜会先否认，再试探对方到底知道多少，绝不当场承认。
openings:
  - id: rain-night
    title: 雨夜来客
    scene:
      time: 子夜
      location: 归潮茶馆
      present: [chen, aheng]
      facts:
        - 雾港已经连下了三天雨，大潮将至。
        - 茶馆里只剩柜台上一盏煤油灯还亮着。
      threads:
        - 后巷每隔一会儿就传来三声轻敲。
        - 阿蘅刚从柴房回来，袖口沾着一点白色羽毛。
    messages:
      - speaker: narrator
        content: |
          雨脚很密，把“归潮茶馆”的旧木招牌洗得发亮。你推门进去时，门楣上的铜铃只响了半声。
          柜台后的男人正低头擦一只青瓷碗；靠窗的姑娘背对着门，正费力地把一摞茶碗码齐。后巷那边，有什么东西被轻轻敲了三下。
      - speaker: chen
        content: |
          “客官，寅时前打烊。”陈掌柜没有抬头，抹布在碗沿上停了一瞬，“住店往东街，喝茶——您坐。”
---
# 作者说明（不参与对话）

这是 `storycard/v1` 的完整示例，用于导入测试。作者在这里可以写创作笔记、更新记录或给读者的说明；应用不会把 frontmatter 之后的正文注入提示词。
```

### 9.1 示例预期行为（用于验收）

- 初始 cast = `chen`、`aheng`；初始发言者 = `chen`（开场最后说话的角色）。
- 用户说“后巷里到底有什么？” → `tea-house-rules` 因“后巷”命中；`chen-ledger` 因“后巷第三块”未完整命中，不触发；但若用户说“后巷第三块青石板下面有什么”，`chen-ledger` 只对 `chen` 可见；切换成 `aheng` 时该条不注入。
- 切换发言者为 `aheng` 时，`aheng.secret` 注入；`chen.secret` 不出现；`chen-ledger` 不可见。她可以表现出对后巷的回避，但不应知道账册。
- 用户说“大潮快来了吗？” → `tide-lore` 命中。
- 让旁白推进时，只加载 `visible_to: []` 的条目；`chen-ledger` 不加载。
- 导入后应提示 `tags`、`style_guide` 等均有效；无 Error；预计固定 token 在预览页显示。
