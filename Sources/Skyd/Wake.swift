import AVFoundation
import Speech

final class Wake {
    let trigger: (Command) -> Void
    private var engine: AVAudioEngine?
    private var recognition: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var generation = 0
    private var started = Date.distantPast
    private var retry = Date.distantPast
    private var activePhrase: WakePhrase?
    private(set) var issue: String?
    var listening: Bool { engine?.isRunning == true }

    init(trigger: @escaping (Command) -> Void) { self.trigger = trigger }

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
    func update(target: WakePhrase?) {
        guard let target else { stop(); return }
        if listening && activePhrase == target && Date().timeIntervalSince(started) < 50 { return }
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
        request.contextualStrings = [phrase]
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine = mic
        do { try mic.start() } catch {
            stop()
            issue = "マイクを開始できません"
            retry = Date().addingTimeInterval(5)
            return
        }
        recognizer = service
        activePhrase = target
        started = Date()
        let token = generation
        recognition = service.recognitionTask(with: request) { [weak self] result, error in
            let match = result.map { WakePhrase.matches($0.bestTranscription.formattedString, phrase: phrase) } ?? false
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                if match {
                    self.stop()
                    self.retry = Date().addingTimeInterval(2)
                    self.trigger(target.command)
                } else if error != nil || result?.isFinal == true {
                    self.stop()
                    self.retry = Date().addingTimeInterval(2)
                    if error != nil { self.issue = "合言葉の認識を再試行します" }
                }
            }
        }
    }
}
