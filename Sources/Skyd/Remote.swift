import AppKit
import Network
import Security

struct RemoteConfig: Codable, Equatable {
    enum Mode: String, Codable { case disabled, send, receive }
    var mode = Mode.disabled
    var host = ""
    var port = String(RemoteWire.defaultPort)
    var mac = ""
    var start = "hey mini"
    var stop = "goodbye mini"

    var endpointPort: NWEndpoint.Port? {
        guard let n = UInt16(port), n > 0 else { return nil }
        return NWEndpoint.Port(rawValue: n)
    }

    var endpointProblem: String? {
        guard mode != .disabled else { return nil }
        guard endpointPort != nil else { return localized("ポートは 1〜65535 で指定してください") }
        guard mode == .send else { return nil }
        guard !host.isEmpty, host.utf8.count <= 253,
              host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-:".contains($0)) }) else {
            return localized("ホスト名または IP アドレスを入力してください")
        }
        guard mac.isEmpty || WakePacket.make(mac) != nil else { return localized("Ethernet MAC アドレスは xx:xx:xx:xx:xx:xx 形式です") }
        return nil
    }

    func problem(local: String, localStop: String = WakePhrase.defaultStop) -> String? {
        if let endpointProblem { return endpointProblem }
        guard mode == .send else { return nil }
        let phrases = [start, stop, local, localStop]
        for (index, phrase) in phrases.prefix(2).enumerated() {
            let key = WakePhrase.normalize(phrase)
            guard !key.isEmpty, phrase.count <= 50 else { return localized("合言葉は50文字以内で入力してください") }
            for (other, value) in phrases.enumerated() where other != index {
                let normalized = WakePhrase.normalize(value)
                if WakePhrase.matches(value, phrase: phrase) || WakePhrase.matches(phrase, phrase: value)
                    || key.hasPrefix(normalized) || normalized.hasPrefix(key) {
                    return localized("この Mac と送信先の起動・停止には重ならない合言葉を指定してください")
                }
            }
        }
        return nil
    }

    func packet(for command: Command) -> Data? {
        mode == .send && command == .on ? WakePacket.make(mac) : nil
    }
}

