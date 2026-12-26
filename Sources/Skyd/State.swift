import Foundation

enum Command: String { case on, off, status }
enum Action { case start, mute }
enum Phase: String {
    case closed, off, taskOnly, listening, working, unverified, unknown
    var voice: Bool? {
        switch self {
        case .unknown: return nil
        case .closed, .off, .taskOnly: return false
        default: return true
        }
    }
    var task: Bool? {
        switch self {
        case .unknown: return nil
        case .closed, .off: return false
        default: return true
        }
    }
    func confirms(_ action: Action) -> Bool {
        switch action {
        case .start: return voice == true
        case .mute: return voice == false
        }
    }
}

struct Observation: Equatable {
    var phase: Phase
    var pid: Int32 = 0
    var activity: String?
    var note = ""
}

struct Countdown {
    static let defaultSeconds = 120
    private var previous: Observation?
    private var since: TimeInterval = 0
    private(set) var deadline: TimeInterval?
    private var last: TimeInterval = 0

    mutating func update(_ sample: Observation, at now: TimeInterval, seconds: Int) -> Int? {
        defer { previous = sample; last = now }
        guard sample.phase == .listening else { deadline = nil; return nil }
        if previous != sample || now - last > 3 || now < last { since = now }
        deadline = since + Double(seconds)
        return max(0, Int(ceil(since + Double(seconds) - now)))
    }
}

struct Startup {
    private var until: TimeInterval?
    private var last: Phase?
    private var pending = false

    mutating func begin(at now: TimeInterval) {
        until = now + 10
        pending = true
    }

    mutating func observe(_ phase: Phase, at now: TimeInterval, requested: Bool = false) {
        if pending && !requested { return }
        pending = false
        let preparing = phase == .unknown || phase == .unverified
        if preparing && (last == nil || last?.voice == false) && until == nil { until = now + 10 }
        if !preparing { until = nil }
        last = phase
    }

    func visible(at now: TimeInterval) -> Bool { pending || now < (until ?? 0) }
}

struct Report {
    let sample: Observation
    var remaining: Int?
    var deadline: TimeInterval?
    var error: String?

    func seconds(at now: TimeInterval) -> Int? {
        guard let deadline else { return remaining }
        return max(0, Int(ceil(deadline - now)))
    }
    var ok: Bool { error == nil && sample.phase != .unknown }
    var message: String {
        let phase = sample.phase
        let fields = [
            "state=\(phase.rawValue)",
            "voice=" + (phase.voice.map { $0 ? "on" : "off" } ?? "unknown"),
            "task=" + (phase.task.map { $0 ? "active" : "off" } ?? "unknown"),
            remaining.map { "remaining=\($0)" }, error ?? sample.note
        ]
        return fields.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

protocol Driver {
    var trusted: Bool { get }
    func observe() -> Observation
    func launch() -> Bool
    func press(_ action: Action, expected: Observation, automatic: Bool) -> Bool
}

// Accessed only by the control queue. Use an injected clock for deterministic tests.
final class Supervisor {
    let driver: Driver
    let now: () -> TimeInterval
    let sleep: () -> Void
    var timer = Countdown()
    var failure: String?
    var limit = Countdown.defaultSeconds

    init(_ driver: Driver, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         sleep: @escaping () -> Void = { Thread.sleep(forTimeInterval: 0.2) }) {
        self.driver = driver
        self.now = now
        self.sleep = sleep
    }

    private func read(_ value: Observation) -> Report {
        let left = timer.update(value, at: now(), seconds: limit)
        return Report(sample: value, remaining: left, deadline: timer.deadline)
    }

    private func perform(_ action: Action, _ sample: Observation, automatic: Bool = false) -> Report {
        let sent = driver.press(action, expected: sample, automatic: automatic)
        var result = driver.observe()
        let end = now() + 4
        while sent && !result.phase.confirms(action) && now() < end {
            sleep()
            result = driver.observe()
        }
        if result.phase.confirms(action) { return read(result) }
        if !sent && automatic && result != sample { return read(result) }
        var report = read(result)
        report.error = action == .start ? localized("音声開始を確認できません") : localized("停止を確認できません")
        return report
    }

    func run(_ command: Command? = nil) -> Report {
        var sample = driver.observe()
        if command == .on {
            guard driver.trusted else {
                return Report(sample: sample, error: localized("アクセシビリティの許可が必要です"))
            }
            if sample.phase == .closed || sample.phase == .unknown {
                guard sample.phase != .closed || driver.launch() else { return Report(sample: sample, error: localized("Skydive を起動できません")) }
                let end = now() + 10
                repeat {
                    sleep()
                    sample = driver.observe()
                } while (sample.phase == .closed || sample.phase == .unknown) && now() < end
                guard sample.phase != .closed else { return Report(sample: sample, error: localized("起動がタイムアウトしました")) }
            }
            if sample.phase.voice == false { return perform(.start, sample) }
        }
        if command == .off && sample.phase.voice == true { return perform(.mute, sample) }
        var report = read(sample)
        if sample.phase != .listening { failure = nil }
        // Only the periodic monitor initiates a stop. A status query is read-only.
        if command == nil && report.remaining == 0 {
            let fresh = driver.observe()
            report = read(fresh)
            if report.remaining == 0 {
                report = perform(.mute, fresh, automatic: true)
                failure = report.error
                if failure != nil {
                    timer = Countdown()
                    report.remaining = timer.update(report.sample, at: now(), seconds: limit)
                    report.deadline = timer.deadline
                }
            }
        }
        if command == nil { report.error = failure }
        return report
    }
}

struct WakePhrase: Equatable {
    static let defaultStop = "goodbye sky"
    let text: String
    let command: Command

    var remote = false

    static func targets(_ phase: Phase, start: String, stop: String = defaultStop, remote: RemoteConfig?) -> [Self] {
        var phrases = [target(phase, start: start, stop: stop)].compactMap { $0 }
        if let remote, remote.mode == .send {
            phrases.append(Self(text: remote.start, command: .on, remote: true))
            phrases.append(Self(text: remote.stop, command: .off, remote: true))
        }
        return phrases
    }

    static func match(_ heard: String, in phrases: [Self]) -> Self? {
        let matches = phrases.filter { Self.matches(heard, phrase: $0.text) }
        return matches.count == 1 ? matches.first : nil
    }

    static func target(_ phase: Phase, start: String, stop: String = defaultStop) -> Self? {
        guard let on = phase.voice else { return nil }
        return on ? Self(text: stop, command: .off) : Self(text: start, command: .on)
    }

    static func normalize(_ value: String) -> String {
        value.applyingTransform(.hiraganaToKatakana, reverse: false)?
            .lowercased().filter { $0.isLetter || $0.isNumber } ?? ""
    }
    static func matches(_ value: String, phrase: String) -> Bool {
        let key = normalize(phrase)
        let heard = normalize(value)
        if key == "heysky" {
            return ["heysky", "ヘイスカイ", "ヘイsky"].contains { heard.hasSuffix($0) }
        }
        if key == "goodbyesky" {
            return ["goodbyesky", "goodbysky", "グッバイスカイ", "グッドバイスカイ"].contains { heard.hasSuffix($0) }
        }
        return !key.isEmpty && heard.hasSuffix(key)
    }
}
