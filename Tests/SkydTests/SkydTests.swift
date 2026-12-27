import Testing
import Foundation
import SQLite3
@testable import Skyd

private final class Fake: Driver {
    var trusted = true
    var now = 0.0
    var value = Observation(phase: .listening, pid: 42)
    var actions: [Action] = []
    var fail = false
    var launchCount = 0
    var observations = [Observation]()
    func launch() -> Bool {
        launchCount += 1
        value.phase = .off
        return true
    }
    func observe() -> Observation {
        if !observations.isEmpty { value = observations.removeFirst() }
        return value
    }
    func press(_ action: Action, expected: Observation, automatic: Bool) -> Bool {
        if automatic { #expect(action == .mute && expected.phase == .listening) }
        actions.append(action)
        if !fail {
            switch action {
            case .start: value.phase = .listening
            case .mute: value.phase = .taskOnly
            }
        }
        return true
    }
    lazy var monitor = Supervisor(self, now: { self.now }, sleep: { self.now += 0.2 })
    @discardableResult func advance(_ seconds: Int) -> Report {
        for _ in 0..<seconds { now += 1; _ = monitor.run() }
        return monitor.run(.status)
    }
}

@Test func defaultIdleFromEightToOneHundredTwentyEight() {
    let d = Fake()
    #expect(d.monitor.run().remaining == 120)
    d.advance(2)
    d.value.phase = .working
    d.advance(5)
    d.value.phase = .listening
    #expect(d.advance(1).remaining == 120)
    #expect(d.advance(119).remaining == 1)
    #expect(d.actions.isEmpty)
    #expect(d.advance(1).sample.phase == .taskOnly)
    #expect(d.actions == [.mute])
    #expect(d.now == 128)
}

@Test func silentExternalStartAndIdempotence() {
    let d = Fake()
    d.monitor.limit = 12
    #expect(d.monitor.run().remaining == 12)
    d.advance(6)
    #expect(d.monitor.run(.on).remaining == 6)
    #expect(d.advance(6).sample.phase == .taskOnly)
    #expect(d.actions == [.mute])
    #expect(d.monitor.run(.off).ok)
    #expect(d.actions == [.mute])
}

@Test func renewedActivityRestoresBorder() {
    let d = Fake()
    _ = d.monitor.run()
    d.advance(119)
    d.value.activity = "new command"
    #expect(d.advance(1).remaining == 120)
    #expect(d.actions.isEmpty)
    d.advance(119)
    d.observations = [d.value, Observation(phase: .working)]
    #expect(d.advance(1).remaining == nil)
    #expect(d.actions.isEmpty)
    d.value.phase = .listening
    #expect(d.advance(1).remaining == 120)
}

@Test func interruptedObservationsReset() {
    let d = Fake()
    for phase in [Phase.working, .unknown, .closed, .taskOnly, .unverified] {
        d.value.phase = .listening
        _ = d.monitor.run()
        d.advance(119)
        d.value.phase = phase
        #expect(d.advance(1).remaining == nil)
        #expect(d.actions.isEmpty)
    }
    d.value.phase = .listening
    _ = d.monitor.run()
    d.now += 45
    #expect(d.monitor.run().remaining == 120)
    d.advance(119)
    d.value.pid += 1
    #expect(d.advance(1).remaining == 120)
}

@Test func manualOffKeepsTask() {
    let d = Fake()
    _ = d.monitor.run()
    d.advance(119)
    d.value.phase = .working
    let r = d.monitor.run(.off)
    #expect(r.ok && r.sample.phase == .taskOnly)
    #expect(r.message.contains("voice=off task=active"))
    d.advance(60)
    #expect(d.actions == [.mute])
}

@Test func closedAndPermissionDenied() {
    let d = Fake()
    d.value.phase = .closed
    d.trusted = false
    #expect(!d.monitor.run(.on).ok)
    #expect(d.monitor.run(.off).ok)
    #expect(d.monitor.run(.status).sample.phase == .closed)
    #expect(d.launchCount == 0)
    d.trusted = true
    #expect(d.monitor.run(.on).sample.phase == .listening)
    #expect(d.launchCount == 1)
    #expect(d.actions == [.start])
}

@Test func failureIsNotSuccess() {
    let d = Fake()
    d.fail = true
    d.monitor.limit = 2
    _ = d.monitor.run()
    d.now = 2
    #expect(d.monitor.run(.status).remaining == 0)
    #expect(d.actions.isEmpty)
    let report = d.monitor.run()
    #expect(!report.ok && report.sample.phase == .listening)
    #expect(d.actions == [.mute])
    #expect(!d.monitor.run(.off).ok)
    #expect(!Phase.unknown.confirms(.mute))
    #expect(Phase.taskOnly.confirms(.mute))
}

@Test func indicatorsRequirePositiveEvidence() {
    var flags = Indicators()
    flags.include("Stop Skydive")
    #expect(flags.phase == .unverified)
    flags.include("Listening")
    #expect(flags.phase == .listening)
    flags.include("Thinking")
    #expect(flags.phase == .working)
    flags.include("Unmute microphone")
    #expect(flags.phase == .unverified)
}

@Test func phraseMatching() {
    #expect(WakePhrase.matches("Hey, SKY!", phrase: "hey sky"))
    #expect(WakePhrase.matches("へい スカイ", phrase: "hey sky"))
    #expect(WakePhrase.matches("ねえ パソコン", phrase: "ねえぱそこん"))
    #expect(!WakePhrase.matches("hey skydiver", phrase: "hey sky"))
    #expect(!WakePhrase.matches("sky", phrase: "hey sky"))
    #expect(!WakePhrase.matches("something", phrase: " "))
}

@Test func historyActivityAtMuteDeadlineRestartsCountdown() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let task = folder.appendingPathComponent("task")
    try FileManager.default.createDirectory(at: task, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var db: OpaquePointer?
    try #require(sqlite3_open(task.appendingPathComponent("primary.sqlite3").path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    func run(_ sql: String) throws { try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK) }
    try run("CREATE TABLE history_items (kind TEXT, created REAL)")
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    func latest() -> String? { History.latest(in: folder, kinds: HistoryKind.enabled(in: defaults)) }
    #expect(HistoryKind.enabled(in: defaults) == HistoryKind.allCases)
    #expect(latest() == nil)
    try run("INSERT INTO history_items VALUES ('command', 1)")
    let d = Fake()
    let initial = try #require(latest())
    d.value.activity = initial
    #expect(d.monitor.run(.on).remaining == 120)
    for kind in ["command_result", "command", "user_text", "reasoning", "reasoning"] {
        #expect(d.advance(119).remaining == 1)
        try run("INSERT INTO history_items VALUES ('\(kind)', 2)")
        var fresh = d.value
        fresh.activity = latest()
        // The new row becomes visible only on the final check before muting.
        d.observations = [d.value, fresh]
        #expect(d.advance(1).remaining == 120)
        #expect(d.actions.isEmpty)
    }
    try run("INSERT INTO history_items VALUES ('unrelated', 5)")
    #expect(latest() == d.value.activity)
    #expect(d.advance(120).sample.phase == .taskOnly)
    #expect(d.actions == [.mute])

    for kind in HistoryKind.allCases {
        defaults.set(false, forKey: kind.key)
        #expect(HistoryKind.enabled(in: defaults) == HistoryKind.allCases.filter { $0 != kind })
        let before = latest()
        try run("INSERT INTO history_items VALUES ('\(kind.rawValue)', 6)")
        #expect(latest() == before)
        defaults.set(true, forKey: kind.key)
        #expect(latest() != before)
    }
    for kind in HistoryKind.allCases { defaults.set(false, forKey: kind.key) }
    #expect(latest() == nil)
}

@Test func pipeRoundTrip() throws {
    let directory = "/tmp/skyd-test-" + UUID().uuidString
    defer { try? FileManager.default.removeItem(atPath: directory) }
    let control = Control(directory: directory)
    #expect(!control.request(.on).0)
    try #require(control.start { command, reply in
        reply(Report(sample: Observation(phase: command == .on ? .listening : .unknown)))
    })
    #expect(control.request(.on).1.contains("voice=on"))
    #expect(!control.request(.status).0)
}

