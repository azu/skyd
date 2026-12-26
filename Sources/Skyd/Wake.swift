import AVFoundation
import Speech
import OSLog

final class Wake {
    private static let logger = Logger(subsystem: "com.github.azu.skyd", category: "Wake")

    enum Failure {
        case microphone, recognition, settings

        static func speech(_ error: NSError) -> Self {
            error.domain == "kLSRErrorDomain" && error.code == 201 ? .settings : .recognition
        }

        var delay: Int {
            switch self {
            case .microphone: return 5
            case .recognition: return 2
            case .settings: return 30
            }
        }

        var hint: String {
            switch self {
            case .microphone: return "マイクを開始できません"
            case .recognition: return "合言葉の認識を再試行します"
            case .settings: return "音声入力とSiriの設定を確認"
            }
        }

        func message(_ error: NSError, locale: String) -> String {
            // Error descriptions and userInfo can contain user input.
            "stage=\(self == .microphone ? "microphone" : "recognition") locale=\(locale) domain=\(error.domain) code=\(error.code) retry=\(delay)s"
        }
    }

    private func failed(_ stage: Failure, error: Error, locale: String) {
        stop()
        retry = Date().addingTimeInterval(TimeInterval(stage.delay))
        issue = stage.hint
        let message = stage.message(error as NSError, locale: locale)
        Self.logger.error("\(message, privacy: .public)")
    }

    let trigger: (WakePhrase) -> Void
    private var engine: AVAudioEngine?
    private var recognition: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var generation = 0
    private var started = Date.distantPast
    private var retry = Date.distantPast
    private var activePhrases: [WakePhrase] = []
    private(set) var issue: String?
    var listening: Bool { engine?.isRunning == true }

    init(trigger: @escaping (WakePhrase) -> Void) { self.trigger = trigger }

    func requestPermissions() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if granted { SFSpeechRecognizer.requestAuthorization { _ in } }
        }
    }

    func stop() {
        generation += 1
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        issue = nil
    }

    // Called on the main thread by the same tick that refreshes the overlay.
    func update(targets: [WakePhrase]) {
        guard let target = targets.first else { stop(); return }
        if listening && activePhrases == targets && Date().timeIntervalSince(started) < 50 { return }
        guard Date() >= retry else { return }
        stop()
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              SFSpeechRecognizer.authorizationStatus() == .authorized else {
            issue = "マイクと音声認識の許可が必要です"
            return
        }
        let phrase = target.text
        let locale = phrase.allSatisfy(\.isASCII) ? "en-US" : "ja-JP"
        guard let service = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              service.supportsOnDeviceRecognition, service.isAvailable else {
            issue = "端末内の音声認識が使えません（\(locale)）"
            retry = Date().addingTimeInterval(10)
            return
        }
        let mic = AVAudioEngine()
        let node = mic.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0 && format.channelCount > 0 else {
            issue = "マイクが見つかりません"
            retry = Date().addingTimeInterval(5)
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = targets.map(\.text)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine = mic
        do { try mic.start() } catch {
            failed(.microphone, error: error, locale: locale)
            return
        }
        recognizer = service
        activePhrases = targets
        started = Date()
        let token = generation
        recognition = service.recognitionTask(with: request) { [weak self] result, error in
            let match = result.flatMap { WakePhrase.match($0.bestTranscription.formattedString, in: targets) }
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                if let match {
                    self.stop()
                    self.retry = Date().addingTimeInterval(2)
                    self.trigger(match)
                } else if let error {
                    self.failed(.speech(error as NSError), error: error, locale: locale)
                } else if result?.isFinal == true {
                    self.stop()
                    self.retry = Date().addingTimeInterval(2)
                }
            }
        }
    }
}
