import AppKit
import ApplicationServices
import SQLite3

enum HistoryKind: String, CaseIterable {
    case command, commandResult = "command_result", userText = "user_text", reasoning

    var key: String { "resetOn.\(rawValue)" }

    static func enabled(in defaults: UserDefaults) -> [Self] {
        allCases.filter { defaults.object(forKey: $0.key) as? Bool ?? true }
    }
}

enum History {
    static func latest(in folder: URL, kinds: [HistoryKind]) -> String? {
        guard !kinds.isEmpty else { return nil }
        guard let folders = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return nil }
        // SQLite may still have the most recent changes in the WAL.
        let candidates = folders.compactMap { folder -> (URL, Date)? in
            let file = folder.appendingPathComponent("primary.sqlite3")
            let dates = [file, URL(fileURLWithPath: file.path + "-wal")].compactMap {
                try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }
            return dates.max().map { (file, $0) }
        }
        guard let file = candidates.max(by: { $0.1 < $1.1 })?.0 else { return nil }
        var db: OpaquePointer?
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement); sqlite3_close(db) }
        // Only fixed enum values enter the SQL, never preference strings.
        let names = kinds.map { "'\($0.rawValue)'" }.joined(separator: ",")
        let sql = """
        SELECT rowid, created FROM history_items
        WHERE kind IN (\(names)) ORDER BY rowid DESC LIMIT 1
        """
        guard sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return "\(file.path):\(sqlite3_column_int64(statement, 0)):\(sqlite3_column_double(statement, 1))"
    }
}

struct Indicators {
    var waiting = false
    var busy = false
    var blocked = false

    mutating func include(_ label: String) {
        switch label.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Listening", "Listening…", "Listening...", "聞き取り中", "聞き取り中…": waiting = true
        case "Working", "Working…", "Thinking", "Thinking…", "Speaking", "Speaking…",
             "作業中", "処理中", "考え中", "応答中": busy = true
        case "Speak to Skydive", "Unmute", "Unmute microphone", "ミュート解除": blocked = true
        default: break
        }
    }

    var phase: Phase {
        if blocked { return .unverified }
        if busy { return .working }
        return waiting ? .listening : .unverified
    }
}

private extension AXUIElement {
    func attr<T>(_ key: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else { return nil }
        return value as? T
    }
    var children: [AXUIElement] { attr(kAXChildrenAttribute) ?? [] }
    var title: String { attr(kAXTitleAttribute) ?? "" }
    var enabled: Bool? { attr(kAXEnabledAttribute) }
}

final class Skydive: Driver {
    let bundleID = "com.openai.sky.dive"
    let home = FileManager.default.homeDirectoryForCurrentUser
    private var running: NSRunningApplication?
    var trusted: Bool { AXIsProcessTrusted() }

    func launch() -> Bool {
        let urls = [home.appendingPathComponent(".codex/skydive/Skydive.app"),
                    URL(fileURLWithPath: "/Applications/ChatGPT.app/Contents/Resources/Skydive.app")]
        guard let url = urls.first(where: { Bundle(url: $0)?.bundleIdentifier == bundleID })
                ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
        return true
    }

    private func indicators(_ app: AXUIElement) -> Indicators {
        let windows: [AXUIElement] = app.attr(kAXWindowsAttribute) ?? []
        var result = Indicators()
        var budget = 120
        func visit(_ element: AXUIElement, depth: Int) {
            guard depth < 10, budget > 0 else { return }
            budget -= 1
            let role: String = element.attr(kAXRoleAttribute) ?? ""
            guard !["AXTextField", "AXTextArea", "AXWebArea"].contains(role) else { return }
            for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
                if let text: String = element.attr(key), text.count < 40 { result.include(text) }
            }
            for child in element.children { visit(child, depth: depth + 1) }
        }
        for window in windows where ["Skydive Launcher", "Skydive"].contains(window.title) {
            visit(window, depth: 0)
        }
        if budget == 0 { result.blocked = true }
        return result
    }

    private func snapshot() -> (Observation, [Action: AXUIElement]) {
        if running?.isTerminated != false {
            running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        }
        guard let pid = running?.processIdentifier else { return (Observation(phase: .closed), [:]) }
        func unknown(_ reason: String) -> (Observation, [Action: AXUIElement]) {
            (Observation(phase: .unknown, pid: pid, note: reason), [:])
        }
        guard trusted else { return unknown(localized("アクセシビリティの許可が必要です")) }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.35)
        guard let bar: AXUIElement = app.attr(kAXMenuBarAttribute),
              let menu = bar.children.first(where: { ["Session", "セッション"].contains($0.title) })?.children.first
        else { return unknown(localized("Session メニューを確認できません")) }
        var actions = [Action: AXUIElement]()
        var taskActive: Bool?
        for item in menu.children {
            switch item.title {
            case "Start Voice", "音声を開始": actions[.start] = item
            case "Stop Voice", "音声を停止": actions[.mute] = item
            case "Stop Skydive", "Skydive を停止", "Skydiveを停止": taskActive = item.enabled
            default: break
            }
        }
        guard let active = taskActive else { return unknown(localized("タスク状態を確認できません")) }
        if actions[.start] != nil && actions[.mute] == nil {
            return (Observation(phase: active ? .taskOnly : .off, pid: pid), actions)
        }
        guard active, actions[.mute] != nil, actions[.start] == nil else {
            return unknown(localized("音声状態を確認できません"))
        }
        let phase = indicators(app).phase
        let history = phase == .listening
            ? History.latest(in: home.appendingPathComponent("Library/Application Support/\(bundleID)/Tasks"),
                             kinds: HistoryKind.enabled(in: .standard)) : nil
        return (Observation(phase: phase, pid: pid, activity: history,
                            note: phase == .unverified ? localized("音声 ON   /   待機を判定できません") : ""), actions)
    }

    func observe() -> Observation { snapshot().0 }

    func press(_ action: Action, expected: Observation, automatic: Bool) -> Bool {
        let (current, items) = snapshot()
        guard current.pid == expected.pid, let item = items[action], item.enabled == true else { return false }
        switch action {
        case .start: guard current.phase.voice == false else { return false }
        case .mute: guard current.phase.voice == true else { return false }
        }
        if automatic && (current != expected || current.phase != .listening) { return false }
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }
}
