import SwiftUI

struct RemoteSettings: View {
    unowned let app: App
    @ObservedObject var remote: Remote
    @State private var draft: RemoteConfig
    @State private var input = ""
    @State private var error = ""
    @State private var rotate = false

    init(app: App) {
        self.app = app
        remote = app.remote
        _draft = State(initialValue: app.remote.config)
    }

    private var modified: Bool { draft != remote.config || !input.isEmpty }

    private func save() {
        draft.host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.mac = draft.mac.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.start = draft.start.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.stop = draft.stop.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = remote.save(draft, input: input.trimmingCharacters(in: .whitespacesAndNewlines), local: app.phrase, localStop: app.stopPhrase) {
            error = problem
            return
        }
        input = ""
        error = ""
        app.refresh()
    }

    var body: some View {
        Section {
            Picker("この Mac の役割", selection: $draft.mode) {
                Text("オフ").tag(RemoteConfig.Mode.disabled)
                Text("送信").tag(RemoteConfig.Mode.send)
                Text("受信").tag(RemoteConfig.Mode.receive)
            }.pickerStyle(.segmented).onChange(of: draft.mode) { input = ""; error = "" }
            if draft.mode == .send {
                TextField("接続先", text: $draft.host, prompt: Text("ホスト名または IP"))
                TextField("復帰用 MAC アドレス", text: $draft.mac, prompt: Text("任意・同じ LAN 内"))
                SecureField("接続キー", text: $input, prompt: Text("空欄で保存済みのキーを使用"))
                TextField("送信先の起動語", text: $draft.start)
                TextField("送信先の停止語", text: $draft.stop)
                Text("声で操作するには上の「合言葉で起動・音声停止」をオンにします。手元の合言葉と同じ認識言語を使います。")
                    .foregroundStyle(.secondary)
            }
            if draft.mode == .receive {
                LabeledContent("この Mac のホスト名", value: ProcessInfo.processInfo.hostName)
                    .textSelection(.enabled)
                Text("保存後、接続キーをコピーして送信側に貼り付けます。キーを知っている人はこの Mac の音声を操作できます。")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("接続キーをコピー") { remote.copyKey() }
                    Button("キーを再生成…") { rotate = true }
                        .confirmationDialog("以前のキーは使えなくなります。送信側にも新しいキーを設定してください。", isPresented: $rotate) {
                            Button("再生成", role: .destructive) {
                                input = RemoteKey.generate().base64EncodedString()
                                save()
                                input = ""
                            }
                        }
                }.disabled(modified || !remote.canCopy)
            }
            if draft.mode != .disabled {
                TextField("ポート", text: $draft.port)
            }
            HStack {
                Button("リモート設定を保存") { save() }
                if modified {
                    Button("変更を戻す") { draft = remote.config; input = ""; error = "" }
                } else if remote.canSend {
                    Button("接続を確認") { remote.send(.status) }.disabled(remote.busy)
                }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if !remote.message.isEmpty { Text(remote.message).textSelection(.enabled) }
        } header: {
            Label("リモート操作", systemImage: "network")
        } footer: {
            Text("変更は保存後に反映されます。2台で同じポートを指定してください。")
        }
    }
}
