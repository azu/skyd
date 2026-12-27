import AppKit
import ServiceManagement
import SwiftUI

enum CornerStyle: String, CaseIterable {
    case card, icon, hidden

    var title: String {
        switch self {
        case .card: return localized("カード")
        case .icon: return localized("アイコンのみ")
        case .hidden: return localized("非表示")
        }
    }

    static func current(_ defaults: UserDefaults) -> Self {
        defaults.string(forKey: "cornerStyle").flatMap(Self.init(rawValue:)) ?? .card
    }
}

enum DisplayOption: String, CaseIterable {
    case showSeconds, edges, wakeBorder, large

    var title: String {
        switch self {
        case .showSeconds: return localized("受付中の残り秒数を表示")
        case .edges: return localized("外枠で残り時間を表示")
        case .wakeBorder: return localized("合言葉待ちに紫の外枠を表示")
        case .large: return localized("大きく表示")
        }
    }

    static func register(in defaults: UserDefaults) {
        let initial: CornerStyle = defaults.object(forKey: "showCard") as? Bool == false ? .hidden : .card
        defaults.register(defaults: ["cornerStyle": initial.rawValue, showSeconds.rawValue: true,
                                     edges.rawValue: true, wakeBorder.rawValue: true])
    }
}

private struct DisplayToggle: View {
    let option: DisplayOption
    let render: () -> Void
    @AppStorage private var enabled: Bool

    init(_ option: DisplayOption, render: @escaping () -> Void) {
        self.option = option
        self.render = render
        _enabled = AppStorage(wrappedValue: false, option.rawValue)
    }

    var body: some View {
        Toggle(option.title, isOn: $enabled)
            .onChange(of: enabled) { render() }
    }
}

private struct HistoryToggle: View {
    let kind: HistoryKind
    @AppStorage private var enabled: Bool

    init(_ kind: HistoryKind) {
        self.kind = kind
        _enabled = AppStorage(wrappedValue: true, kind.key)
    }

    private var title: String {
        switch kind {
        case .command: return localized("操作")
        case .commandResult: return localized("操作結果")
        case .userText: return localized("ユーザー入力")
        case .reasoning: return localized("思考中の記録")
        }
    }

    var body: some View { Toggle(title, isOn: $enabled) }
}

private struct ShortcutSettings: View {
    @ObservedObject var shortcuts: Shortcuts

    var body: some View {
        Section {
            ForEach(VoiceKey.allCases, id: \.self) { key in
                LabeledContent(key.title) {
                    Button(shortcuts.values[key]?.label ?? localized("なし")) { shortcuts.record(key) }
                    Menu {
                        Button(localized("無効にする")) { shortcuts.assign(.disabled, to: key) }
                        Button(localized("初期値に戻す（%@）", key.standard.label)) { shortcuts.assign(key.standard, to: key) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(key.title + localized("のオプション"))
                }
                if let error = shortcuts.errors[key] {
                    Text(error).foregroundStyle(.red)
                }
            }
        } header: {
            Label(localized("キーボードショートカット"), systemImage: "keyboard")
        } footer: {
            Text(localized("キーの表示をクリックして変更します。Esc でキャンセルできます。"))
        }
    }
}

private struct SettingsView: View {
    unowned let app: App
    @AppStorage("seconds") private var seconds = Countdown.defaultSeconds
    @AppStorage("phrase") private var phrase = "hey sky"
    @AppStorage("stopPhrase") private var stopPhrase = WakePhrase.defaultStop
    @ObservedObject var permissions: WakePermissions
    @AppStorage("cornerStyle") private var style = CornerStyle.card
    @AppStorage("edges") private var edges = true
    @AppStorage("cardCorner") private var corner = CardCorner.topRight
    @State private var login = SMAppService.mainApp.status

    var body: some View {
        Form {
            Section {
                Picker(localized("画面の隅の表示"), selection: $style) {
                    ForEach(CornerStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).onChange(of: style) { app.render() }
                ForEach(DisplayOption.allCases, id: \.self) { option in
                    DisplayToggle(option) { [unowned app] in app.render() }
                        .disabled((option == .wakeBorder && !edges) || (option == .showSeconds && style != .card))
                }
                Picker(localized("表示位置"), selection: $corner) {
                    ForEach(CardCorner.allCases, id: \.self) { Text($0.title).tag($0) }
                }.onChange(of: corner) { app.render() }
            } header: {
                Label(localized("画面表示"), systemImage: "display")
            } footer: {
                Text(localized("外枠だけを残すには「非表示」を選びます。状態や警告はメニューバーでも確認できます。"))
            }

            Section {
                LabeledContent(localized("受付時間")) {
                    Button(localized("%@ 秒…", String(seconds))) { app.editLimit() }
                }
            } header: {
                Label(localized("自動停止"), systemImage: "timer")
            } footer: {
                Text(localized("次の指示を待つ時間が過ぎると、音声だけを止めます。"))
            }

            Section {
                ForEach(HistoryKind.allCases, id: \.self) { HistoryToggle($0) }
            } header: {
                Label(localized("受付時間をリセットする履歴"), systemImage: "clock.arrow.circlepath")
            } footer: {
                Text(localized("選んだ履歴が増えるたびに、この Mac の残り時間が設定秒数に戻ります。自動停止しないときは「思考中の記録」をオフにしてみてください。"))
            }

            Section {
                Toggle(localized("合言葉で起動・音声停止"), isOn: Binding(
                    get: { permissions.enabled }, set: { value in if value != permissions.enabled { app.toggleWake() } }
                )).disabled(permissions.requesting)
                if permissions.requesting {
                    Text(localized("許可を確認中…"))
                } else if let link = permissions.access.settingsLink {
                    Button(link.title) { app.openWakeSettings() }
                }
                LabeledContent(localized("起動の合言葉")) {
                    Button { app.editPhrase() } label: {
                        Text(phrase + "…").lineLimit(1).frame(maxWidth: 220, alignment: .trailing)
                    }
                }
                LabeledContent(localized("音声停止の合言葉")) {
                    Button { app.editStopPhrase() } label: {
                        Text(stopPhrase + "…").lineLimit(1).frame(maxWidth: 220, alignment: .trailing)
                    }
                }
            } header: {
                Label(localized("合言葉"), systemImage: "mic")
            } footer: {
                Text(localized("オンにすると、音声 OFF の間もマイクで合言葉を待ちます。"))
            }

            RemoteSettings(app: app)

            ShortcutSettings(shortcuts: app.shortcuts)

            Section(localized("起動")) {
                Toggle(localized("ログイン時に起動"), isOn: Binding(
                    get: { login == .enabled },
                    set: { _ in
                        app.toggleLogin()
                        login = SMAppService.mainApp.status
                    }
                ))
                if login == .requiresApproval {
                    Button(localized("システム設定でログイン項目を許可…")) {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            login = SMAppService.mainApp.status
        }
    }
}

extension App {
    @objc func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(app: self, permissions: wakePermissions)))
            window.title = localized("Skyd の設定")
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 420, height: 320)
            window.setContentSize(NSSize(width: 480, height: 740))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