enum RemoteKey {
    static func generate() -> Data {
        var random = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: 0...255, using: &random) })
    }

    static func decode(_ value: String) -> Data? {
        guard let key = Data(base64Encoded: value), key.count == 32 else { return nil }
        return key
    }

    private static func query(_ mode: RemoteConfig.Mode) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.github.azu.skyd") + ".remote",
         kSecAttrAccount as String: mode.rawValue]
    }

    static func load(_ mode: RemoteConfig.Mode) -> Data? {
        var attributes = query(mode)
        attributes[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(attributes as CFDictionary, &result) == errSecSuccess,
              let key = result as? Data, key.count == 32 else { return nil }
        return key
    }

    static func save(_ key: Data, mode: RemoteConfig.Mode) -> Bool {
        let query = query(mode)
        let values = [kSecValueData as String: key]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}

final class Remote: ObservableObject {
    @Published private(set) var config = RemoteConfig()
    @Published private(set) var message = ""
    @Published private(set) var busy = false
    private var server: RemoteServer?
    private var request: RemoteRequest?
    private var pendingStop = false
    private var key: Data?
    var handle: ((Command, @escaping (Report) -> Void) -> Void)?
    var canCopy: Bool { config.mode == .receive && key != nil }
    var canSend: Bool { config.mode == .send && key != nil }

    func restore(local: String, localStop: String) {
        guard let data = UserDefaults.standard.data(forKey: "remoteConfig"),
              let saved = try? JSONDecoder().decode(RemoteConfig.self, from: data) else { return }
        config = saved
        guard saved.mode != .disabled else { return }
        if let problem = saved.problem(local: local, localStop: localStop) { message = problem; return }
        guard let secret = RemoteKey.load(saved.mode) else { message = localized("接続キーを再設定してください"); return }
        apply(saved, secret)
    }

    func save(_ value: RemoteConfig, input: String, local: String, localStop: String) -> String? {
        guard !busy || value.mode == .disabled else { return localized("通信中です。完了後に保存してください") }
        if let problem = value.problem(local: local, localStop: localStop) { return problem }
        var secret: Data?
        if value.mode != .disabled {
            if input.isEmpty {
                secret = value.mode == config.mode ? key : nil
                if secret == nil { secret = RemoteKey.load(value.mode) }
                if secret == nil && value.mode == .receive { secret = RemoteKey.generate() }
            } else { secret = RemoteKey.decode(input) }
            guard let secret else { return localized("受信側でコピーした接続キーを入力してください") }
            if (secret != key || value.mode != config.mode) && !RemoteKey.save(secret, mode: value.mode) { return localized("キーチェーンに保存できません") }
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: "remoteConfig")
        apply(value, secret)
        return nil
    }

    func copyConnectionInfo() {
        guard config.mode == .receive, let key else { return }
        let info = ConnectionInfo(host: ConnectionInfo.hostName, port: config.port,
                                  mac: ConnectionInfo.ethernetAddress(), key: key)
        guard let text = try? info.clipboardText() else { message = localized("接続情報をコピーできません"); return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            message = localized("接続情報をコピーできません")
            return
        }
        let change = pasteboard.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            if pasteboard.changeCount == change { pasteboard.clearContents() }
        }
        message = localized("接続情報をコピーしました（60秒後に消去）")
    }

    private func apply(_ value: RemoteConfig, _ secret: Data?) {
        server?.stop()
        server = nil
        pendingStop = false
        request?.cancel()
        request = nil
        busy = false
        config = value
        key = secret
        message = ""
        guard value.mode == .receive, let secret, let port = value.endpointPort else { return }
        do {
            let receiver = try RemoteServer(key: secret, port: port) { [weak self] command, reply in
                if command == .on {
                    let wake = Process()
                    wake.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
                    wake.arguments = ["-u", "-t", "10"]
                    try? wake.run()
                }
                self?.handle?(command, reply)
            }
            server = receiver
            message = localized("受信を準備中")
            receiver.listener.stateUpdateHandler = { [weak self, weak receiver] state in
                guard let self, let receiver, self.server === receiver else { return }
                switch state {
                case .ready: self.message = localized("受信待ち")
                case .waiting: self.message = localized("ネットワークを待っています")
                case .failed: self.message = localized("受信できません。ポートとネットワークの許可を確認してください")
                default: break
                }
            }
            receiver.listener.start(queue: .main)
        } catch { message = localized("受信を開始できません") }
    }

    func send(_ command: Command) {
        guard canSend, let key, let port = config.endpointPort else { return }
        if let request {
            guard command == .off, request.command != .off else { return }
            // Never let a pending wake retry turn voice on after a stop.
            if request.command == .on && request.sent {
                pendingStop = true
                message = localized("開始の結果を待って音声を停止します")
                return
            }
            request.cancel()
        }
        if let packet = config.packet(for: command), !WakePacket.send(packet) {
            message = localized("復帰パケットを送れません。ネットワークを確認してください")
            return
        }
        let client = RemoteRequest(host: config.host, port: port, key: key, command: command)
        request = client
        message = localized("接続中…")
        busy = true
        client.start { [weak self] result in
            guard let self else { return }
            self.busy = false
            self.request = nil
            if self.pendingStop {
                self.pendingStop = false
                self.send(.off)
                return
            }
            switch Phase(rawValue: result) {
            case .closed: self.message = localized("接続済み・Skydive 未起動")
            case .off: self.message = localized("音声 OFF")
            case .taskOnly: self.message = localized("音声 OFF・タスク継続")
            case .listening: self.message = localized("受付中")
            case .working: self.message = localized("処理中")
            case .unverified: self.message = localized("音声 ON・待機を判定できません")
            case .unknown: self.message = localized("接続済み・状態を判定できません")
            case nil: self.message = result
            }
        }
    }
}
