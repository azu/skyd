import AVFoundation
import Speech
import Testing
@testable import Skyd

@Test func wakePermissionOrderAndSettingsLinks() {
    #expect(WakeAccess(microphone: .notDetermined, speech: .notDetermined) == .askMicrophone)
    #expect(WakeAccess(microphone: .authorized, speech: .notDetermined) == .askSpeech)
    #expect(WakeAccess(microphone: .authorized, speech: .authorized) == .ready)
    #expect(WakeAccess(microphone: .denied, speech: .authorized).settingsLink?.pane == "Privacy_Microphone")
    #expect(WakeAccess(microphone: .authorized, speech: .denied).settingsLink?.pane == "Privacy_SpeechRecognition")
    #expect(WakeAccess(microphone: .restricted, speech: .authorized) == .blockedMicrophone)
    #expect(WakeAccess(microphone: .authorized, speech: .restricted) == .blockedSpeech)
}

@Test func wakePermissionPersistence() throws {
    let suite = "skyd.tests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(true, forKey: "wake")
    let state = WakePermissions(defaults: defaults, initial: .blockedMicrophone)
    #expect(!state.enabled && !defaults.bool(forKey: "wake"))
    state.beginRequest()
    state.sync(.askSpeech)
    #expect(state.requesting && !state.enabled && !defaults.bool(forKey: "wake"))
    state.finish(.blockedSpeech)
    #expect(!state.requesting && !state.enabled && !defaults.bool(forKey: "wake"))
    state.sync(.ready)
    #expect(!state.enabled)
    state.beginRequest()
    state.finish(.ready)
    #expect(state.enabled && defaults.bool(forKey: "wake"))
    let restored = WakePermissions(defaults: defaults, initial: .ready)
    #expect(restored.enabled)
    restored.sync(.blockedMicrophone)
    #expect(!restored.enabled && !defaults.bool(forKey: "wake"))
    restored.sync(.ready)
    #expect(!restored.enabled)
}