@Test func goodbyeOnlyWhileVoiceIsOn() throws {
    let d = Fake()
    let target = try #require(WakePhrase.target(.listening, start: "hey sky"))
    #expect(target.command == .off)
    #expect(WakePhrase.matches("Goodbye, Sky!", phrase: target.text))
    #expect(WakePhrase.matches("goodby sky", phrase: target.text))
    #expect(!WakePhrase.matches("hey sky", phrase: target.text))
    _ = d.monitor.run()
    d.advance(119)
    let result = d.monitor.run(target.command)
    #expect(result.sample.phase == .taskOnly)
    #expect(d.advance(32).sample.phase == .taskOnly)
    #expect(WakePhrase.target(.taskOnly, start: "hey sky")?.command == .on)
    #expect(WakePhrase.target(.unknown, start: "hey sky") == nil)
    #expect(d.actions == [.mute])
}

@Test func displayShowsStateAndTime() {
    let active = Display.make(Report(sample: Observation(phase: .listening), remaining: 24), wake: true, issue: nil)
    #expect(active.title == "受付中" && active.seconds == 24 && active.border)
    #expect(active.detail.contains("goodbye sky"))
    let busy = Display.make(Report(sample: Observation(phase: .working)), wake: false, issue: nil)
    #expect(busy.title == "処理中" && busy.seconds == 120 && busy.border)
    let wake = Display.make(Report(sample: Observation(phase: .off)), wake: true, issue: nil)
    #expect(wake.title == "合言葉待ち" && wake.border && wake.symbol == "ear")
}

