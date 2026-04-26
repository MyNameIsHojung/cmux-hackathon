import Cocoa

// MARK: - Paths
struct Paths {
    static let bundleResources: String = Bundle.main.resourcePath ?? ""
    static let assetsDir = bundleResources + "/assets"
    static let momNagBin = bundleResources + "/mom-nag"
    static let calReaderBin = bundleResources + "/cal_reader"
    static let plistTemplate = bundleResources + "/com.hojung.momnag.plist.template"

    static let dataDir: String = "\(NSHomeDirectory())/Library/Application Support/MomNag"
    static var envFile: String { "\(dataDir)/.env" }
    static var settingsFile: String { "\(dataDir)/settings.json" }
    static var eventsLog: String { "\(dataDir)/events.jsonl" }
    static var launchAgentTarget: String {
        "\(NSHomeDirectory())/Library/LaunchAgents/com.hojung.momnag.plist"
    }
}

func assetPath(_ name: String) -> String { "\(Paths.assetsDir)/\(name)" }

// MARK: - Settings (JSON-mirror of Rust struct)
class SettingsStore {
    static let shared = SettingsStore()
    var dict: [String: Any] = [:]

    init() { reload() }

    func reload() {
        if let data = FileManager.default.contents(atPath: Paths.settingsFile),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            dict = obj
        } else {
            dict = defaultSettings()
            persist()
        }
    }

    func persist() {
        try? FileManager.default.createDirectory(
            atPath: Paths.dataDir, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(
            withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
        {
            try? data.write(to: URL(fileURLWithPath: Paths.settingsFile))
        }
    }

    func bool(_ keyPath: String, _ defaultValue: Bool = false) -> Bool {
        return value(keyPath) as? Bool ?? defaultValue
    }
    func setBool(_ keyPath: String, _ v: Bool) {
        setValue(keyPath, v)
        persist()
    }

    func int(_ keyPath: String, _ defaultValue: Int = 0) -> Int {
        return value(keyPath) as? Int ?? defaultValue
    }
    func setInt(_ keyPath: String, _ v: Int) {
        setValue(keyPath, v)
        persist()
    }

    func string(_ keyPath: String, _ defaultValue: String = "") -> String {
        return value(keyPath) as? String ?? defaultValue
    }
    func setString(_ keyPath: String, _ v: String) {
        setValue(keyPath, v)
        persist()
    }

    func setDate(_ keyPath: String, _ d: Date?) {
        if let d = d {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            setValue(keyPath, f.string(from: d))
        } else {
            setValue(keyPath, NSNull())
        }
        persist()
    }

    func value(_ keyPath: String) -> Any? {
        let parts = keyPath.split(separator: ".").map(String.init)
        var node: Any? = dict
        for p in parts {
            if let m = node as? [String: Any] {
                node = m[p]
            } else {
                return nil
            }
        }
        return node
    }

    private func setValue(_ keyPath: String, _ value: Any) {
        let parts = keyPath.split(separator: ".").map(String.init)
        dict = setIn(dict: dict, parts: parts, value: value)
    }

    private func setIn(dict: [String: Any], parts: [String], value: Any) -> [String: Any] {
        var d = dict
        guard let head = parts.first else { return d }
        if parts.count == 1 {
            d[head] = value
            return d
        }
        var sub = (d[head] as? [String: Any]) ?? [:]
        sub = setIn(dict: sub, parts: Array(parts.dropFirst()), value: value)
        d[head] = sub
        return d
    }

    private func defaultSettings() -> [String: Any] {
        return [
            "muted": false,
            "snooze_until": NSNull(),
            "persona": "mom",
            "stage_thresholds": [
                "gentle_to_nagging": 10,
                "nagging_to_angry": 30,
                "angry_to_explosive": 60,
            ],
            "stage_volume": [
                "gentle": 0.55,
                "nagging": 0.75,
                "angry": 0.9,
                "explosive": 1.0,
            ],
            "popup_position": "topRight",
            "praise_enabled": true,
            "self_nag": [
                "pomodoro": ["enabled": false, "work_min": 25, "break_min": 5],
                "water": ["enabled": false, "interval_min": 60],
                "posture": ["enabled": false, "interval_min": 30],
                "sleep": ["enabled": false, "at_hour": 23],
            ],
            "reminders_enabled": false,
            "webhooks": ["slack": ""],
            "global_hotkey": "cmd+option+d",
            "custom_tone": "",
        ]
    }
}

// MARK: - Setup
class Setup {
    static func ensureDataDir() {
        try? FileManager.default.createDirectory(
            atPath: Paths.dataDir, withIntermediateDirectories: true)
    }

    static func hasValidApiKey() -> Bool {
        guard FileManager.default.fileExists(atPath: Paths.envFile),
              let content = try? String(contentsOfFile: Paths.envFile, encoding: .utf8)
        else { return false }
        // GOOGLE_API_KEY=... with non-empty value
        for line in content.split(separator: "\n") {
            let s = line.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("GOOGLE_API_KEY=") {
                let v = String(s.dropFirst("GOOGLE_API_KEY=".count))
                    .trimmingCharacters(in: .whitespaces)
                return !v.isEmpty
            }
        }
        return false
    }

    static func ensureEnvFile() -> Bool {
        if hasValidApiKey() { return true }
        let alert = NSAlert()
        alert.messageText = "엄마의 잔소리 — 초기 설정"
        alert.informativeText = "Google Generative AI API 키를 입력하세요.\n(https://aistudio.google.com/apikey 에서 발급)"
        alert.addButton(withTitle: "저장")
        alert.addButton(withTitle: "취소")
        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        textField.placeholderString = "AIzaSy..."
        alert.accessoryView = textField
        if alert.runModal() == .alertFirstButtonReturn {
            let key = textField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty { return false }
            let content = """
                GOOGLE_API_KEY=\(key)
                GEMINI_MODEL=gemini-3-flash-preview
                TTS_MODEL=gemini-3.1-flash-tts-preview
                TTS_VOICE=Pulcherrima
                RUST_LOG=mom_nag=info
                """
            try? content.write(toFile: Paths.envFile, atomically: true, encoding: .utf8)
            return true
        }
        return false
    }

    static func installLaunchAgent() {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key><string>com.hojung.momnag</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(Paths.momNagBin)</string>
                    <string>run</string>
                </array>
                <key>EnvironmentVariables</key>
                <dict>
                    <key>MOMNAG_DATA_DIR</key><string>\(Paths.dataDir)</string>
                    <key>MOMNAG_CAL_READER</key><string>\(Paths.calReaderBin)</string>
                    <key>MOMNAG_ASSETS_DIR</key><string>\(Paths.assetsDir)</string>
                    <key>RUST_LOG</key><string>mom_nag=info</string>
                </dict>
                <key>RunAtLoad</key><true/>
                <key>KeepAlive</key>
                <dict>
                    <key>SuccessfulExit</key><false/>
                    <key>Crashed</key><true/>
                </dict>
                <key>ProcessType</key><string>Interactive</string>
                <key>StandardOutPath</key><string>\(Paths.dataDir)/momnag.out.log</string>
                <key>StandardErrorPath</key><string>\(Paths.dataDir)/momnag.err.log</string>
            </dict>
            </plist>
            """
        try? plist.write(toFile: Paths.launchAgentTarget, atomically: true, encoding: .utf8)
    }

    static func loadDaemon() {
        for args in [
            ["bootout", "gui/\(getuid())/com.hojung.momnag"],
            ["bootstrap", "gui/\(getuid())", Paths.launchAgentTarget],
            ["kickstart", "-k", "gui/\(getuid())/com.hojung.momnag"],
        ] {
            let p = Process()
            p.launchPath = "/bin/launchctl"
            p.arguments = args
            try? p.run()
            p.waitUntilExit()
        }
    }
}

// MARK: - Popup Panel
class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - Flipped View (top-down layout)
class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - App Delegate
class MomNagApp: NSObject, NSApplicationDelegate, NSTextFieldDelegate {
    var statusItem: NSStatusItem!
    var popupWindow: NSPanel?
    var dismissTimer: Timer?
    var lastReadOffset: UInt64 = 0
    var pollTimer: Timer?
    var resetIconTimer: Timer?
    var currentNagText: String = ""
    var currentEventTitle: String = ""
    var currentEventId: String = ""
    var currentKind: String = "calendar"

    var statsWindow: NSWindow?
    var settingsWindow: NSWindow?
    var historyWindow: NSWindow?
    var hallWindow: NSWindow?
    var completedWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()
        Setup.ensureDataDir()
        SettingsStore.shared.reload()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIcon(idleIconName())
        rebuildMenu()

        // Only prompt if we don't have a valid API key yet
        if !Setup.hasValidApiKey() {
            if !Setup.ensureEnvFile() {
                let a = NSAlert()
                a.messageText = "API 키 없이는 동작할 수 없습니다."
                a.informativeText = "메뉴바 → API 키 재설정에서 나중에 입력할 수 있습니다."
                a.runModal()
            } else {
                Setup.installLaunchAgent()
                Setup.loadDaemon()
                let ok = NSAlert()
                ok.messageText = "✅ 설정 완료"
                ok.informativeText = "캘린더 권한 다이얼로그가 뜨면 '허용'을 클릭하세요."
                ok.runModal()
            }
        } else {
            // Idempotent: ensure LaunchAgent is registered (does nothing if already loaded)
            // Skip — user can manually restart via menu if needed
        }

        if let attrs = try? FileManager.default.attributesOfItem(atPath: Paths.eventsLog),
           let size = attrs[.size] as? UInt64 {
            lastReadOffset = size
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            self.readNewEvents()
        }

        // Global hotkey ⌘⌥D for "done" — passive monitor (no accessibility required)
        NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { event in
            let cmd = event.modifierFlags.contains(.command)
            let opt = event.modifierFlags.contains(.option)
            if cmd && opt && (event.charactersIgnoringModifiers ?? "").lowercased() == "d" {
                DispatchQueue.main.async {
                    self.markDone()
                    self.flashTrayIcon()
                }
            }
        }
    }

    func flashTrayIcon() {
        // brief visual feedback
        statusItem.button?.appearsDisabled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.statusItem.button?.appearsDisabled = false
        }
    }

    func setupMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(
            title: "엄마의 잔소리 종료",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"))
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "잘라내기", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(NSMenuItem(title: "전체 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        NSApp.mainMenu = main
    }

    func setIcon(_ name: String) {
        if let img = NSImage(contentsOfFile: assetPath(name)) {
            img.size = NSSize(width: 20, height: 20)
            statusItem.button?.image = img
        } else if let fallback = NSImage(contentsOfFile: assetPath("tray_idle.png")) {
            fallback.size = NSSize(width: 20, height: 20)
            statusItem.button?.image = fallback
        } else {
            statusItem.button?.title = "엄"
        }
    }

    func idleIconName() -> String {
        let p = SettingsStore.shared.string("persona", "mom")
        switch p {
        case "dad": return "dad_tray.png"
        case "grandma": return "grandma_tray.png"
        case "sister": return "sister_tray.png"
        default: return "tray_idle.png"
        }
    }

    func stageIconName(_ stage: String) -> String {
        let p = SettingsStore.shared.string("persona", "mom")
        switch p {
        case "dad": return "dad_\(stage).png"
        case "grandma": return "grandma_\(stage).png"
        case "sister": return "sister_\(stage).png"
        default: return "stage_\(stage).png"
        }
    }

    func praiseIconName() -> String {
        let p = SettingsStore.shared.string("persona", "mom")
        switch p {
        case "dad": return "praise_dad.png"
        case "grandma": return "praise_grandma.png"
        case "sister": return "praise_sister.png"
        default: return "praise_mom.png"
        }
    }

    func rebuildMenu() {
        let s = SettingsStore.shared
        s.reload()
        let menu = NSMenu()

        let header = NSMenuItem(title: "엄마의 잔소리", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(NSMenuItem.separator())

        addItem(menu, title: "📅 오늘 일정 보기", action: #selector(showList))
        addItem(menu, title: "✓ 잔소리 끄기 — 직전 1개", action: #selector(markDone), key: "d")
        addItem(menu, title: "✓ 모든 잔소리 끄기", action: #selector(markDoneAll))
        addItem(menu, title: "🧪 테스트 잔소리", action: #selector(testNag), key: "t")

        menu.addItem(NSMenuItem.separator())

        // Mute toggle
        let muteItem = NSMenuItem(
            title: "🔇 음소거", action: #selector(toggleMute), keyEquivalent: "m")
        muteItem.target = self
        muteItem.state = s.bool("muted") ? .on : .off
        menu.addItem(muteItem)

        // Snooze submenu
        let snoozeItem = NSMenuItem(title: "⏰ Snooze (잠시 멈춤)", action: nil, keyEquivalent: "")
        let snoozeSub = NSMenu()
        for mins in [5, 10, 30, 60] {
            let it = NSMenuItem(
                title: "\(mins)분 멈춤", action: #selector(snooze(_:)), keyEquivalent: "")
            it.target = self
            it.tag = mins
            snoozeSub.addItem(it)
        }
        snoozeSub.addItem(NSMenuItem.separator())
        let clearSnooze = NSMenuItem(
            title: "Snooze 해제", action: #selector(clearSnooze), keyEquivalent: "")
        clearSnooze.target = self
        snoozeSub.addItem(clearSnooze)
        snoozeItem.submenu = snoozeSub
        menu.addItem(snoozeItem)

        menu.addItem(NSMenuItem.separator())

        // Persona submenu
        let personaItem = NSMenuItem(
            title: "🎭 페르소나: \(personaName(s.string("persona", "mom")))", action: nil, keyEquivalent: "")
        let personaSub = NSMenu()
        for (id, name) in [("mom", "엄마"), ("dad", "아빠"), ("grandma", "할머니"), ("sister", "누나")] {
            let it = NSMenuItem(
                title: name,
                action: #selector(setPersona(_:)),
                keyEquivalent: "")
            it.target = self
            it.representedObject = id
            it.state = s.string("persona", "mom") == id ? .on : .off
            personaSub.addItem(it)
        }
        personaItem.submenu = personaSub
        menu.addItem(personaItem)

        // Self-nag submenu
        let selfItem = NSMenuItem(title: "📢 자체 정기 잔소리", action: nil, keyEquivalent: "")
        let selfSub = NSMenu()
        for (key, label) in [
            ("self_nag.pomodoro.enabled", "🍅 포모도로 (25분)"),
            ("self_nag.water.enabled", "💧 물 마시기 (1시간)"),
            ("self_nag.posture.enabled", "🪑 자세 (30분)"),
            ("self_nag.sleep.enabled", "😴 수면 (23시)"),
        ] {
            let it = NSMenuItem(
                title: label,
                action: #selector(toggleSelfNag(_:)),
                keyEquivalent: "")
            it.target = self
            it.representedObject = key
            it.state = s.bool(key) ? .on : .off
            selfSub.addItem(it)
        }
        selfItem.submenu = selfSub
        menu.addItem(selfItem)

        menu.addItem(NSMenuItem.separator())

        addItem(menu, title: "✅ 완료된 일정", action: #selector(showCompleted))
        addItem(menu, title: "📊 통계 보기", action: #selector(showStats))
        addItem(menu, title: "📜 잔소리 히스토리", action: #selector(showHistory))
        addItem(menu, title: "🏆 명예의 전당", action: #selector(showHallOfFame))
        addItem(menu, title: "⚙️ 설정...", action: #selector(showSettings))

        menu.addItem(NSMenuItem.separator())

        addItem(menu, title: "🔁 데몬 재시작", action: #selector(restartDaemon))
        addItem(menu, title: "🔑 API 키 재설정...", action: #selector(reconfigureKey))
        addItem(menu, title: "⏹ 데몬 종료", action: #selector(stopDaemon))
        addItem(menu, title: "UI 종료", action: #selector(quit), key: "q")

        statusItem.menu = menu
    }

    @discardableResult
    func addItem(_ menu: NSMenu, title: String, action: Selector, key: String = "") -> NSMenuItem
    {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        menu.addItem(it)
        return it
    }

    func personaName(_ id: String) -> String {
        switch id {
        case "dad": return "아빠"
        case "grandma": return "할머니"
        case "sister": return "누나"
        default: return "엄마"
        }
    }

    // MARK: - Event handling
    func readNewEvents() {
        guard let fh = FileHandle(forReadingAtPath: Paths.eventsLog) else { return }
        defer { try? fh.close() }
        do { try fh.seek(toOffset: lastReadOffset) } catch { return }
        let data = fh.readDataToEndOfFile()
        if data.isEmpty { return }
        lastReadOffset += UInt64(data.count)
        guard let str = String(data: data, encoding: .utf8) else { return }
        for raw in str.split(separator: "\n") {
            guard !raw.isEmpty,
                  let d = raw.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
            else { continue }
            DispatchQueue.main.async { self.handleEvent(obj) }
        }
    }

    func handleEvent(_ event: [String: Any]) {
        let stage = event["stage"] as? String ?? "gentle"
        let title = event["title"] as? String ?? ""
        let text = event["text"] as? String ?? ""
        let kind = event["kind"] as? String ?? "calendar"
        let eventId = event["event_id"] as? String ?? ""

        currentEventTitle = title
        currentEventId = eventId
        currentKind = kind
        if kind == "praise" {
            setIcon(praiseIconName())
        } else {
            setIcon(stageIconName(stage))
        }
        showPopup(stage: stage, title: title, text: text, kind: kind)
        resetIconTimer?.invalidate()
        resetIconTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { _ in
            self.setIcon(self.idleIconName())
        }
    }

    func showPopup(stage: String, title: String, text: String, kind: String) {
        popupWindow?.close()
        dismissTimer?.invalidate()

        let width: CGFloat = 540
        let height: CGFloat = 320
        guard let screen = NSScreen.main else { return }
        let pos = SettingsStore.shared.string("popup_position", "topRight")
        let frame = popupFrame(pos: pos, width: width, height: height, screen: screen)

        let win = PopupPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .stationary]
        win.isMovableByWindowBackground = true
        win.becomesKeyOnlyIfNeeded = true
        win.hidesOnDeactivate = false

        let content = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        content.wantsLayer = true
        content.layer?.cornerRadius = 18
        content.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.97).cgColor
        content.layer?.borderWidth = 1
        content.layer?.borderColor = NSColor.separatorColor.cgColor
        content.layer?.masksToBounds = true

        let imgName = (kind == "praise") ? praiseIconName() : stageIconName(stage)
        if let image = NSImage(contentsOfFile: assetPath(imgName)) {
            let iv = NSImageView(frame: NSRect(x: 18, y: 90, width: 180, height: 180))
            iv.image = image
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true
            iv.layer?.cornerRadius = 12
            iv.layer?.masksToBounds = true
            content.addSubview(iv)
        }

        let stageEmoji: String = {
            if kind == "praise" { return "🎉" }
            switch stage {
            case "gentle": return "😐"
            case "nagging": return "😒"
            case "angry": return "😡"
            case "explosive": return "🤬"
            default: return "📣"
            }
        }()

        let badge: String
        if kind == "praise" { badge = "💖" }
        else if kind.hasPrefix("self::") { badge = "📢" }
        else { badge = "📣" }
        let titleLabel = NSTextField(labelWithString: "\(stageEmoji) \(badge) \(title)")
        titleLabel.frame = NSRect(x: 216, y: 272, width: width - 232, height: 22)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.isSelectable = true
        content.addSubview(titleLabel)

        let textLabel = NSTextField(wrappingLabelWithString: text)
        textLabel.frame = NSRect(x: 216, y: 100, width: width - 232, height: 165)
        textLabel.font = .systemFont(ofSize: 18, weight: .medium)
        textLabel.maximumNumberOfLines = 5
        textLabel.lineBreakMode = .byWordWrapping
        textLabel.isSelectable = true
        textLabel.allowsEditingTextAttributes = false
        content.addSubview(textLabel)

        // Buttons row 1: Done + Close
        let doneBtn = NSButton(title: "✓ 했어!", target: self, action: #selector(dismissPopupAndDone))
        doneBtn.frame = NSRect(x: width - 124, y: 56, width: 100, height: 30)
        doneBtn.bezelStyle = .rounded
        doneBtn.keyEquivalent = "\r"
        content.addSubview(doneBtn)

        let snoozeBtn = NSButton(title: "닫기", target: self, action: #selector(dismissPopup))
        snoozeBtn.frame = NSRect(x: width - 220, y: 56, width: 80, height: 30)
        snoozeBtn.bezelStyle = .rounded
        content.addSubview(snoozeBtn)

        // Buttons row 2: 5/10/30 min snooze
        let s5 = makeSnoozeButton(min: 5, x: 216, y: 16)
        content.addSubview(s5)
        let s10 = makeSnoozeButton(min: 10, x: 280, y: 16)
        content.addSubview(s10)
        let s30 = makeSnoozeButton(min: 30, x: 350, y: 16)
        content.addSubview(s30)

        // Rating buttons
        let upBtn = NSButton(title: "👍", target: self, action: #selector(rateUp))
        upBtn.frame = NSRect(x: width - 124, y: 16, width: 44, height: 30)
        upBtn.bezelStyle = .rounded
        content.addSubview(upBtn)

        let downBtn = NSButton(title: "👎", target: self, action: #selector(rateDown))
        downBtn.frame = NSRect(x: width - 76, y: 16, width: 44, height: 30)
        downBtn.bezelStyle = .rounded
        content.addSubview(downBtn)

        // Copy + Share buttons
        let copyBtn = NSButton(title: "📋", target: self, action: #selector(copyNagText(_:)))
        copyBtn.frame = NSRect(x: 216, y: 56, width: 44, height: 30)
        copyBtn.bezelStyle = .rounded
        copyBtn.toolTip = "잔소리 텍스트 복사"
        content.addSubview(copyBtn)

        let shareBtn = NSButton(title: "📤", target: self, action: #selector(shareNag(_:)))
        shareBtn.frame = NSRect(x: 264, y: 56, width: 44, height: 30)
        shareBtn.bezelStyle = .rounded
        shareBtn.toolTip = "잔소리 공유"
        content.addSubview(shareBtn)

        currentNagText = text

        win.contentView = content
        win.orderFrontRegardless()
        popupWindow = win

        dismissTimer = Timer.scheduledTimer(withTimeInterval: 14, repeats: false) { _ in
            self.popupWindow?.close()
            self.popupWindow = nil
        }
    }

    func popupFrame(pos: String, width: CGFloat, height: CGFloat, screen: NSScreen) -> NSRect {
        let v = screen.visibleFrame
        let m: CGFloat = 24
        switch pos {
        case "topLeft": return NSRect(x: v.minX + m, y: v.maxY - height - m, width: width, height: height)
        case "bottomRight": return NSRect(x: v.maxX - width - m, y: v.minY + m, width: width, height: height)
        case "bottomLeft": return NSRect(x: v.minX + m, y: v.minY + m, width: width, height: height)
        case "center":
            return NSRect(
                x: v.midX - width / 2, y: v.midY - height / 2, width: width, height: height)
        default:
            return NSRect(x: v.maxX - width - m, y: v.maxY - height - m, width: width, height: height)
        }
    }

    func makeSnoozeButton(min: Int, x: CGFloat, y: CGFloat) -> NSButton {
        let b = NSButton(title: "+\(min)분", target: self, action: #selector(snoozeFromPopup(_:)))
        b.frame = NSRect(x: x, y: y, width: 60, height: 30)
        b.bezelStyle = .rounded
        b.tag = min
        return b
    }

    // MARK: - Actions
    @objc func toggleMute() {
        let s = SettingsStore.shared
        s.setBool("muted", !s.bool("muted"))
        rebuildMenu()
    }

    @objc func snooze(_ sender: NSMenuItem) {
        snoozeForMinutes(sender.tag)
    }

    @objc func snoozeFromPopup(_ sender: NSButton) {
        snoozeForMinutes(sender.tag)
        dismissPopup()
    }

    func snoozeForMinutes(_ minutes: Int) {
        let until = Date().addingTimeInterval(TimeInterval(minutes * 60))
        SettingsStore.shared.setDate("snooze_until", until)
        let a = NSAlert()
        a.messageText = "⏰ \(minutes)분간 잔소리 멈춤"
        a.runModal()
    }

    @objc func clearSnooze() {
        SettingsStore.shared.setDate("snooze_until", nil)
    }

    @objc func setPersona(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            SettingsStore.shared.setString("persona", id)
            setIcon(idleIconName())
            rebuildMenu()
        }
    }

    @objc func toggleSelfNag(_ sender: NSMenuItem) {
        if let key = sender.representedObject as? String {
            let s = SettingsStore.shared
            s.setBool(key, !s.bool(key))
            rebuildMenu()
        }
    }

    @objc func showList() {
        let task = Process()
        task.launchPath = "/usr/bin/open"
        task.arguments = ["-a", "Calendar"]
        try? task.run()
    }

    @objc func markDone() { runMomNag(["done"]) }
    @objc func markDoneAll() { runMomNag(["done", "--all"]) }
    @objc func testNag() { runMomNag(["test-nag", "테스트 일정", "nagging"]) }

    @objc func reconfigureKey() {
        try? FileManager.default.removeItem(atPath: Paths.envFile)
        if Setup.ensureEnvFile() {
            Setup.loadDaemon()
        }
    }

    @objc func restartDaemon() {
        Setup.installLaunchAgent()
        Setup.loadDaemon()
    }

    @objc func stopDaemon() {
        let alert = NSAlert()
        alert.messageText = "데몬을 종료하시겠습니까?"
        alert.addButton(withTitle: "종료")
        alert.addButton(withTitle: "취소")
        if alert.runModal() == .alertFirstButtonReturn {
            let task = Process()
            task.launchPath = "/bin/launchctl"
            task.arguments = ["bootout", "gui/\(getuid())/com.hojung.momnag"]
            try? task.run()
        }
    }

    @objc func quit() { NSApp.terminate(nil) }

    @objc func dismissPopup() {
        popupWindow?.close()
        popupWindow = nil
        dismissTimer?.invalidate()
    }

    @objc func dismissPopupAndDone() {
        dismissPopup()
        // kind를 우선 기준으로 분기 — empty event_id로 인한 캘린더 잘못 마킹 방지
        switch currentKind {
        case "test", "praise":
            // 테스트/칭찬 팝업 — 아무것도 안 함, 그냥 닫기
            return
        case _ where currentKind.hasPrefix("self::") || currentEventId.hasPrefix("self::"):
            let kind = String(currentEventId.dropFirst("self::".count))
            runMomNag(["ack-self", kind])
        default:
            if !currentEventId.isEmpty && currentEventId != "test" {
                runMomNag(["done", currentEventId, currentEventTitle])
            }
            // event_id 비어있으면 아무것도 안 함 (캘린더 잘못 마킹 방지)
        }
    }

    @objc func copyNagText(_ sender: NSButton) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentNagText, forType: .string)
        let original = sender.title
        sender.title = "✓"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            sender.title = original
        }
    }

    @objc func rateUp() {
        recordRating(1)
    }

    @objc func rateDown() {
        recordRating(-1)
    }

    func recordRating(_ score: Int) {
        let entry: [String: Any] = [
            "ts": ISO8601DateFormatter().string(from: Date()),
            "title": currentEventTitle,
            "text": currentNagText,
            "score": score,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry) else { return }
        let path = Paths.dataDir + "/ratings.jsonl"
        if let fh = FileHandle(forWritingAtPath: path) {
            fh.seekToEndOfFile()
            fh.write(data)
            fh.write("\n".data(using: .utf8)!)
            try? fh.close()
        } else {
            try? (String(data: data, encoding: .utf8)! + "\n").write(
                toFile: path, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Stats / History / Settings windows
    @objc func showStats() {
        if statsWindow == nil {
            statsWindow = makeWindow(title: "📊 통계", width: 480, height: 480)
        }
        let v = statsWindow!.contentView!
        v.subviews.forEach { $0.removeFromSuperview() }

        let scroll = NSScrollView(frame: v.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.string = computeStats()
        textView.autoresizingMask = [.width]

        scroll.documentView = textView
        v.addSubview(scroll)
        statsWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showHistory() {
        if historyWindow == nil {
            historyWindow = makeWindow(title: "잔소리 히스토리", width: 600, height: 480)
        }
        let v = historyWindow!.contentView!
        v.subviews.forEach { $0.removeFromSuperview() }
        let scroll = NSScrollView(frame: v.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.string = recentHistory()
        scroll.documentView = textView
        v.addSubview(scroll)
        historyWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showCompleted() {
        if completedWindow == nil {
            completedWindow = makeWindow(title: "✅ 완료된 일정", width: 640, height: 480)
        }
        renderCompleted()
        completedWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func renderCompleted() {
        guard let win = completedWindow, let v = win.contentView else { return }
        v.subviews.forEach { $0.removeFromSuperview() }

        let task = Process()
        task.launchPath = Paths.momNagBin
        task.arguments = ["completed"]
        task.environment = momnagEnv()
        let pipe = Pipe()
        task.standardOutput = pipe
        try? task.run()
        task.waitUntilExit()
        let outData = pipe.fileHandleForReading.readDataToEndOfFile()

        var entries: [[String: Any]] = []
        if let arr = (try? JSONSerialization.jsonObject(with: outData)) as? [[String: Any]] {
            entries = arr
        }

        // Always wrap in scroll view for consistent scrolling
        let scroll = NSScrollView(frame: v.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        if entries.isEmpty {
            let placeholder = FlippedView(frame: v.bounds)
            placeholder.autoresizingMask = [.width]
            let lbl = NSTextField(labelWithString: "(완료 처리된 일정 없음)\n\n팝업에서 ✓ 했어! 누르거나\n메뉴 → ✓ 잔소리 끄기로 마킹")
            lbl.frame = NSRect(x: 20, y: 40, width: v.frame.width - 40, height: 80)
            lbl.alignment = .center
            lbl.maximumNumberOfLines = 0
            lbl.textColor = .secondaryLabelColor
            placeholder.addSubview(lbl)
            scroll.documentView = placeholder
            v.addSubview(scroll)
            return
        }

        let rowH: CGFloat = 64
        let totalH = max(v.bounds.height, CGFloat(entries.count) * rowH + 20)
        let docView = FlippedView(frame: NSRect(x: 0, y: 0, width: v.frame.width, height: totalH))
        docView.autoresizingMask = [.width]

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "ko_KR")
        dateFmt.dateFormat = "M월 d일 (E) HH:mm:ss"

        var y: CGFloat = 12
        for entry in entries {
            let id = (entry["event_id"] as? String) ?? ""
            let title = (entry["title"] as? String) ?? id
            let ts = (entry["completed_at"] as? Int) ?? 0
            let date = Date(timeIntervalSince1970: TimeInterval(ts))

            let titleLbl = NSTextField(labelWithString: "✅ \(title)")
            titleLbl.frame = NSRect(x: 20, y: y, width: docView.frame.width - 160, height: 22)
            titleLbl.font = .systemFont(ofSize: 14, weight: .medium)
            docView.addSubview(titleLbl)

            let tsLbl = NSTextField(labelWithString: "완료: \(dateFmt.string(from: date))")
            tsLbl.frame = NSRect(x: 20, y: y + 24, width: docView.frame.width - 160, height: 18)
            tsLbl.font = .systemFont(ofSize: 12)
            tsLbl.textColor = .secondaryLabelColor
            docView.addSubview(tsLbl)

            let undoneBtn = NSButton(title: "↺ 해제", target: self, action: #selector(undoneRow(_:)))
            undoneBtn.frame = NSRect(x: docView.frame.width - 120, y: y + 8, width: 90, height: 32)
            undoneBtn.bezelStyle = .rounded
            undoneBtn.tag = 0
            objc_setAssociatedObject(undoneBtn, &undoneIdHandle, id, .OBJC_ASSOCIATION_RETAIN)
            docView.addSubview(undoneBtn)

            y += rowH
        }

        scroll.documentView = docView
        v.addSubview(scroll)
        docView.scroll(NSPoint(x: 0, y: 0))
    }

    @objc func undoneRow(_ sender: NSButton) {
        guard let id = objc_getAssociatedObject(sender, &undoneIdHandle) as? String else { return }
        let task = Process()
        task.launchPath = Paths.momNagBin
        task.arguments = ["undone", id]
        task.environment = momnagEnv()
        try? task.run()
        task.waitUntilExit()
        // refresh list
        renderCompleted()

        // Toast-like alert
        let a = NSAlert()
        a.messageText = "↺ 완료 해제됨"
        a.informativeText = "곧 다시 잔소리가 시작됩니다."
        a.runModal()
    }

    func momnagEnv() -> [String: String] {
        return [
            "MOMNAG_DATA_DIR": Paths.dataDir,
            "MOMNAG_CAL_READER": Paths.calReaderBin,
            "MOMNAG_ASSETS_DIR": Paths.assetsDir,
            "PATH": "/usr/bin:/bin",
        ]
    }

    @objc func showHallOfFame() {
        if hallWindow == nil {
            hallWindow = makeWindow(title: "🏆 명예의 전당", width: 540, height: 480)
        }
        let v = hallWindow!.contentView!
        v.subviews.forEach { $0.removeFromSuperview() }

        // Run mom-nag hall and capture stdout
        let task = Process()
        task.launchPath = Paths.momNagBin
        task.arguments = ["hall"]
        task.environment = [
            "MOMNAG_DATA_DIR": Paths.dataDir,
            "MOMNAG_CAL_READER": Paths.calReaderBin,
            "MOMNAG_ASSETS_DIR": Paths.assetsDir,
            "PATH": "/usr/bin:/bin",
        ]
        let pipe = Pipe()
        task.standardOutput = pipe
        try? task.run()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? "(빈 결과)"

        let scroll = NSScrollView(frame: v.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.string = output
        scroll.documentView = textView
        v.addSubview(scroll)
        hallWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func shareNag(_ sender: NSButton) {
        let picker = NSSharingServicePicker(items: [currentNagText])
        picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: "설정", width: 540, height: 560)
        }
        let v = settingsWindow!.contentView!
        v.subviews.forEach { $0.removeFromSuperview() }

        // Scroll view wrapping the content
        let scroll = NSScrollView(frame: v.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        let totalHeight: CGFloat = 760
        let docView = FlippedView(frame: NSRect(x: 0, y: 0, width: v.bounds.width, height: totalHeight))
        docView.autoresizingMask = [.width]

        buildSettingsContent(in: docView, totalHeight: totalHeight)

        scroll.documentView = docView
        v.addSubview(scroll)
        // Scroll to top
        docView.scroll(NSPoint(x: 0, y: 0))

        settingsWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func makeWindow(title: String, width: CGFloat, height: CGFloat) -> NSWindow {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered, defer: false)
        w.title = title
        w.center()
        w.isReleasedWhenClosed = false
        return w
    }

    func computeStats() -> String {
        guard let data = FileManager.default.contents(atPath: Paths.eventsLog),
              let str = String(data: data, encoding: .utf8)
        else { return "이벤트 기록 없음" }

        var total = 0
        var byStage: [String: Int] = [:]
        var byTitle: [String: Int] = [:]
        var bySource: [String: Int] = [:]
        for line in str.split(separator: "\n") {
            guard let d = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
            else { continue }
            total += 1
            let stage = (obj["stage"] as? String) ?? "?"
            byStage[stage, default: 0] += 1
            let title = (obj["title"] as? String) ?? "?"
            byTitle[title, default: 0] += 1
            let kind = (obj["kind"] as? String) ?? "calendar"
            let source: String
            if kind == "praise" { source = "칭찬" }
            else if kind.hasPrefix("self::") { source = "자체 정기" }
            else { source = "캘린더" }
            bySource[source, default: 0] += 1
        }

        func pad(_ str: String, to width: Int) -> String {
            let extra = max(0, width - str.count)
            return str + String(repeating: " ", count: extra)
        }

        let stageNames: [(String, String)] = [
            ("gentle", "😐 가볍게"),
            ("nagging", "😒 잔소리"),
            ("angry", "😡 짜증"),
            ("explosive", "🤬 폭발"),
            ("praise", "🎉 칭찬"),
        ]

        var s = "📊 잔소리 통계\n\n"
        s += "총 발사: \(total)회\n\n"
        s += "단계별:\n"
        for (key, label) in stageNames {
            let cnt = byStage[key] ?? 0
            if cnt > 0 || key != "praise" {
                s += "  " + pad(label, to: 12) + " \(cnt)회\n"
            }
        }
        s += "\n출처:\n"
        for (k, v) in bySource.sorted(by: { $0.value > $1.value }) {
            s += "  " + pad(k, to: 12) + " \(v)회\n"
        }
        s += "\n자주 까먹은 일정 TOP 5:\n"
        for (i, (title, n)) in byTitle.sorted(by: { $0.value > $1.value }).prefix(5).enumerated() {
            s += "  \(i + 1). \(title) — \(n)회\n"
        }
        return s
    }

    func recentHistory() -> String {
        guard let data = FileManager.default.contents(atPath: Paths.eventsLog),
              let str = String(data: data, encoding: .utf8)
        else { return "(기록 없음)" }
        let lines = str.split(separator: "\n").suffix(100)
        var out = ""
        for line in lines {
            guard let d = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
            else { continue }
            let ts = (obj["ts"] as? String)?.prefix(19) ?? "?"
            let stage = (obj["stage"] as? String) ?? ""
            let title = (obj["title"] as? String) ?? ""
            let text = (obj["text"] as? String) ?? ""
            out += "[\(ts)] [\(stage)] \(title)\n  → \(text)\n\n"
        }
        return out.isEmpty ? "(기록 없음)" : out
    }

    func buildSettingsContent(in v: NSView, totalHeight: CGFloat) {
        let s = SettingsStore.shared
        var y: CGFloat = 20

        func addHeader(_ text: String) {
            let h = NSTextField(labelWithString: text)
            h.font = .boldSystemFont(ofSize: 14)
            h.frame = NSRect(x: 20, y: y, width: v.frame.width - 40, height: 22)
            v.addSubview(h)
            y += 30
        }

        func addRow(_ label: String, _ control: NSView) {
            let lbl = NSTextField(labelWithString: label)
            lbl.frame = NSRect(x: 20, y: y + 4, width: 180, height: 22)
            lbl.font = .systemFont(ofSize: 13)
            v.addSubview(lbl)
            control.frame = NSRect(x: 210, y: y, width: v.frame.width - 230, height: 26)
            v.addSubview(control)
            y += 36
        }

        addHeader("⏱ 단계 전환 임계 (분)")
        for (key, label) in [
            ("stage_thresholds.gentle_to_nagging", "😐 가볍게 → 😒 잔소리"),
            ("stage_thresholds.nagging_to_angry", "😒 잔소리 → 😡 짜증"),
            ("stage_thresholds.angry_to_explosive", "😡 짜증 → 🤬 폭발"),
        ] {
            let stepper = NSStepper()
            stepper.minValue = 1
            stepper.maxValue = 240
            stepper.intValue = Int32(s.int(key, 10))
            stepper.target = self
            stepper.action = #selector(thresholdChanged(_:))
            objc_setAssociatedObject(stepper, &thresholdKeyHandle, key, .OBJC_ASSOCIATION_RETAIN)

            let valLabel = NSTextField(labelWithString: "\(s.int(key, 10))분")
            valLabel.frame = NSRect(x: 0, y: 0, width: 60, height: 22)
            objc_setAssociatedObject(stepper, &thresholdLabelHandle, valLabel, .OBJC_ASSOCIATION_RETAIN)

            let row = NSStackView(views: [stepper, valLabel])
            row.orientation = .horizontal
            row.spacing = 8
            addRow(label, row)
        }

        y += 12
        addHeader("🔊 단계별 볼륨")
        for (key, label) in [
            ("stage_volume.gentle", "😐 가볍게"),
            ("stage_volume.nagging", "😒 잔소리"),
            ("stage_volume.angry", "😡 짜증"),
            ("stage_volume.explosive", "🤬 폭발"),
        ] {
            let slider = NSSlider(
                value: (s.value(key) as? Double) ?? 0.7,
                minValue: 0, maxValue: 1.0,
                target: self, action: #selector(volumeChanged(_:)))
            objc_setAssociatedObject(slider, &volumeKeyHandle, key, .OBJC_ASSOCIATION_RETAIN)
            addRow(label, slider)
        }

        y += 12
        addHeader("📍 팝업 위치")
        let popup = NSPopUpButton()
        let positions = [
            ("topRight", "우상"), ("topLeft", "좌상"),
            ("bottomRight", "우하"), ("bottomLeft", "좌하"),
            ("center", "중앙"),
        ]
        for (id, label) in positions {
            popup.addItem(withTitle: label)
            popup.lastItem?.representedObject = id
        }
        popup.target = self
        popup.action = #selector(popupPositionChanged(_:))
        let cur = s.string("popup_position", "topRight")
        popup.selectItem(at: positions.firstIndex(where: { $0.0 == cur }) ?? 0)
        addRow("팝업 위치", popup)

        y += 12
        addHeader("🤝 Slack 웹훅 URL (선택)")
        let webhookField = NSTextField()
        webhookField.stringValue = s.string("webhooks.slack")
        webhookField.placeholderString = "https://hooks.slack.com/..."
        webhookField.target = self
        webhookField.action = #selector(webhookChanged(_:))
        (webhookField.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = true
        webhookField.delegate = self
        webhookField.tag = 1001
        addRow("Slack 주소", webhookField)

        y += 12
        addHeader("🎨 커스텀 톤 가이드 (선택)")
        let toneField = NSTextField()
        toneField.stringValue = s.string("custom_tone")
        toneField.placeholderString = "예: '우리 엄마는 사투리를 써'"
        toneField.target = self
        toneField.action = #selector(customToneChanged(_:))
        (toneField.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = true
        toneField.delegate = self
        toneField.tag = 1002
        addRow("톤 가이드", toneField)

        // 톤 테스트 버튼
        let toneTestBtn = NSButton(title: "💬 이 톤으로 테스트 잔소리 발사", target: self, action: #selector(testToneNag))
        toneTestBtn.frame = NSRect(x: 20, y: y, width: v.frame.width - 40, height: 30)
        toneTestBtn.bezelStyle = .rounded
        v.addSubview(toneTestBtn)
        y += 40

        // 칭찬 모드 토글
        y += 12
        addHeader("🎉 칭찬 모드")
        let praiseSwitch = NSButton(checkboxWithTitle: "일정 완료 시 칭찬 발사", target: self, action: #selector(praiseToggled(_:)))
        praiseSwitch.state = s.bool("praise_enabled", true) ? .on : .off
        addRow("칭찬", praiseSwitch)

        // 명시적 저장 + 닫기 버튼
        y += 24
        let saveBtn = NSButton(title: "💾 저장됨 (자동)", target: nil, action: nil)
        saveBtn.frame = NSRect(x: 20, y: y, width: 200, height: 28)
        saveBtn.isBordered = false
        saveBtn.isEnabled = false
        v.addSubview(saveBtn)

        let closeBtn = NSButton(title: "닫기", target: self, action: #selector(closeSettings))
        closeBtn.frame = NSRect(x: v.frame.width - 100, y: y, width: 80, height: 28)
        closeBtn.bezelStyle = .rounded
        v.addSubview(closeBtn)
    }

    @objc func closeSettings() {
        // Final force-save: re-read all text fields and save
        forceSaveTextFields()
        settingsWindow?.close()
    }

    func forceSaveTextFields() {
        guard let v = settingsWindow?.contentView else { return }
        // Walk subviews to find tagged text fields
        forceSaveIn(v)
    }

    func forceSaveIn(_ view: NSView) {
        for sub in view.subviews {
            if let tf = sub as? NSTextField, tf.isEditable {
                if tf.tag == 1001 {
                    SettingsStore.shared.setString("webhooks.slack", tf.stringValue)
                } else if tf.tag == 1002 {
                    SettingsStore.shared.setString("custom_tone", tf.stringValue)
                }
            }
            forceSaveIn(sub)
        }
    }

    @objc func testToneNag() {
        // Force-save before testing so the custom tone is fresh
        forceSaveTextFields()
        runMomNag(["test-nag", "테스트 일정", "nagging"])
    }

    @objc func praiseToggled(_ sender: NSButton) {
        SettingsStore.shared.setBool("praise_enabled", sender.state == .on)
    }

    // NSTextFieldDelegate — live save as user types
    func controlTextDidChange(_ obj: Notification) {
        guard let tf = obj.object as? NSTextField else { return }
        switch tf.tag {
        case 1001:
            SettingsStore.shared.setString("webhooks.slack", tf.stringValue)
        case 1002:
            SettingsStore.shared.setString("custom_tone", tf.stringValue)
        default:
            break
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        controlTextDidChange(obj)
    }

    @objc func thresholdChanged(_ sender: NSStepper) {
        guard let key = objc_getAssociatedObject(sender, &thresholdKeyHandle) as? String else { return }
        SettingsStore.shared.setInt(key, Int(sender.intValue))
        if let label = objc_getAssociatedObject(sender, &thresholdLabelHandle) as? NSTextField {
            label.stringValue = "\(sender.intValue)분"
        }
    }

    @objc func volumeChanged(_ sender: NSSlider) {
        guard let key = objc_getAssociatedObject(sender, &volumeKeyHandle) as? String else { return }
        SettingsStore.shared.setRawValue(key, sender.doubleValue)
    }

    @objc func popupPositionChanged(_ sender: NSPopUpButton) {
        if let id = sender.selectedItem?.representedObject as? String {
            SettingsStore.shared.setString("popup_position", id)
        }
    }

    @objc func webhookChanged(_ sender: NSTextField) {
        SettingsStore.shared.setString("webhooks.slack", sender.stringValue)
    }

    @objc func customToneChanged(_ sender: NSTextField) {
        SettingsStore.shared.setString("custom_tone", sender.stringValue)
    }

    func runMomNag(_ args: [String]) {
        let task = Process()
        task.launchPath = Paths.momNagBin
        task.arguments = args
        task.environment = [
            "MOMNAG_DATA_DIR": Paths.dataDir,
            "MOMNAG_CAL_READER": Paths.calReaderBin,
            "MOMNAG_ASSETS_DIR": Paths.assetsDir,
            "PATH": "/usr/bin:/bin",
        ]
        try? task.run()
    }
}

// Associated object handles for control bindings
var thresholdKeyHandle: UInt8 = 0
var thresholdLabelHandle: UInt8 = 0
var volumeKeyHandle: UInt8 = 0
var undoneIdHandle: UInt8 = 0

// MARK: - SettingsStore extensions
extension SettingsStore {
    func setRawValue(_ keyPath: String, _ value: Any) {
        let parts = keyPath.split(separator: ".").map(String.init)
        dict = setInExt(dict: dict, parts: parts, value: value)
        persist()
    }
    private func setInExt(dict: [String: Any], parts: [String], value: Any) -> [String: Any] {
        var d = dict
        guard let head = parts.first else { return d }
        if parts.count == 1 {
            d[head] = value
            return d
        }
        var sub = (d[head] as? [String: Any]) ?? [:]
        sub = setInExt(dict: sub, parts: Array(parts.dropFirst()), value: value)
        d[head] = sub
        return d
    }
}

let app = NSApplication.shared
let delegate = MomNagApp()
app.delegate = delegate
app.run()
