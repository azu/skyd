import AppKit
import ServiceManagement
import SwiftUI

enum DisplayOption: String, CaseIterable {
    case showCard, showSeconds, edges, large

    var title: String {
        switch self {
        case .showCard: return "ステータスカードを表示"
        case .showSeconds: return "受付中の残り秒数を表示"
        case .edges: return "外枠で残り時間を表示"
        case .large: return "大きく表示"
        }
    }

    static func register(in defaults: UserDefaults) {
        defaults.register(defaults: [showCard.rawValue: true, showSeconds.rawValue: true, edges.rawValue: true])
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

private struct ShortcutSettings: View {
    @ObservedObject var shortcuts: Shortcuts

    var body: some View {
        Section {
            ForEach(VoiceKey.allCases, id: \.self) { key in
                LabeledContent(key.title) {
                    Button(shortcuts.values[key]?.label ?? "なし") { shortcuts.record(key) }
                    Menu {
                        Button("無効にする") { shortcuts.assign(.disabled, to: key) }
                        Button("初期値に戻す（\(key.standard.label)）") { shortcuts.assign(key.standard, to: key) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(key.title + "のオプション")
                }
                if let error = shortcuts.errors[key] {
                    Text(error).foregroundStyle(.red)
                }
            }
        } header: {
            Label("キーボードショートカット", systemImage: "keyboard")
        } footer: {
            Text("キーの表示をクリックして変更します。Esc でキャンセルできます。")
        }
    }
}

private struct SettingsView: View {
    unowned let app: App
    @AppStorage("seconds") private var seconds = Countdown.defaultSeconds
    @AppStorage("phrase") private var phrase = "hey sky"
    @AppStorage("wake") private var wake = false
    @AppStorage("cardCorner") private var corner = CardCorner.topRight
    @State private var login = SMAppService.mainApp.status

    var body: some View {
        Form {
            Section {
                ForEach(DisplayOption.allCases, id: \.self) { option in
                    DisplayToggle(option) { [unowned app] in app.render() }
                }
                Picker("カードの位置", selection: $corner) {
                    ForEach(CardCorner.allCases, id: \.self) { Text($0.title).tag($0) }
                }.onChange(of: corner) { app.render() }
            } header: {
                Label("画面表示", systemImage: "display")
            } footer: {
                Text("外枠だけを残すには、ステータスカードをオフにします。状態や警告はメニューバーでも確認できます。")
            }

            Section {
                LabeledContent("受付時間") {
                    Button("\(seconds) 秒…") { app.editLimit() }
                }
            } header: {
                Label("自動停止", systemImage: "timer")
            } footer: {
                Text("次の指示を待つ時間が過ぎると、音声だけを止めます。")
            }

            Section {
                Toggle("合言葉で起動・音声停止", isOn: Binding(
                    get: { wake }, set: { value in if value != wake { app.toggleWake() } }
                ))
                LabeledContent("起動の合言葉") {
                    Button { app.editPhrase() } label: {
                        Text(phrase + "…").lineLimit(1).frame(maxWidth: 220, alignment: .trailing)
                    }
                }
                LabeledContent("音声停止の合言葉", value: "goodbye sky")
            } header: {
                Label("合言葉", systemImage: "mic")
            } footer: {
                Text("オンにすると、音声 OFF の間もマイクで合言葉を待ちます。")
            }

            ShortcutSettings(shortcuts: app.shortcuts)

            Section("起動") {
                Toggle("ログイン時に起動", isOn: Binding(
                    get: { login == .enabled },
                    set: { _ in
                        app.toggleLogin()
                        login = SMAppService.mainApp.status
                    }
                ))
                if login == .requiresApproval {
                    Button("システム設定でログイン項目を許可…") {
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
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(app: self)))
            window.title = "Skyd の設定"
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
