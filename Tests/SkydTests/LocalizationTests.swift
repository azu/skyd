import AppKit
import Foundation
import Testing
@testable import Skyd

private let resources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources")

@Test func localizedDisplayAndPhrase() throws {
    let english = try #require(Bundle(url: resources.appendingPathComponent("en.lproj")))
    let japanese = try #require(Bundle(url: resources.appendingPathComponent("ja.lproj")))
    #expect(localized("受付中", bundle: english) == "Listening")
    #expect(localized("受付中", bundle: japanese) == "受付中")
    #expect(localized("音声 ON   /   %@", "音声ストップ", bundle: english) == "Voice on   /   音声ストップ")
    #expect(localized("マイクのアクセスを許可…", bundle: english) == "Allow Microphone Access…")
    #expect(localized("アップデートを確認…", bundle: english) == "Check for Updates…")
}

@Test func matchingLanguageResources() throws {
    for name in ["Localizable", "InfoPlist"] {
        func table(_ language: String) throws -> [String: String] {
            let url = resources.appendingPathComponent("\(language).lproj/\(name).strings")
            let values = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            return try #require(values as? [String: String])
        }
        let ja = try table("ja")
        let en = try table("en")
        #expect(!ja.isEmpty && ja.keys == en.keys)
        for (key, value) in en {
            #expect(!value.isEmpty)
            #expect(value.contains("%@") == ja[key]?.contains("%@"))
        }
    }
}

@MainActor @Test func pasteUsesFocusedField() throws {
    let menu = editingMenu()
    let item = try #require(menu.items.compactMap(\.submenu).flatMap(\.items).first { $0.keyEquivalent == "v" })
    #expect(item.keyEquivalentModifierMask == .command)
    #expect(item.action == #selector(NSText.paste(_:)))
    #expect(item.target == nil)
}
