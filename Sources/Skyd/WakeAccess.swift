import AVFoundation
import Combine
import Speech

enum WakeAccess: Equatable {
    case ready, askMicrophone, askSpeech, blockedMicrophone, blockedSpeech

    init(microphone: AVAuthorizationStatus, speech: SFSpeechRecognizerAuthorizationStatus) {
        if microphone != .authorized {
            self = microphone == .notDetermined ? .askMicrophone : .blockedMicrophone
        } else if speech != .authorized {
            self = speech == .notDetermined ? .askSpeech : .blockedSpeech
        } else {
            self = .ready
        }
    }

    static var current: Self {
        Self(microphone: AVCaptureDevice.authorizationStatus(for: .audio),
             speech: SFSpeechRecognizer.authorizationStatus())
    }

    var settingsLink: (title: String, pane: String)? {
        switch self {
        case .blockedMicrophone: return (localized("マイクのアクセスを許可…"), "Privacy_Microphone")
        case .blockedSpeech: return (localized("音声認識を許可…"), "Privacy_SpeechRecognition")
        default: return nil
        }
    }
}

// Only an explicit enable request may turn the preference on.
final class WakePermissions: ObservableObject {
    @Published private(set) var access: WakeAccess
    @Published private(set) var requesting = false
    @Published private(set) var enabled: Bool
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, initial: WakeAccess = .current) {
        self.defaults = defaults
        access = initial
        enabled = defaults.bool(forKey: "wake") && initial == .ready
        if !enabled && defaults.bool(forKey: "wake") { defaults.set(false, forKey: "wake") }
    }

    func sync(_ current: WakeAccess = .current) {
        if access != current { access = current }
        if current != .ready && enabled { setEnabled(false) }
    }

    private func setEnabled(_ value: Bool) {
        enabled = value
        defaults.set(value, forKey: "wake")
    }

    func toggle(refresh: @escaping () -> Void, openSettings: @escaping () -> Void) {
        guard !requesting else { return }
        if enabled { setEnabled(false); refresh(); return }
        sync()
        if access.settingsLink != nil { openSettings(); return }
        beginRequest()
        requestNext(refresh: refresh)
    }

    func beginRequest() {
        requesting = true
    }

    private func requestNext(refresh: @escaping () -> Void) {
        let previous = access
        let complete = {
            DispatchQueue.main.async {
                self.sync()
                if previous == .askMicrophone && self.access == .askSpeech {
                    self.requestNext(refresh: refresh)
                    return
                }
                self.finish(self.access)
                refresh()
            }
        }
        switch previous {
        case .askMicrophone: AVCaptureDevice.requestAccess(for: .audio) { _ in complete() }
        case .askSpeech: SFSpeechRecognizer.requestAuthorization { _ in complete() }
        default: complete()
        }
    }

    func finish(_ current: WakeAccess) {
        guard requesting else { return }
        sync(current)
        requesting = false
        setEnabled(current == .ready)
    }
}
