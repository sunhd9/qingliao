import XCTest
@testable import QingLiao

final class PresetTests: XCTestCase {

    func testBuiltinPresetsResourceHasEightEntriesDefaultOrder() {
        let entries = PresetLibrary.loadBuiltins()
        XCTAssertEqual(entries.count, 8, "内置预设应为 8 条")
        XCTAssertEqual(entries.map { $0.key }, [
            "no_omniscience", "no_user_control", "stay_in_character", "no_sycophancy",
            "literary_style", "common_sense", "anti_formula", "de_ai"
        ])
        for entry in entries {
            XCTAssertFalse(entry.content.isEmpty)
            XCTAssertFalse(entry.title.isEmpty)
            let preset = PresetLibrary.makePreset(from: entry)
            XCTAssertTrue(preset.isBuiltin)
            XCTAssertTrue(preset.enabledGlobally, "内置预设默认全开")
            XCTAssertEqual(preset.id, "builtin." + entry.key)
        }
    }

    func testApplyMacrosReplacesKnownAndKeepsUnknown() {
        let result = PresetLibrary.applyMacros(
            "{{char}} 对 {{user}} 说：{{story}}；{{unknown}}",
            char: "陈掌柜",
            user: "沈砚",
            story: "雾港茶馆"
        )
        XCTAssertEqual(result, "陈掌柜 对 沈砚 说：雾港茶馆；{{unknown}}")
    }

    func testEnabledForPromptOrdersBuiltinThenCustom() {
        let now = Date()
        var builtinTwo = PresetLibrary.makePreset(from: BuiltinPresetFile.Entry(key: "b", title: "B", category: "", sort_order: 2, content: "b"), now: now)
        let builtinOne = PresetLibrary.makePreset(from: BuiltinPresetFile.Entry(key: "a", title: "A", category: "", sort_order: 1, content: "a"), now: now)
        builtinTwo.enabledGlobally = false
        var custom1 = PresetLibrary.makeCustom(title: "C1", content: "c1", category: "", sortOrder: 5, now: now)
        let custom2 = PresetLibrary.makeCustom(title: "C2", content: "c2", category: "", sortOrder: 6, now: now)
        custom1.enabledGlobally = true

        let ordered = PresetLibrary.enabledForPrompt([custom2, builtinTwo, custom1, builtinOne])
        XCTAssertEqual(ordered.map { $0.title }, ["A", "C1", "C2"])
    }

    func testReorderedCustomRenumbersSortOrder() {
        let now = Date()
        let a = PresetLibrary.makeCustom(title: "A", content: "a", category: "", sortOrder: 1, now: now)
        let b = PresetLibrary.makeCustom(title: "B", content: "b", category: "", sortOrder: 2, now: now)
        let c = PresetLibrary.makeCustom(title: "C", content: "c", category: "", sortOrder: 3, now: now)

        let moved = PresetLibrary.reorderedCustom([a, b, c], moving: c.id, to: 0)
        XCTAssertEqual(moved.map { $0.title }, ["C", "A", "B"])
        XCTAssertEqual(moved.map { $0.sortOrder }, [1, 2, 3])
    }

    func testDatabaseSeedsAndTogglesBuiltinPresets() throws {
        let db = try AppDatabase.inMemory()
        let entries = PresetLibrary.loadBuiltins()
        for entry in entries {
            db.savePreset(PresetLibrary.makePreset(from: entry))
        }
        XCTAssertEqual(db.presets().count, 8)
        XCTAssertTrue(db.presets().allSatisfy { $0.enabledGlobally })

        db.setPresetEnabled(id: "builtin.no_omniscience", enabled: false)
        XCTAssertEqual(db.presets().first(where: { $0.id == "builtin.no_omniscience" })?.enabledGlobally, false)

        // 自定义预设：增删改查
        var custom = PresetLibrary.makeCustom(title: "我的规则", content: "不要用成语。", category: "文风", sortOrder: 1)
        db.savePreset(custom)
        XCTAssertEqual(db.presets().filter { !$0.isBuiltin }.count, 1)
        custom.content = "不要用成语，也不要排比。"
        custom.updatedAt = Date()
        db.savePreset(custom)
        XCTAssertEqual(db.presets().first(where: { $0.id == custom.id })?.content, "不要用成语，也不要排比。")
        db.deletePreset(id: custom.id)
        XCTAssertTrue(db.presets().filter { !$0.isBuiltin }.isEmpty)

        // 内置不可被 deletePreset 删除
        db.deletePreset(id: "builtin.no_omniscience")
        XCTAssertNotNil(db.presets().first(where: { $0.id == "builtin.no_omniscience" }))
    }
}
