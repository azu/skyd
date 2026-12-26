import Testing
import Foundation
import Network
import Synchronization
@testable import Skyd

@Test func wakePacketFormat() throws {
    let packet = try #require(WakePacket.make("02:11:22:33:44:55"))
    #expect(packet == Data(repeating: 255, count: 6) + Data(Array(repeating: [2,17,34,51,68,85] as [UInt8], count: 16).joined()))
    for bad in ["", "02:11:22:33:44", "02:11::22:33:44:55", "gg:11:22:33:44:55"] {
        #expect(WakePacket.make(bad) == nil)
    }
}

@Test @MainActor func remoteRoundTrip() async throws {
    let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
    var received: [Command] = []
    let server = try RemoteServer(key: key, port: .any) { command, reply in
        received.append(command)
        reply(Report(sample: Observation(phase: .working)))
    }
    defer { server.stop() }
    let ready = Mutex(false)
    server.listener.stateUpdateHandler = { state in
        if case .ready = state { ready.withLock { $0 = true } }
    }
    server.listener.start(queue: .main)
    for _ in 0..<150 {
        if ready.withLock({ $0 }) { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    try #require(ready.withLock { $0 })
    let port = try #require(server.listener.port)
    func run(_ command: Command, _ secret: Data) async -> String {
        let request = RemoteRequest(host: "127.0.0.1", port: port, key: secret, command: command)
        defer { request.cancel() }
        return await withCheckedContinuation { continuation in
            request.start { continuation.resume(returning: $0) }
        }
    }
    #expect(await run(.off, Data(repeating: 1, count: 32)) != "working")
    #expect(received.isEmpty)
    for command in [Command.status, .off, .on] {
        try #require(await run(command, key) == "working")
    }
    #expect(received == [.status, .off, .on])
    let pending = RemoteRequest(host: "127.0.0.1", port: port, key: key, command: .on)
    pending.start { _ in Issue.record("Cancelled request returned a result") }
    pending.cancel()
    #expect(await run(.status, key) == "working")
    server.stop()
    #expect(await run(.off, key) != "working")
    #expect(received == [.status, .off, .on, .status])
}

@Test func configurableRemotePhrases() {
    var config = RemoteConfig()
    #expect(config.mode == .disabled && config.host.isEmpty && config.mac.isEmpty)
    #expect(WakePhrase.targets(.off, start: "hey sky", remote: config).count == 1)
    config.mode = .send
    for phase in [Phase.off, .working, .unknown] {
        let targets = WakePhrase.targets(phase, start: "hey sky", remote: config)
        #expect(WakePhrase.match("Hey, Mini!", in: targets) == WakePhrase(text: "hey mini", command: .on, remote: true))
        #expect(WakePhrase.match("goodbye mini", in: targets)?.command == .off)
        #expect(WakePhrase.match("hey sky", in: targets) == (phase == .off ? WakePhrase.target(phase, start: "hey sky") : nil))
        #expect(WakePhrase.match("goodbye sky", in: targets) == (phase == .working ? WakePhrase.target(phase, start: "hey sky") : nil))
    }
    config.start = "open studio"
    config.stop = "mute studio"
    let targets = WakePhrase.targets(.listening, start: "hey sky", remote: config)
    #expect(WakePhrase.match("hey mini", in: targets) == nil)
    #expect(WakePhrase.match("open studio", in: targets)?.remote == true)
    #expect(WakePhrase.match("mute studio", in: targets)?.command == .off)
    config.mode = .receive
    #expect(WakePhrase.targets(.unknown, start: "hey sky", remote: config).isEmpty)
}

@Test func validateRemoteConfiguration() throws {
    var config = RemoteConfig(mode: .send)
    #expect(config.problem(local: "hey sky") != nil)
    config.host = "studio.example.ts.net"
    config.mac = "02:11:22:33:44:55"
    #expect(config.problem(local: "hey sky") == nil)
    #expect(config.packet(for: .on)?.count == 102)
    #expect(config.packet(for: .off) == nil && config.packet(for: .status) == nil)
    #expect(config.problem(local: "Hey MINI!") != nil)
    config.start = "goodbye sky"
    #expect(config.problem(local: "hey sky") != nil)
    config.start = "hey mini"
    config.port = "65536"
    #expect(config.problem(local: "hey sky") != nil)
    config.port = "0"
    #expect(config.endpointPort == nil)
    config.port = "4433"
    config.mac = "invalid"
    #expect(config.problem(local: "hey sky") != nil)
    let secret = RemoteKey.generate()
    #expect(RemoteKey.decode(secret.base64EncodedString()) == secret)
    #expect(RemoteKey.decode("short") == nil)
    let settings = try JSONEncoder().encode(config)
    #expect(try JSONDecoder().decode(RemoteConfig.self, from: settings) == config)
}

@Test func pasteConnectionInfo() throws {
    let key = RemoteKey.generate()
    for mac in ["", "02:11:22:33:44:55"] {
        let info = ConnectionInfo(host: "studio.local", port: "52525", mac: mac, key: key)
        let pasted = try #require(ConnectionInfo.parse(try info.clipboardText()))
        var draft = RemoteConfig(mode: .send, mac: "02:99:88:77:66:55", start: "hey studio", stop: "mute studio")
        pasted.apply(to: &draft)
        #expect(draft.host == "studio.local" && draft.port == "52525" && draft.mac == mac)
        #expect(draft.start == "hey studio" && draft.stop == "mute studio" && draft.mode == .send)
        #expect(pasted.key == key)
        let saved = try JSONEncoder().encode(draft)
        #expect(!String(decoding: saved, as: UTF8.self).contains(key.base64EncodedString()))
    }
}

@Test func rejectInvalidConnectionInfo() throws {
    let key = RemoteKey.generate()
    let invalid = [
        ConnectionInfo(host: "bad host", port: "1234", mac: "", key: key),
        ConnectionInfo(host: "studio.local", port: "0", mac: "", key: key),
        ConnectionInfo(host: "studio.local", port: "1234", mac: "bad", key: key),
        ConnectionInfo(host: "studio.local", port: "1234", mac: "", key: Data())
    ]
    for info in invalid {
        let text = try info.clipboardText()
        #expect(ConnectionInfo.parse(text) == nil)
    }
    #expect(ConnectionInfo.parse("skyd-v1:invalid") == nil)
}