@Test func borderReplenishes() {
    #expect(ScreenBorder.progress(seconds: 30, limit: 30) == 0)
    #expect(ScreenBorder.progress(seconds: 15, limit: 30) == 0.5)
    #expect(ScreenBorder.progress(seconds: 0, limit: 30) == 1)
    #expect(ScreenBorder.progress(seconds: nil, limit: 30) == 0)
    #expect(ScreenBorder.path(in: CGRect(x: 0, y: 0, width: 100, height: 60)).boundingBox.width == 100)
}

@Test func startupFeedback() {
    var startup = Startup()
    startup.observe(.off, at: 1)
    startup.begin(at: 2)
    #expect(startup.visible(at: 2))
    startup.observe(.off, at: 2.2) // A poll that was already in flight.
    #expect(startup.visible(at: 2.3))
    startup.observe(.unverified, at: 3, requested: true)
    #expect(startup.visible(at: 4))
    #expect(!startup.visible(at: 12))
    startup.observe(.listening, at: 5)
    #expect(!startup.visible(at: 5))
    startup.observe(.unverified, at: 6)
    #expect(!startup.visible(at: 6))
    let r = Report(sample: Observation(phase: .unknown))
    #expect(Display.make(r, wake: false, issue: nil, starting: true).title == "起動中")
    #expect(Display.make(r, wake: false, issue: "permission", starting: true).title == "要確認")
}

@Test func deadlineIsIndependentOfPollJitter() {
    let d = Fake()
    d.monitor.limit = 45
    d.now = 0.35
    let first = d.monitor.run()
    let end = first.deadline
    #expect(first.remaining == 45)
    for second in 0..<29 {
        d.now = Double(second) + (second.isMultiple(of: 2) ? 0.42 : 0.94)
        let update = d.monitor.run()
        #expect(update.deadline == end)
        #expect(update.seconds(at: 0.36 + Double(second)) == 45 - second)
    }
    d.value.phase = .working
    let working = d.monitor.run()
    #expect(working.deadline == nil)
    #expect(Display.make(working, wake: false, issue: nil, limit: 45).seconds == 45)
    d.value.phase = .listening
    #expect(d.monitor.run().remaining == 45)
    #expect(d.advance(44).remaining == 1)
    #expect(d.actions.isEmpty)
    #expect(d.advance(1).sample.phase == .taskOnly)
}

@Test func hidingSecondsOnlyAffectsTheListeningLabel() {
    let d = Fake()
    _ = d.monitor.run()
    let report = d.advance(17)
    let hidden = Display.make(report, wake: false, issue: nil, showSeconds: false)
    let shown = Display.make(report, wake: false, issue: nil)
    #expect(hidden.visibleSeconds == nil)
    #expect(shown.visibleSeconds == 103)
    #expect(hidden.seconds == shown.seconds && hidden.border)
    #expect(report.message.contains("remaining=103"))
    #expect(d.advance(102).remaining == 1)
    #expect(d.actions.isEmpty)
    #expect(d.advance(1).sample.phase == .taskOnly)
    #expect(d.actions == [.mute])
}

@Test func wakeErrorsExcludePrivateDetails() {
    let error = NSError(domain: "kAFAssistantErrorDomain", code: 1110,
                        userInfo: [NSLocalizedDescriptionKey: "private speech", "phrase": "private phrase"])
    #expect(Wake.Failure.recognition.message(error, locale: "ja-JP") ==
            "stage=recognition locale=ja-JP domain=kAFAssistantErrorDomain code=1110 retry=2s")
    #expect(Wake.Failure.microphone.message(NSError(domain: "NSOSStatusErrorDomain", code: -50), locale: "en-US") ==
            "stage=microphone locale=en-US domain=NSOSStatusErrorDomain code=-50 retry=5s")
}

@Test func disabledDictationShowsSettingsAndSlowsRetries() {
    let error = NSError(domain: "kLSRErrorDomain", code: 201)
    let failure = Wake.Failure.speech(error)
    #expect(failure.hint == "音声入力とSiriの設定を確認")
    #expect(failure.delay == 30)
    #expect(failure.message(error, locale: "en-US").hasSuffix("code=201 retry=30s"))
    for phase in [Phase.off, .listening] {
        let report = Report(sample: Observation(phase: phase))
        #expect(Display.make(report, wake: false, issue: failure.hint).detail == failure.hint)
    }
    #expect(Wake.Failure.speech(NSError(domain: "Other", code: 201)) == .recognition)
    #expect(Wake.Failure.speech(NSError(domain: "kLSRErrorDomain", code: 301)) == .recognition)
}

