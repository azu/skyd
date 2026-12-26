import AppKit
import Carbon

enum VoiceKey: UInt32, CaseIterable {
    case start = 1, stop
    var title: String { self == .start ? localized("音声を開始") : localized("音声だけ停止") }
    var key: String { self == .start ? "startShortcut" : "stopShortcut" }
    var standard: Shortcut {
        Shortcut(code: self == .start ? kVK_ANSI_S : kVK_ANSI_D, modifiers: controlKey | optionKey)
    }
}

struct Shortcut: Codable, Equatable {
    let code: Int
    let modifiers: Int

    static let disabled = Shortcut(code: -1, modifiers: 0)
    static let keys: [Int: String] = {
        let codes = [
            kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
            kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
            kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
            kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
            kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
            kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9
        ]
        var names = Dictionary(uniqueKeysWithValues: zip(codes, "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".map(String.init)))
        names[kVK_Space] = "Space"
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
                         kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for (i, code) in functions.enumerated() { names[code] = "F\(i+1)" }
        return names
    }()

    static func capture(code: Int, flags: NSEvent.ModifierFlags) -> Self? {
        guard keys[code] != nil, !flags.intersection([.command, .option, .control]).isEmpty else { return nil }
        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        if flags.contains(.command) { modifiers |= cmdKey }
        return Self(code: code, modifiers: modifiers)
    }

    var label: String {
        guard let name = Self.keys[code] else { return localized("なし") }
        return [(controlKey,"⌃"), (optionKey,"⌥"), (shiftKey,"⇧"), (cmdKey,"⌘")]
            .filter { modifiers & $0.0 != 0 }.map { $0.1 }.joined() + name
    }
}

final class Shortcuts: ObservableObject {
    private let defaults: UserDefaults
    private var refs = [VoiceKey: EventHotKeyRef]()
    @Published private(set) var values = [VoiceKey: Shortcut]()
    @Published private(set) var errors = [VoiceKey: String]()
    private var recording: NSAlert?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for key in VoiceKey.allCases {
            values[key] = defaults.data(forKey: key.key).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? key.standard
        }
    }

    func register() {
        for key in VoiceKey.allCases { assign(values[key]!, to: key) }
    }

    func assign(_ shortcut: Shortcut, to key: VoiceKey) {
        if shortcut != .disabled && values.contains(where: { $0.key != key && $0.value == shortcut }) {
            errors[key] = localized("もう一方の操作で使用中です")
            return
        }
        if values[key] == shortcut && refs[key] != nil { errors[key] = nil; return }
        var newRef: EventHotKeyRef?
        if shortcut != .disabled {
            let id = EventHotKeyID(signature: 0x534B5944, id: key.rawValue)
            guard Shortcut.keys[shortcut.code] != nil, let mask = UInt32(exactly: shortcut.modifiers),
                  mask & UInt32(controlKey | optionKey | cmdKey) != 0,
                  RegisterEventHotKey(UInt32(shortcut.code), mask, id, GetApplicationEventTarget(), 0, &newRef) == noErr,
                  newRef != nil else {
                errors[key] = localized("%@ を登録できません。別のキーを選んでください。", shortcut.label)
                return
            }
        }
        if let old = refs[key] { UnregisterEventHotKey(old) }
        refs[key] = newRef
        errors[key] = nil
        values[key] = shortcut
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: key.key)
    }

    func intercept(_ key: VoiceKey) -> Bool {
        guard let recording else { return false }
        recording.informativeText = localized("「%@」に割り当て済みです。別の組み合わせを押してください。", key.title)
        return true
    }

    func record(_ key: VoiceKey) {
        let alert = NSAlert()
        alert.messageText = localized("「%@」のショートカット", key.title)
        let hint = localized("⌃、⌥、⌘ のいずれかと英数字、スペース、F1〜F12 を押してください。⇧ も併用できます。")
        alert.informativeText = hint
        alert.addButton(withTitle: localized("キャンセル")).keyEquivalent = "\u{1b}"
        recording = alert
        var candidate: Shortcut?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === alert.window else { return event }
            if event.keyCode == kVK_Escape { NSApp.abortModal(); return nil }
            guard !event.isARepeat, let shortcut = Shortcut.capture(code: Int(event.keyCode), flags: event.modifierFlags) else {
                NSSound.beep()
                alert.informativeText = hint
                return nil
            }
            candidate = shortcut
            NSApp.stopModal()
            return nil
        }
        alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        recording = nil
        if let candidate { assign(candidate, to: key) }
    }
}
