import SwiftUI

struct RemoteSettings: View {
    unowned let app: App
    @ObservedObject var remote: Remote
    @State private var draft: RemoteConfig
    @State private var input = ""
    @State private var savedSenderKey = false
    @State private var error = ""
    @State private var rotate = false

    init(app: App) {
        self.app = app
        remote = app.remote
        _draft = State(initialValue: app.remote.config)
    }

    private var modified: Bool { draft != remote.config || !input.isEmpty }

    private func paste(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let info = ConnectionInfo.parse(value) {
            info.apply(to: &draft)
            input = info.key.base64EncodedString()
        } else if RemoteKey.decode(value) != nil {
            input = value
        } else {
            error = localized("受信側で接続情報をコピーしてください")
            return
        }
        error = ""
    }

    private func save() {
        draft.host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.mac = draft.mac.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.start = draft.start.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.stop = draft.stop.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = remote.save(draft, input: input.trimmingCharacters(in: .whitespacesAndNewlines), local: app.phrase, localStop: app.stopPhrase) {
            error = problem
            return
        }
        savedSenderKey = remote.canSend
        input = ""
        error = ""
        app.refresh()
    }

    var body: some View {
        Section {
            Picker(localized("この Mac の役割"), selection: $draft.mode) {
                Text(localized("オフ")).tag(RemoteConfig.Mode.disabled)
                Text(localized("送信")).tag(RemoteConfig.Mode.send)
                Text(localized("受信")).tag(RemoteConfig.Mode.receive)
            }.pickerStyle(.segmented).onChange(of: draft.mode) { input = ""; error = "" }
            if draft.mode == .send {
                Button(localized("接続情報をペースト")) {
                    paste(NSPasteboard.general.string(forType: .string) ?? "")
                }
                TextField(localized("接続先"), text: $draft.host, prompt: Text(localized("ホスト名または IP")))
                TextField(localized("復帰用 MAC アドレス"), text: $draft.mac, prompt: Text(localized("任意・同じ LAN 内")))
                SecureField(localized("接続キー"), text: $input,
                            prompt: Text(savedSenderKey ? "••••••••" : localized("接続キーを貼り付け")))
                    .accessibilityHint(savedSenderKey ? localized("接続キーは保存済みです") : localized("接続キーを貼り付け"))
                    .onChange(of: input) {
                        if input.hasPrefix(ConnectionInfo.prefix) { paste(input) }
                    }
                    .onAppear { savedSenderKey = remote.canSend || RemoteKey.load(.send) != nil }
                TextField(localized("送信先の起動語"), text: $draft.start)
                TextField(localized("送信先の停止語"), text: $draft.stop)
                Text(localized("声で操作するには上の「合言葉で起動・音声停止」をオンにします。手元の合言葉と同じ認識言語を使います。"))
                    .foregroundStyle(.secondary)
            }
            if draft.mode == .receive {
                LabeledContent(localized("この Mac のホスト名"), value: ConnectionInfo.hostName)
                    .textSelection(.enabled)
                Text(localized("ホスト名、ポート、接続キーと、取得できた有線 LAN の MAC アドレスをコピーします。接続情報は他の人に共有しないでください。"))
                    .foregroundStyle(.secondary)
                HStack {
                    Button(localized("接続情報をコピー")) { remote.copyConnectionInfo() }
                    Button(localized("キーを再生成…")) { rotate = true }
                        .confirmationDialog(localized("以前のキーは使えなくなります。送信側にも新しいキーを設定してください。"), isPresented: $rotate) {
                            Button(localized("再生成"), role: .destructive) {
                                input = RemoteKey.generate().base64EncodedString()
                                save()
                                input = ""
                            }
                        }
                }.disabled(modified || !remote.canCopy)
            }
            if draft.mode != .disabled {
                TextField(localized("ポート"), text: $draft.port)
            }
            HStack {
                Button(localized("リモート設定を保存")) { save() }
                if modified {
                    Button(localized("変更を戻す")) { draft = remote.config; input = ""; error = "" }
                } else if remote.canSend {
                    Button(localized("接続を確認")) { remote.send(.status) }.disabled(remote.busy)
                }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if !remote.message.isEmpty { Text(remote.message).textSelection(.enabled) }
        } header: {
            Label(localized("リモート操作"), systemImage: "network")
        } footer: {
            Text(localized("変更は保存後に反映されます。2台で同じポートを指定してください。"))
        }
    }
}
