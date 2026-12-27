import Testing
@testable import Skyd

private final class Screen: DisplayPower {
    var events = [String]()
    var held = false
    func wake() { events.append("wake") }
    func keepAwake() { held = true; events.append("hold") }
    func stop() { held = false; events.append("stop") }
}

@Test func remoteDisplayFollowsReceiverVoice() {
    let screen = Screen()
    let display = RemoteDisplay(power: screen)
    func run(_ command: Command?, _ phase: Phase, remote: Bool = true, error: String? = nil) {
        let result = display.run(command, remote: remote) {
            screen.events.append("observe")
            return Report(sample: Observation(phase: phase), error: error)
        }
        #expect(result.sample.phase == phase)
        #expect(result.error == error)
    }
    run(.on, .listening, remote: false)
    run(.status, .listening)
    #expect(screen.events == ["observe", "observe"])
    run(.on, .unverified)
    #expect(screen.events.suffix(3) == ["wake", "observe", "hold"])
    run(nil, .working, remote: false)
    run(nil, .listening, remote: false)
    run(.off, .listening, error: "mute failed")
    #expect(screen.held)
    run(nil, .taskOnly, remote: false)
    #expect(!screen.held)
    run(.on, .listening)
    run(.off, .off, remote: false)
    #expect(!screen.held)
    run(.on, .listening)
    run(.off, .taskOnly)
    #expect(!screen.held)
}

@Test func remoteDisplayReleasesOnFailureOrLossOfVoice() {
    let screen = Screen()
    let display = RemoteDisplay(power: screen)
    _ = display.run(.on, remote: true) {
        Report(sample: Observation(phase: .off), error: "start failed")
    }
    #expect(screen.events == ["wake", "stop"])
    for phase in [Phase.closed, .unknown, .off, .taskOnly] {
        _ = display.run(.on, remote: true) { Report(sample: Observation(phase: .working)) }
        #expect(screen.held)
        _ = display.run(nil, remote: false) { Report(sample: Observation(phase: phase)) }
        #expect(!screen.held)
    }
}
