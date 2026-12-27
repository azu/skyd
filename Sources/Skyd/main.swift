import AppKit
import Carbon
import ServiceManagement

private func handleKey(_ next: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    var key = EventHotKeyID()
    guard let event, let context,
          GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                            nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr else { return OSStatus(eventNotHandledErr) }
    let app = Unmanaged<App>.fromOpaque(context).takeUnretainedValue()
    guard key.signature == 0x534B5944, let action = VoiceKey(rawValue: key.id) else { return OSStatus(eventNotHandledErr) }
    if !app.shortcuts.intercept(action) { app.submit(action == .start ? .on : .off) }
    return noErr
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let settings = UserDefaults.standard
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let overlay = Overlay()
    let supervisor = Supervisor(Skydive())
    let queue = DispatchQueue(label: "skyd.control")
    @MainActor lazy var updater = AppUpdater()
    let wakePermissions = WakePermissions()
    let remote = Remote()
    let remoteDisplay = RemoteDisplay()
    lazy var wake = Wake { [weak self] target in
        if target.remote { self?.remote.send(target.command) }
        else { self?.submit(target.command) }
    }
    var report = Report(sample: Observation(phase: .unknown, note: localized("確認中")))
    var startup = Startup()
    var settingsWindow: NSWindow?
    var displayTimer: Timer?
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var outstanding = 0
    var tickPending = false
    var issue: String?
    var alertUntil = Date.distantPast
    var alertText: String?
    let shortcuts = Shortcuts()
    var limit: Int { max(1, settings.integer(forKey: "seconds")) }
    var stopPhrase: String { settings.string(forKey: "stopPhrase") ?? WakePhrase.defaultStop }
    var phrase: String { settings.string(forKey: "phrase") ?? "hey sky" }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings.register(defaults: ["seconds": Countdown.defaultSeconds, "phrase": "hey sky"])
        DisplayOption.register(in: settings)
        status.button?.image = NSImage(systemSymbolName: "mic.circle", accessibilityDescription: "Skyd")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        NSApp.mainMenu = editingMenu()
        updater.start()
        if !Control().start(handler: { [weak self] cmd, reply in
            DispatchQueue.main.async { self?.submit(cmd, reply: reply) }
        }) { issue = localized("ローカル操作の受付に失敗しました") }
        remote.handle = { [weak self] command, reply in self?.submit(command, remote: true, reply: reply) }
        remote.restore(local: phrase, localStop: stopPhrase)
        startup.observe(.unknown, at: now)
        refresh()
        registerKeys()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        tick()
    }

    @objc func didWake() {
        wake.stop()
        queue.async { self.supervisor.timer = Countdown() }
        tick()
    }

    func registerKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        guard InstallEventHandler(target, handleKey, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil) == noErr
        else { issue = localized("ショートカットを登録できません"); return }
        shortcuts.register()
    }

    func tick() {
        guard !tickPending, outstanding == 0 else { return }
        tickPending = true
        submit(nil)
    }

    func submit(_ cmd: Command?, remote: Bool = false, reply: ((Report) -> Void)? = nil) {
        if cmd != nil { outstanding += 1 }
        if cmd == .on || cmd == .off { wake.stop() }
        if cmd == .on && report.sample.phase.voice != true && AXIsProcessTrusted() {
            alertText = nil
            startup.begin(at: now)
            refresh()
        }
        let seconds = limit
        queue.async {
            self.supervisor.limit = seconds
            let result = self.remoteDisplay.run(cmd, remote: remote) {
                self.supervisor.run(cmd)
            }
            reply?(result)
            DispatchQueue.main.async {
                if cmd == nil { self.tickPending = false } else { self.outstanding -= 1 }
                self.report = result
                self.startup.observe(result.sample.phase, at: self.now, requested: cmd == .on)
                if let error = result.error {
                    self.alertText = error
                    self.alertUntil = Date().addingTimeInterval(5)
                } else if cmd == .on || cmd == .off {
                    self.alertText = nil
                }
                self.refresh()
            }
        }
    }

    func refresh() {
        let authorized = AXIsProcessTrusted()
        wakePermissions.sync()
        let listen = wakePermissions.enabled && authorized && outstanding == 0
        let targets = WakePhrase.targets(report.sample.phase, start: phrase, stop: stopPhrase, remote: remote.canSend ? remote.config : nil)
        wake.update(targets: listen ? targets : [])
        render()
    }

    // Schedule digits against the original deadline rather than AX polling completion.
    func render() {
        displayTimer?.invalidate()
        let authorized = AXIsProcessTrusted()
        var current = report
        let time = now
        current.remaining = current.seconds(at: time)
        if let deadline = current.deadline, let left = current.remaining, left > 0 {
            let delay = max(0.001, deadline - time - Double(left - 1))
            let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.render() }
            RunLoop.main.add(timer, forMode: .common)
            displayTimer = timer
        }
        if Date() < alertUntil { current.error = alertText }
        let warning = authorized ? wake.issue : localized("メニューから操作権限を許可してください")
        let visual = Display.make(current, wake: wake.listening, issue: warning, limit: limit,
                                  starting: startup.visible(at: time) && authorized,
                                  showSeconds: settings.bool(forKey: "showSeconds"),
                                  wakeBorder: settings.bool(forKey: "wakeBorder"), stopPhrase: stopPhrase)
        overlay.draw(visual, deadline: visual.seconds == nil ? nil : current.deadline, limit: limit, large: settings.bool(forKey: "large"),
                     corner: CardCorner.current(settings), edges: settings.bool(forKey: "edges"),
                     style: CornerStyle.current(settings))
        status.button?.image = NSImage(systemSymbolName: visual.symbol, accessibilityDescription: visual.title)
        status.button?.toolTip = visual.title + "  " + visual.detail
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func item(_ title: String, _ action: Selector? = nil, _ checked: Bool = false) {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            row.target = self
            row.state = checked ? .on : .off
        }
        item("Skyd   ·   " + report.sample.phase.rawValue)
        if let issue { item(issue) }
        if let note = report.error ?? wake.issue { item(note) }
        if !report.sample.note.isEmpty { item(report.sample.note) }
        if !AXIsProcessTrusted() { item(localized("アクセシビリティを許可…"), #selector(permissions)) }
        menu.addItem(.separator())
        for key in VoiceKey.allCases {
            let shortcut = shortcuts.values[key] ?? .disabled
            let suffix = shortcut == .disabled ? "" : "　" + shortcut.label
            item(key.title + suffix, key == .start ? #selector(startVoice) : #selector(stopVoice))
            if let error = shortcuts.errors[key] { item(error) }
        }
        if remote.canSend {
            menu.addItem(.separator())
            item(localized("送信先　") + remote.config.host)
            if !remote.message.isEmpty { item(localized("前回の操作　") + remote.message) }
            item(localized("送信先の音声を開始"), #selector(remoteStart))
            item(localized("送信先の音声だけ停止"), #selector(remoteStop))
            item(localized("送信先の状態を確認"), #selector(remoteStatus))
        } else if !remote.message.isEmpty { item(remote.message) }
        item(localized("受付時間　%@ 秒…", String(limit)), #selector(editLimit))
        menu.addItem(.separator())
        wakePermissions.sync()
        item(localized("合言葉で起動・音声停止"), wakePermissions.requesting ? nil : #selector(toggleWake), wakePermissions.enabled)
        if wakePermissions.requesting {
            item(localized("許可を確認中…"))
        } else if let link = wakePermissions.access.settingsLink {
            item(link.title, #selector(openWakeSettings))
        }
        item(localized("起動「%@」を変更…", phrase), #selector(editPhrase))
        item(localized("音声停止「%@」を変更…", stopPhrase), #selector(editStopPhrase))
        menu.addItem(.separator())
        let style = CornerStyle.current(settings)
        let styles = NSMenu()
        for choice in CornerStyle.allCases {
            let row = styles.addItem(withTitle: choice.title, action: #selector(selectStyle(_:)), keyEquivalent: "")
            row.target = self
            row.state = choice == style ? .on : .off
            row.representedObject = choice.rawValue
        }
        item(localized("画面の隅の表示"))
        menu.items.last?.submenu = styles
        for option in DisplayOption.allCases {
            item(option.title, #selector(toggleDisplay(_:)), settings.bool(forKey: option.rawValue))
            menu.items.last?.representedObject = option.rawValue
        }
        menu.addItem(.separator())
        item(localized("ログイン時に起動"), #selector(toggleLogin), SMAppService.mainApp.status == .enabled)
        item(localized("設定…"), #selector(showSettings))
        menu.items.last?.keyEquivalent = ","
        updater.addMenuItems(to: menu)
        item(localized("Skyd を終了"), #selector(quit))
    }

    @objc func permissions() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func remoteStart() { remote.send(.on) }
    @objc func remoteStop() { remote.send(.off) }
    @objc func remoteStatus() { remote.send(.status) }
    @objc func startVoice() { submit(.on) }
    @objc func stopVoice() { submit(.off) }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func selectStyle(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let style = CornerStyle(rawValue: value) else { return }
        settings.set(style.rawValue, forKey: "cornerStyle")
        render()
    }
    @objc func toggleDisplay(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let option = DisplayOption(rawValue: key) else { return }
        settings.set(!settings.bool(forKey: option.rawValue), forKey: option.rawValue)
        render()
    }
    @objc func toggleWake() {
        wakePermissions.toggle(refresh: refresh, openSettings: openWakeSettings)
    }
    @objc func openWakeSettings() {
        guard let link = wakePermissions.access.settingsLink,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(link.pane)") else { return }
        NSWorkspace.shared.open(url)
    }
    @objc func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch { NSAlert(error: error).runModal() }
    }

    func edit(_ title: String, hint: String, value: String, validate: (String) -> Bool) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = hint
        let input = NSTextField(string: value)
        input.frame.size = NSSize(width: 280, height: 26)
        alert.accessoryView = input
        alert.addButton(withTitle: localized("保存"))
        alert.addButton(withTitle: localized("キャンセル"))
        alert.window.initialFirstResponder = input
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            let text = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if validate(text) { return text }
            alert.informativeText = localized("入力を確認してください。\n") + hint
        }
        return nil
    }
    @objc func editLimit() {
        if let value = edit(localized("受付時間（秒）"), hint: localized("受付がこの時間続くと音声だけを止めます。1〜3600 の整数を入力してください。"), value: String(limit),
                            validate: { (1...3600).contains(Int($0) ?? 0) }) {
            settings.set(Int(value), forKey: "seconds")
            tick()
        }
    }
    @objc func editPhrase() { editLocalPhrase(stopping: false) }
    @objc func editStopPhrase() { editLocalPhrase(stopping: true) }

    private func editLocalPhrase(stopping: Bool) {
        let title = stopping ? localized("音声停止の合言葉") : localized("起動の合言葉")
        let hint = localized("英語または日本語で50文字以内。他の合言葉と区別できる言葉を選んでください。")
        if let value = edit(title, hint: hint, value: stopping ? stopPhrase : phrase, validate: { candidate in
            let start = stopping ? phrase : candidate
            let stop = stopping ? candidate : stopPhrase
            return candidate.count <= 50 && !WakePhrase.normalize(candidate).isEmpty
                && !WakePhrase.matches(start, phrase: stop) && !WakePhrase.matches(stop, phrase: start)
                && remote.config.problem(local: start, localStop: stop) == nil
        }) {
            settings.set(value, forKey: stopping ? "stopPhrase" : "phrase")
            refresh()
        }
    }
}

signal(SIGPIPE, SIG_IGN)
if let argument = CommandLine.arguments.dropFirst().first, !argument.hasPrefix("-psn_") {
    guard let cmd = Command(rawValue: argument), CommandLine.arguments.count == 2 else {
        print("Usage: Skyd on | off | status")
        exit(64)
    }
    let (ok, message) = Control().request(cmd)
    print(message)
    exit(ok ? 0 : 1)
}
guard !NSScreen.screens.isEmpty else {
    fputs(localized("Skyd の起動にはディスプレイのあるログインセッションが必要です。\n"), stderr)
    exit(1)
}
let application = NSApplication.shared
let delegate = App()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
