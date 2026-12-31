import XCTest
@testable import QingLiao

final class PromptBuilderTests: XCTestCase {

    // MARK: - 夹具

    private func loadTeaHouse() throws -> StoryCard {
        let urls = Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: nil) ?? []
        let url = try XCTUnwrap(urls.first { $0.lastPathComponent.contains("mist-harbor") }, "缺少内置示例卡 mist-harbor-tea-house.md")
        let raw = try String(contentsOf: url, encoding: .utf8)
        let result = StoryCardParser.parse(markdown: raw)
        return try XCTUnwrap(result.card, "示例卡应能解析：\(result.errors.map { $0.line })")
    }

    private func builtinPresets() -> [Preset] {
        PresetLibrary.loadBuiltins().map { PresetLibrary.makePreset(from: $0) }
    }

    private func openingHistory(_ card: StoryCard) -> [PromptHistoryItem] {
        let opening = card.openings[0]
        return opening.messages.enumerated().map { index, message in
            PromptHistoryItem(seq: index + 1, speaker: message.speaker, content: message.content)
        }
    }

    private func build(
        card: StoryCard,
        speaker: SpeakerRef,
        history: [PromptHistoryItem],
        presets: [Preset]? = nil,
        cast: [String]? = nil
    ) -> BuiltPrompt {
        let request = PromptRequest(
            card: card,
            speaker: speaker,
            cast: cast ?? card.openings[0].scene.present,
            history: history,
            presets: presets ?? builtinPresets(),
            contextWindow: 32_768,
            maxOutputTokens: 2_048,
            modelID: "test-model",
            samplingSignature: "t=-&p=-&pp=-&fp=-&s=-&max=2048&ctx=32768"
        )
        return PromptBuilder.build(request)
    }

    private func userItem(_ seq: Int, _ text: String) -> PromptHistoryItem {
        PromptHistoryItem(seq: seq, speaker: "user", content: text)
    }

    // MARK: - 角色与知识隔离

    func testChenPromptContainsOwnSecretButNotOthers() throws {
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "掌柜的，来壶茶。"))
        let prompt = build(card: card, speaker: .character("chen"), history: history)

        XCTAssertTrue(prompt.system.contains("陈掌柜"))
        XCTAssertTrue(prompt.system.contains("他不想让任何外来人靠近后巷"), "陈掌柜自己的 secret 应注入")
        XCTAssertFalse(prompt.system.contains("藏在柴房"), "阿蘅的 secret 不能进陈掌柜的提示词")
        XCTAssertTrue(prompt.system.contains("阿蘅（茶馆跑堂）"), "其他在场角色只给名字与身份")
        XCTAssertFalse(prompt.system.contains("## 秘密（只有你自己知道，绝不能让其他角色或旁白知道）\n她夜里偷偷"), "不能出现阿蘅的秘密块")
    }

    func testAhengNeverSeesChenSecretOrLedgerEntry() throws {
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "后巷第三块青石板下面有什么？"))
        let prompt = build(card: card, speaker: .character("aheng"), history: history)

        XCTAssertTrue(prompt.system.contains("她夜里偷偷把一只受伤的白色水鸟藏在柴房"), "阿蘅自己的 secret 应注入")
        XCTAssertFalse(prompt.system.contains("油布包着"), "陈掌柜的 secret 不能进阿蘅的提示词")
        XCTAssertFalse(prompt.system.contains("账册记着十七年前"), "chen-ledger 条目不可见，不能注入")
        let ledgerHit = prompt.hits.first { $0.id == "chen-ledger" }
        XCTAssertEqual(ledgerHit?.state, "invisible")
    }

    func testNarratorReadsOnlyPublicWorldbook() throws {
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "后巷第三块青石板下面有什么？"))
        let prompt = build(card: card, speaker: .narrator, history: history)

        XCTAssertFalse(prompt.system.contains("# 当前角色"), "旁白不应有角色设定块")
        XCTAssertFalse(prompt.system.contains("油布包着"), "旁白不能看到任何角色 secret")
        XCTAssertFalse(prompt.system.contains("她夜里偷偷"), "旁白不能看到任何角色 secret")
        XCTAssertTrue(prompt.system.contains("现在以旁白身份描写场景"), "旁白版最终指令")
        XCTAssertEqual(prompt.hits.first { $0.id == "chen-ledger" }?.state, "invisible")
    }

    // MARK: - 世界书

    func testKeywordHitEntersSystemOnlyForVisibleSpeaker() throws {
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "后巷第三块青石板下面有什么？"))

        let chen = build(card: card, speaker: .character("chen"), history: history)
        XCTAssertEqual(chen.hits.first { $0.id == "tea-house-rules" }?.state, "hit")
        XCTAssertTrue(chen.system.contains("归潮茶馆只做夜茶"), "命中条目进入 system")
        XCTAssertEqual(chen.hits.first { $0.id == "chen-ledger" }?.state, "hit", "关键词完整命中 chen-ledger")
        XCTAssertTrue(chen.system.contains("只有陈掌柜知道"), "命中导演条目进入 system")

        let aheng = build(card: card, speaker: .character("aheng"), history: history)
        XCTAssertEqual(aheng.hits.first { $0.id == "tea-house-rules" }?.state, "hit")
        XCTAssertFalse(aheng.system.contains("只有陈掌柜知道"), "阿蘅视角不能看到 chen-ledger")
    }

    func testUnrelatedMessageDoesNotHitPrivateEntries() throws {
        // 开场旁白本身含“后巷/住店”，会命中公开条目；这里只验证未提及的条目（尤其是私有条目）不会进入 system。
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "今晚的雨真大。"))
        let prompt = build(card: card, speaker: .character("chen"), history: history)

        // 对陈掌柜而言 chen-ledger 是“可见但未命中”，不会出现在 hits 里（nil 或 skipped 均可），更不应注入 system。
        XCTAssertNotEqual(prompt.hits.first { $0.id == "chen-ledger" }?.state, "hit")
        XCTAssertNotEqual(prompt.hits.first { $0.id == "tide-lore" }?.state, "hit")
        XCTAssertFalse(prompt.system.contains("只有陈掌柜知道"), "未命中关键词的条目不应注入")
        XCTAssertFalse(prompt.system.contains("雾港每逢大潮"), "未命中关键词的条目不应注入")
    }

    // MARK: - 稳定区与指纹

    func testStablePrefixAndFingerprintStayEqualAcrossTurns() throws {
        // 去掉关键词条目，只留一条常驻世界书：两轮都不命中任何易变内容，才能断言稳定区与指纹完全一致。
        var card = try loadTeaHouse()
        card.worldbook = [StoryWorldbookEntry(
            id: "const-lore",
            title: "潮声旧说",
            keys: [],
            excludeKeys: [],
            constant: true,
            priority: 50,
            position: .setting,
            visibleTo: [],
            content: "雾港人相信潮声会数人。"
        )]
        let presets = builtinPresets()
        var turn1 = openingHistory(card)
        turn1.append(userItem(3, "你好。"))
        let first = build(card: card, speaker: .character("chen"), history: turn1, presets: presets)

        var turn2 = turn1
        turn2.append(PromptHistoryItem(seq: 4, speaker: "chen", content: "“客官，坐。”"))
        turn2.append(userItem(5, "再来一壶。"))
        let second = build(card: card, speaker: .character("chen"), history: turn2, presets: presets)

        let prefix1 = String(first.system.prefix(first.stablePrefixCharacterCount))
        let prefix2 = String(second.system.prefix(second.stablePrefixCharacterCount))
        XCTAssertEqual(first.stablePrefixCharacterCount, second.stablePrefixCharacterCount)
        XCTAssertEqual(prefix1, prefix2, "稳定区前缀必须逐字节一致（吃前缀缓存）")
        XCTAssertEqual(first.fingerprint, second.fingerprint, "未改设置时连续两轮指纹必须相同")
        XCTAssertTrue(first.system.contains("雾港人相信潮声会数人"), "常驻世界书在稳定区")
        XCTAssertGreaterThan(first.stablePrefixCharacterCount, 200)
        XCTAssertGreaterThan(first.budget.usable, 0)
        XCTAssertEqual(first.budget.usable, 32_768 - 2_048 - 64)
    }

    func testDisablingPresetRemovesTextAndChangesFingerprint() throws {
        let card = try loadTeaHouse()
        var presets = builtinPresets()
        var history = openingHistory(card)
        history.append(userItem(3, "你好。"))

        let all = build(card: card, speaker: .character("chen"), history: history, presets: presets)
        XCTAssertTrue(all.system.contains("空气仿佛凝固"), "反八股预设默认开启")

        if let index = presets.firstIndex(where: { $0.id == "builtin.anti_formula" }) {
            presets[index].enabledGlobally = false
        }
        let partial = build(card: card, speaker: .character("chen"), history: history, presets: presets)
        XCTAssertFalse(partial.system.contains("空气仿佛凝固"), "关闭预设后对应段应消失")
        XCTAssertEqual(partial.enabledPresetIDs.count, all.enabledPresetIDs.count - 1)
        XCTAssertNotEqual(all.fingerprint, partial.fingerprint, "改预设后指纹必须改变")
    }

    // MARK: - 结构

    func testMessagesAlternateAndMergeCharacterTurns() throws {
        let card = try loadTeaHouse()
        var history = openingHistory(card)
        history.append(userItem(3, "掌柜的。"))
        history.append(PromptHistoryItem(seq: 4, speaker: "chen", content: "“您坐。”"))
        history.append(PromptHistoryItem(seq: 5, speaker: "aheng", content: "“哎呀，客官这边请。”"))
        history.append(userItem(6, "谢谢。"))

        let prompt = build(card: card, speaker: .character("chen"), history: history)
        XCTAssertEqual(prompt.messages.map { $0.role }, ["system", "assistant", "user", "assistant", "user"])
        XCTAssertTrue(prompt.messages[1].content.contains("旁白："))
        XCTAssertTrue(prompt.messages[1].content.contains("陈掌柜："))
        XCTAssertTrue(prompt.messages[3].content.contains("陈掌柜：“您坐。”"))
        XCTAssertTrue(prompt.messages[3].content.contains("阿蘅：“哎呀，客官这边请。”"))
        XCTAssertEqual(prompt.messages[0].content, prompt.system)
    }

    func testCustomPresetMacrosAndOrder() throws {
        let card = try loadTeaHouse()
        var presets = builtinPresets()
        let custom = PresetLibrary.makeCustom(
            title: "自定义规则",
            content: "{{char}} 对 {{user}} 说话时，记得提到《{{story}}》；{{unknown}} 保持原样。",
            category: "规则",
            sortOrder: 1
        )
        presets.append(custom)
        var history = openingHistory(card)
        history.append(userItem(3, "你好。"))
        let prompt = build(card: card, speaker: .character("chen"), history: history, presets: presets)

        XCTAssertTrue(prompt.system.contains("陈掌柜 对 沈砚 说话时，记得提到《雾港茶馆》；{{unknown}} 保持原样。"))
        let builtinIndex = try XCTUnwrap(prompt.system.range(of: "## 防全知"))
        let customIndex = try XCTUnwrap(prompt.system.range(of: "## 自定义规则"))
        XCTAssertLessThan(builtinIndex.lowerBound, customIndex.lowerBound, "自定义预设排在内置之后")
    }

    func testTokenEstimatorBasicSanity() {
        XCTAssertGreaterThan(TokenEstimator.estimate("你好，世界"), 0)
        XCTAssertGreaterThan(TokenEstimator.estimate("hello world"), 0)
        XCTAssertEqual(TokenEstimator.estimate(""), 0)
        XCTAssertGreaterThan(TokenEstimator.estimate("这是一段比较长的中文文本，用来估算 token 数量。"), TokenEstimator.estimate("短"))
    }
}
