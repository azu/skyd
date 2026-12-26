import Foundation
import Network
import Security

enum WakePacket {
    static func make(_ mac: String) -> Data? {
        let parts = mac.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isHexDigit) }) else { return nil }
        let bytes = parts.compactMap { UInt8($0, radix: 16) }
        guard bytes.count == 6 else { return nil }
        var packet = Data(repeating: 255, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: bytes) }
        return packet
    }

    static func send(_ packet: Data) -> Bool {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var enabled: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0 else { return false }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(9).bigEndian
        address.sin_addr.s_addr = INADDR_BROADCAST
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { destination in
                packet.withUnsafeBytes {
                    sendto(fd, $0.baseAddress, $0.count, 0, destination, socklen_t(MemoryLayout<sockaddr_in>.size)) == packet.count
                }
            }
        }
    }
}

enum RemoteWire {
    static let defaultPort = 49573
    // Indices are the v1 wire values. Append new entries without reordering.
    static let commands: [Command] = [.on, .off, .status]
    static let phases: [Phase] = [.closed, .off, .taskOnly, .listening, .working, .unverified, .unknown]
    static let suite = tls_ciphersuite_t(rawValue: TLS_PSK_WITH_AES_128_GCM_SHA256)!
    static func parameters(_ key: Data) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options, suite)
        let secret = key.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("skyd-v1".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, secret as __DispatchData, identity as __DispatchData)
        return NWParameters(tls: tls)
    }

    static func authenticated(_ connection: NWConnection) -> Bool {
        guard let tls = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else { return false }
        return sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata) == suite
    }
}

// One authenticated connection carries one fixed command and one bounded reply.
// All connection state, cancellation and timeouts run on the main queue.
final class RemoteServer {
    let listener: NWListener
    private var stopped = false
    private var clients: [ObjectIdentifier: NWConnection] = [:]
    private let handle: (Command, @escaping (Report) -> Void) -> Void

    init(key: Data, port: NWEndpoint.Port,
         handle: @escaping (Command, @escaping (Report) -> Void) -> Void) throws {
        listener = try NWListener(using: RemoteWire.parameters(key), on: port)
        self.handle = handle
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
    }

    func stop() {
        stopped = true
        listener.cancel()
        for connection in clients.values { connection.cancel() }
        clients.removeAll()
    }

    private func accept(_ connection: NWConnection) {
        guard !stopped, clients.count < 8 else { connection.cancel(); return }
        let id = ObjectIdentifier(connection)
        clients[id] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            switch state {
            case .ready:
                guard RemoteWire.authenticated(connection) else { connection.cancel(); return }
                connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { data, _, _, error in
                    guard self.clients[id] != nil, error == nil, let byte = data?.first,
                          RemoteWire.commands.indices.contains(Int(byte)) else {
                        connection.cancel(); return
                    }
                    self.handle(RemoteWire.commands[Int(byte)]) { report in
                        let phase = RemoteWire.phases.firstIndex(of: report.sample.phase)
                        let response = report.error == nil ? phase.map(UInt8.init) ?? UInt8.max : UInt8.max
                        DispatchQueue.main.async {
                            guard self.clients[id] != nil else { return }
                            connection.send(content: Data([response]), completion: .contentProcessed { _ in connection.cancel() })
                        }
                    }
                }
            case .failed, .cancelled:
                self.clients[id] = nil
                connection.cancel()
            default: break
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak connection] in connection?.cancel() }
    }
}

final class RemoteRequest {
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private let key: Data
    let command: Command
    private var connection: NWConnection?
    private(set) var sent = false
    private var attempts = 0
    private var completion: ((String) -> Void)?

    init(host: String, port: NWEndpoint.Port, key: Data, command: Command) {
        self.host = NWEndpoint.Host(host)
        self.port = port
        self.key = key
        self.command = command
    }

    func start(_ completion: @escaping (String) -> Void) {
        self.completion = completion
        connect()
        DispatchQueue.main.asyncAfter(deadline: .now() + (command == .on ? 20 : 6)) { [weak self] in
            if self?.sent == false { self?.finish(localized("接続できません。接続先・キー・受信設定を確認してください")) }
        }
    }

    func cancel() {
        completion = nil
        connection?.cancel()
        connection = nil
    }

    private func finish(_ message: String) {
        let done = completion
        cancel()
        done?(message)
    }

    private func connect() {
        guard completion != nil else { return }
        attempts += 1
        let client = NWConnection(host: host, port: port, using: RemoteWire.parameters(key))
        connection = client
        client.stateUpdateHandler = { [weak self, weak client] state in
            guard let self, let client, self.connection === client else { return }
            switch state {
            case .ready:
                guard !self.sent, RemoteWire.authenticated(client) else { self.finish(localized("認証できません")); return }
                guard let code = RemoteWire.commands.firstIndex(of: self.command) else {
                    self.finish(localized("未対応の操作です")); return
                }
                self.sent = true
                client.send(content: Data([UInt8(code)]), completion: .contentProcessed { error in
                    if error != nil { self.finish(localized("送信結果を確認できません")) }
                })
                client.receive(minimumIncompleteLength: 1, maximumLength: 1) { data, _, _, _ in
                    guard let byte = data?.first, RemoteWire.phases.indices.contains(Int(byte)) else {
                        self.finish(localized("接続済み・操作結果を確認できません")); return
                    }
                    self.finish(RemoteWire.phases[Int(byte)].rawValue)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 21) { [weak self] in self?.finish(localized("応答がありません。状態を確認してください")) }
            case .failed, .waiting:
                if self.sent { self.finish(localized("操作結果を確認できません")); return }
                if self.command == .on && self.attempts < 6 {
                    self.connection = nil
                    client.cancel()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.connect() }
                } else { self.finish(localized("接続できません。接続先・キー・受信設定を確認してください")) }
            default: break
            }
        }
        client.start(queue: .main)
    }
}