@Test func displayPreferencesKeepStyleAndBordersIndependent() throws {
    let name = "SkydTests." + UUID().uuidString
    let settings = try #require(UserDefaults(suiteName: name))
    defer { settings.removePersistentDomain(forName: name) }
    DisplayOption.register(in: settings)
    #expect(CornerStyle.current(settings) == .card)
    #expect(settings.bool(forKey: "edges") && settings.bool(forKey: "wakeBorder"))
    settings.set(false, forKey: "showCard")
    DisplayOption.register(in: settings)
    #expect(CornerStyle.current(settings) == .hidden)
    settings.set(CornerStyle.icon.rawValue, forKey: "cornerStyle")
    settings.set(false, forKey: "wakeBorder")
    settings.set(CardCorner.bottomLeft.rawValue, forKey: "cardCorner")
    let restored = try #require(UserDefaults(suiteName: name))
    DisplayOption.register(in: restored)
    #expect(CornerStyle.current(restored) == .icon)
    #expect(restored.bool(forKey: "edges"))
    #expect(!restored.bool(forKey: "wakeBorder"))
    #expect(CardCorner.current(restored) == .bottomLeft)
    restored.set(false, forKey: "edges")
    restored.set(CornerStyle.card.rawValue, forKey: "cornerStyle")
    #expect(!restored.bool(forKey: "edges"))
}

@Test func purpleBorderIsOnlyForWakeStandby() {
    for phase in [Phase.off, .closed, .taskOnly] {
        let report = Report(sample: Observation(phase: phase))
        let standby = Display.make(report, wake: true, issue: nil)
        #expect(standby.border && standby.seconds == nil && standby.symbol == "ear")
        let quiet = Display.make(report, wake: true, issue: nil, wakeBorder: false)
        #expect(!quiet.border && quiet.symbol == "ear")
        #expect(!Display.make(report, wake: false, issue: nil).border)
        #expect(Display.make(report, wake: false, issue: "error", wakeBorder: false).border)
    }
    for phase in [Phase.listening, .working, .unknown, .unverified] {
        let report = Report(sample: Observation(phase: phase))
        #expect(Display.make(report, wake: true, issue: nil, wakeBorder: false).border)
    }
}

@Test func cardUsesAllFourVisibleCorners() {
    let bounds = CGRect(x: 10, y: 30, width: 1000, height: 800)
    let size = CGSize(width: 342, height: 104)
    #expect(CardCorner.allCases.map { $0.frame(in: bounds, size: size).origin } == [
        CGPoint(x: 34, y: 702), CGPoint(x: 644, y: 702),
        CGPoint(x: 34, y: 54), CGPoint(x: 644, y: 54)
    ])
}

@Test func shortcutDefaultsValidationAndDisable() throws {
    let name = "SkydTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let keys = Shortcuts(defaults: defaults)
    #expect(keys.values[.start]?.label == "⌃⌥S")
    #expect(keys.values[.stop]?.label == "⌃⌥D")
    #expect(Shortcut.capture(code: 1, flags: [.shift]) == nil)
    #expect(Shortcut.capture(code: 1, flags: [.command, .shift])?.label == "⇧⌘S")
    keys.assign(VoiceKey.stop.standard, to: .start)
    #expect(keys.errors[.start] != nil)
    #expect(keys.values[.start] == VoiceKey.start.standard)
    keys.assign(.disabled, to: .start)
    let restored = Shortcuts(defaults: defaults)
    #expect(restored.values[.start] == .disabled)
    #expect(restored.values[.stop] == VoiceKey.stop.standard)
}

@Test func customStopPhraseControlsVoiceAndCard() {
    let stop = "音声ストップ"
    let config = RemoteConfig(mode: .send, host: "studio.local")
    for phase in [Phase.listening, .working, .unverified] {
        let targets = WakePhrase.targets(phase, start: "hey sky", stop: stop, remote: config)
        #expect(WakePhrase.match("音声すとっぷ", in: targets) == WakePhrase(text: stop, command: .off))
        #expect(WakePhrase.match("goodbye sky", in: targets) == nil)
        #expect(WakePhrase.match("goodbye mini", in: targets)?.remote == true)
    }
    #expect(WakePhrase.target(.off, start: "hey sky", stop: stop)?.command == .on)
    #expect(config.problem(local: "hey sky", localStop: "Goodbye, Mini!") != nil)
    let report = Report(sample: Observation(phase: .listening))
    #expect(Display.make(report, wake: true, issue: nil, stopPhrase: stop).detail.contains(stop))
}
