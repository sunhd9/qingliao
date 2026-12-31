import XCTest
@testable import QingLiao

final class StoryCardParserTests: XCTestCase {

    // MARK: - 内置资源

    func testBuiltinDemoCardsParse() throws {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.contains("mist-harbor") || $0.lastPathComponent.contains("rain-night") }
        XCTAssertGreaterThanOrEqual(urls.count, 2, "内置示例卡应以 .md 资源打进 App")

        var cards: [String: StoryCard] = [:]
        for url in urls {
            let raw = try String(contentsOf: url, encoding: .utf8)
            let result = StoryCardParser.parse(markdown: raw)
            XCTAssertTrue(result.errors.isEmpty, "\(url.lastPathComponent) 有错误：\(result.errors.map { $0.line })")
            let card = try XCTUnwrap(result.card)
            cards[card.id] = card
        }

        let teaHouse = try XCTUnwrap(cards["mist-harbor-tea-house"])
        XCTAssertEqual(teaHouse.title, "雾港茶馆")
        XCTAssertEqual(teaHouse.characters.count, 2)
        XCTAssertEqual(teaHouse.worldbook.count, 3)
        XCTAssertEqual(teaHouse.openings.count, 1)
        let opening = try XCTUnwrap(teaHouse.defaultOpening)
        XCTAssertEqual(opening.scene.present, ["chen", "aheng"])
        XCTAssertEqual(teaHouse.initialSpeaker(for: opening), "chen")
        XCTAssertFalse(teaHouse.character(id: "chen")?.secret.isEmpty ?? true)
        XCTAssertEqual(teaHouse.worldbook.first(where: { $0.id == "chen-ledger" })?.visibleTo, ["chen"])

        let bookshop = try XCTUnwrap(cards["rain-night-bookshop"])
        XCTAssertEqual(bookshop.characters.count, 1)
        XCTAssertEqual(bookshop.worldbook.count, 2)
        XCTAssertEqual(bookshop.openings.count, 1)
        XCTAssertTrue(bookshop.worldbook.contains { $0.visibleTo == ["linye"] })
    }

    // MARK: - 合法最小卡

    private let minimalCard = """
    ---
    spec: storycard/v1
    id: my-story-001
    title: 我的故事
    description: 一句话简介
    background: |
      世界观。
    settings:
      default_speaker: lead
    characters:
      - id: lead
        name: 主角
        role: 领路人
        public_profile: |
          外貌。
        personality: |
          性格。
        speech_style: |
          口吻。
        secret: |
          只有主角知道的秘密。
    worldbook:
      - id: lore-1
        title: 世界观一
        keys: [暗号]
        priority: 60
        content: |
          只在关键词出现时注入。
    openings:
      - id: opening-1
        title: 开场
        scene:
          time: 傍晚
          location: 渡口
          present: [lead]
          facts:
            - 一个公共事实。
        messages:
          - speaker: narrator
            content: |
              场景描写。
          - speaker: lead
            content: |
              “走吧。”
    ---
    # 作者说明
    """

    func testMinimalCardIsValid() throws {
        let result = StoryCardParser.parse(markdown: minimalCard)
        XCTAssertTrue(result.errors.isEmpty, "\(result.errors.map { $0.line })")
        let card = try XCTUnwrap(result.card)
        XCTAssertEqual(card.id, "my-story-001")
        XCTAssertEqual(card.characters.first?.secret, "只有主角知道的秘密。")
        XCTAssertEqual(card.worldbook.first?.keys, ["暗号"])
        XCTAssertEqual(card.initialSpeaker(for: card.openings[0]), "lead")
    }

    func testGenerationBlockAccepted() throws {
        let markdown = minimalCard.replacingOccurrences(
            of: "settings:",
            with: "generation:\n  temperature: 0.9\n  max_tokens: 1024\n  frequency_penalty: 0.3\nsettings:"
        )
        let result = StoryCardParser.parse(markdown: markdown)
        let card = try XCTUnwrap(result.card)
        XCTAssertEqual(card.generation?.temperature, 0.9)
        XCTAssertEqual(card.generation?.maxTokens, 1024)
        XCTAssertEqual(card.generation?.frequencyPenalty, 0.3)
        XCTAssertNil(card.generation?.topP)
    }

    // MARK: - 拒绝路径

    func testUnsupportedSpecIsRejected() {
        let markdown = minimalCard.replacingOccurrences(of: "spec: storycard/v1", with: "spec: storycard/v2")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "unsupported_spec" })
    }

    func testMissingTitleIsRejected() {
        let markdown = minimalCard.replacingOccurrences(of: "title: 我的故事\n", with: "")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "missing_field" && $0.path == "title" })
    }

    func testDuplicateCharacterIDIsRejected() {
        let markdown = minimalCard.replacingOccurrences(
            of: "openings:\n",
            with: """
              - id: lead
                name: 复制人
                role: 路人
                public_profile: 无
                personality: 无
                speech_style: 无
            openings:
            """
        )
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "duplicate_id" && $0.path == "characters[1].id" })
    }

    func testInvalidReferenceIsRejected() {
        let markdown = minimalCard.replacingOccurrences(of: "present: [lead]", with: "present: [ghost]")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "invalid_reference" && $0.path == "openings[0].scene.present" })
    }

    func testGenerationOutOfRangeIsRejected() {
        let markdown = minimalCard.replacingOccurrences(
            of: "settings:",
            with: "generation:\n  temperature: 3.5\nsettings:"
        )
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "invalid_generation" && $0.path == "generation.temperature" })
    }

    func testReservedIDIsRejected() {
        let markdown = minimalCard.replacingOccurrences(of: "- id: lead", with: "- id: user").replacingOccurrences(of: "default_speaker: lead", with: "default_speaker: user")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "invalid_id" })
    }

    func testMissingFrontmatterIsRejected() {
        let result = StoryCardParser.parse(markdown: "# 没有 frontmatter 的文件")
        XCTAssertNil(result.card)
        XCTAssertFalse(result.errors.isEmpty)
    }

    func testNonConstantWorldbookWithoutKeysIsRejected() {
        let markdown = minimalCard.replacingOccurrences(of: "keys: [暗号]\n", with: "")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "invalid_keywords" && $0.path == "worldbook[0].keys" })
    }

    func testOpeningSpeakerMustBePresent() {
        let markdown = minimalCard.replacingOccurrences(of: "present: [lead]", with: "present: [lead]").replacingOccurrences(of: "- speaker: lead", with: "- speaker: stranger")
        let result = StoryCardParser.parse(markdown: markdown)
        XCTAssertNil(result.card)
        XCTAssertTrue(result.errors.contains { $0.code == "invalid_reference" && $0.path == "openings[0].messages[1].speaker" })
    }
}
