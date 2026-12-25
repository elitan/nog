import AppKit
import SwiftUI

// MARK: Storage

enum Store {
    static let d = UserDefaults.standard
    static var schedule: Schedule? {
        get { d.data(forKey: "schedule").flatMap { try? JSONDecoder().decode(Schedule.self, from: $0) } }
        set {
            if let newValue { d.set(try? JSONEncoder().encode(newValue), forKey: "schedule") } else { d.removeObject(forKey: "schedule") }
        }
    }
    static var breakUntil: Date {
        get { d.object(forKey: "breakUntil") as? Date ?? .distantPast }
        set { d.set(newValue, forKey: "breakUntil") }
    }
    static var breakStart: Date? {
        get { d.object(forKey: "breakStart") as? Date }
        set { d.set(newValue, forKey: "breakStart") }
    }
    static var overrideUntil: Date {
        get { d.object(forKey: "overrideUntil") as? Date ?? .distantPast }
        set { d.set(newValue, forKey: "overrideUntil") }
    }
    static var overrideReason: String {
        get { d.string(forKey: "overrideReason") ?? "" }
        set { d.set(newValue, forKey: "overrideReason") }
    }
    static var overrideAt: Date? {
        get { d.object(forKey: "overrideAt") as? Date }
        set { d.set(newValue, forKey: "overrideAt") }
    }
    static var lastInput: String {
        get { d.string(forKey: "lastInput") ?? "1h" }
        set { d.set(newValue, forKey: "lastInput") }
    }
    static var note: String {
        get { d.string(forKey: "note") ?? "" }
        set { d.set(newValue, forKey: "note") }
    }
    static var instead: String {
        get { d.string(forKey: "instead") ?? "" }
        set { d.set(newValue, forKey: "instead") }
    }
    static func logOverride(_ reason: String) {
        var log = d.stringArray(forKey: "overrides") ?? []
        log.append("\(Date().formatted(date: .abbreviated, time: .shortened)): \(reason)")
        d.set(log, forKey: "overrides")
    }
}

/// When the current lock ends, or nil if nothing is locked.
func lockEnd(_ now: Date, breakUntil: Date, _ s: Schedule?, _ cal: Calendar = .current) -> Date? {
    let end = max(now, breakUntil)
    if let s, s.isBlocked(end, cal) { return s.unlockDate(after: end, cal) }
    return end > now ? end : nil
}

// MARK: App

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class App: NSObject, NSApplicationDelegate {
    static let lockOptions: NSApplication.PresentationOptions =
        [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit, .disableHideApplication]

    var item: NSStatusItem!
    var locks: [NSWindow] = []
    var panel: NSWindow?
    var warned = false, waiting = false, showingNote = false
    var draft: (input: String, plan: Plan)?
    var undoUntil = Date.distantPast
    var lastSleep = Date.distantPast
    var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "moon", accessibilityDescription: "Nog")
        item.button?.toolTip = "Leave your Mac. Right-click for more."
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        // Never shown, but gives text fields copy, paste, undo and select all.
        let edit = NSMenu(title: "Edit")
        for (t, a, k) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: t, action: Selector(a), keyEquivalent: k)
        }
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
        if locks.isEmpty && !Store.d.bool(forKey: "welcomed") { showLeave() }
        Store.d.set(true, forKey: "welcomed")
    }

    func tick() {
        let now = Date(), s = Store.schedule
        let end = lockEnd(now, breakUntil: Store.breakUntil, s)
        if let end, now >= Store.overrideUntil {
            if locks.isEmpty {
                showingNote = false // a lock isn't the same as having read the note
                closePanel()
                lock(until: end)
                lastSleep = now // leave a minute before the display first turns off
            }
            if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
            let idle = idleSeconds()
            if !waiting && idle > 60 && now.timeIntervalSince(lastSleep) > 60 {
                lastSleep = now
                _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
            }
        } else if !locks.isEmpty {
            unlock()
        }
        let warn = end == nil && s?.shouldWarn(now) == true
        let stop = warn ? (0...15).map { now + Double($0) * 60 }.first { s!.isBlocked($0) }
            .map { Calendar.current.dateInterval(of: .minute, for: $0)!.start } : nil
        showCountdown((relock(now) ?? stop).map { $0.timeIntervalSince(now) })
        if let stop {
            if !warned {
                warned = true
                if panel?.isVisible != true {
                    // Doesn't take the keyboard: the person may be mid-sentence.
                    show(LeaveView(stop: stop, draft: { [weak self] in self?.save($1) },
                                   close: { [weak self] in self?.closePanel() },
                                   leave: { [weak self] _, plan in self?.save(plan); self?.closePanel() },
                                   instead: Store.instead, next: Store.note), focus: false)
                }
            }
        } else {
            warned = false
            if end == nil {
                if !Store.instead.isEmpty { Store.instead = "" }
                if !Store.overrideReason.isEmpty { Store.overrideReason = "" }
                if !Store.note.isEmpty && panel?.isVisible != true {
                    show(NoteView(note: Store.note) { [weak self] in self?.closePanel() })
                    showingNote = true
                }
            }
        }
    }

    /// When a temporary unlock runs out, or nil if none is active or the break ends first.
    func relock(_ now: Date) -> Date? {
        let until = Store.overrideUntil
        guard until > now, lockEnd(now, breakUntil: Store.breakUntil, Store.schedule) != nil,
              lockEnd(until, breakUntil: Store.breakUntil, Store.schedule) != nil else { return nil }
        return until
    }

    /// Time left in the menu bar, orange for the last minute.
    func showCountdown(_ left: TimeInterval?) {
        guard let b = item.button else { return }
        guard let left else {
            if b.imagePosition != .imageOnly { b.title = ""; b.imagePosition = .imageOnly }
            return
        }
        let sec = max(0, Int(left.rounded(.up)))
        var attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)]
        if sec <= 60 { attrs[.foregroundColor] = NSColor.systemOrange }
        b.imagePosition = .imageLeading
        b.attributedTitle = NSAttributedString(string: String(format: " %d:%02d", sec / 60, sec % 60), attributes: attrs)
    }

    @objc func lockNow() {
        Store.overrideUntil = .distantPast
        tick()
    }

    func save(_ p: Plan) {
        Store.instead = p.instead.trimmingCharacters(in: .whitespaces)
        Store.note = p.next.trimmingCharacters(in: .whitespaces)
    }

    func lock(until: Date) {
        waiting = false
        for (i, screen) in NSScreen.screens.enumerated() {
            let w = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.backgroundColor = NSColor(Dusk.base)
            w.alphaValue = 0
            if i == 0 {
                w.contentView = NSHostingView(rootView: LockView(unlock: until, instead: Store.instead, note: Store.note,
                    chosenAt: Store.breakUntil > Date() ? Store.breakStart : nil,
                    previous: Store.overrideReason.isEmpty ? nil : Store.overrideAt.map { ($0, Store.overrideReason) },
                    undoUntil: undoUntil,
                    onWaiting: { [weak self] in self?.waiting = $0 },
                    onOverride: { [weak self] in
                        Store.logOverride("\($1) min, \($0)")
                        Store.overrideReason = $0.trimmingCharacters(in: .whitespaces)
                        Store.overrideAt = Date()
                        Store.overrideUntil = Date() + Double($1) * 60
                        self?.unlock()
                        self?.tick()
                    },
                    onUndo: { [weak self] in
                        guard let self else { return }
                        Store.breakUntil = .distantPast
                        if Store.schedule?.shouldWarn(Date()) != true { Store.note = ""; Store.instead = "" }
                        undoUntil = .distantPast
                        let typed = draft
                        tick()
                        draft = typed
                        if locks.isEmpty { showLeave() }
                    }))
            } else {
                w.contentView = NSHostingView(rootView: DuskBackground())
            }
            w.setFrame(screen.frame, display: true)
            locks.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.presentationOptions = Self.lockOptions
        locks.reversed().forEach { $0.makeKeyAndOrderFront(nil); fade($0, 0.8) }
    }

    func unlock() {
        NSApp.presentationOptions = []
        locks.forEach { $0.close() }
        locks = []
        waiting = false
        draft = nil
        NSApp.hide(nil)
    }

    @objc func screensChanged() {
        guard !locks.isEmpty, locks.map(\.frame) != NSScreen.screens.map(\.frame) else { return }
        locks.forEach { $0.close() }
        locks = []
        tick()
    }

    func show<V: View>(_ view: V, focus: Bool = true) {
        closePanel()
        let host = NSHostingView(rootView: view)
        let w = KeyWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                          backing: .buffered, defer: false)
        w.contentView = host
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.level = .floating
        w.appearance = NSAppearance(named: .darkAqua)
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.center()
        panel = w
        w.alphaValue = 0
        if focus {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
        } else {
            w.orderFrontRegardless()
        }
        fade(w, 0.15)
    }

    func fade(_ w: NSWindow, _ seconds: TimeInterval) {
        NSAnimationContext.runAnimationGroup({ $0.duration = seconds; w.animator().alphaValue = 1 },
                                             completionHandler: { w.invalidateShadow() })
    }

    func closePanel() {
        panel?.close()
        panel = nil
        if showingNote { showingNote = false; Store.note = "" } // any way of closing it counts as read
    }

    @objc func clicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true || Store.overrideUntil > Date() && lockEnd(Date(), breakUntil: Store.breakUntil, Store.schedule) != nil { showMenu() }
        else if panel?.isVisible == true { closePanel() }
        else { showLeave() }
    }

    @objc func showLeave() {
        let warning = Store.schedule?.shouldWarn(Date()) == true
        let plan = warning ? Plan(instead: Store.instead, next: Store.note) : draft?.plan ?? Plan(instead: "", next: "")
        let input = draft?.input ?? Store.lastInput
        show(LeaveView(
            firstTime: !Store.d.bool(forKey: "hasLeft"),
            realEnd: { lockEnd(Date(), breakUntil: $0, Store.schedule) ?? $0 },
            openSchedule: Store.schedule?.settingsLocked(Date()) == true ? nil : { [weak self] in self?.showSchedule() },
            draft: { [weak self] in
                self?.draft = ($0, $1)
                if Store.schedule?.shouldWarn(Date()) == true { self?.save($1) }
            },
            close: { [weak self] in self?.closePanel() },
            leave: { [weak self] end, plan in
                guard let self else { return }
                let typed = draft?.input ?? input
                draft = (typed, plan)
                if When.isDuration(typed) { Store.lastInput = typed }
                Store.d.set(true, forKey: "hasLeft")
                save(plan)
                Store.overrideUntil = .distantPast
                Store.overrideReason = ""
                Store.breakUntil = end
                Store.breakStart = Date()
                undoUntil = Date() + 10
                tick()
            },
            input: input, instead: plan.instead, next: plan.next))
    }

    @objc func showSchedule() {
        show(ScheduleView(s: Store.schedule ?? Schedule(), on: Store.schedule != nil,
                          close: { [weak self] in self?.closePanel() },
                          save: { [weak self] in Store.schedule = $0; self?.closePanel(); self?.tick() }))
    }

    func showMenu() {
        let now = Date(), s = Store.schedule
        let frozen = s?.settingsLocked(now) == true || Store.breakUntil > now
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ symbol: String, _ sel: Selector, _ target: AnyObject, _ on: Bool = true) {
            let i = menu.addItem(withTitle: title, action: sel, keyEquivalent: "")
            i.target = target
            i.isEnabled = on
            i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        if lockEnd(now, breakUntil: Store.breakUntil, s) != nil {
            // Temporarily unlocked: a new, shorter break must not replace the current one.
            menu.addItem(.sectionHeader(title: relock(now).map { "Locks again \(when($0))" } ?? "Unlocked for the rest of the break"))
            menu.addItem(withTitle: Store.overrideReason, action: nil, keyEquivalent: "").isEnabled = false
            add("Lock Now", "lock", #selector(lockNow), self)
        } else {
            if let s { menu.addItem(.sectionHeader(title: "Stops at \(clockText(s.stop))")) }
            add("Leave…", "moon", #selector(showLeave), self)
        }
        add("Daily Schedule…", "calendar", #selector(showSchedule), self, !frozen)
        menu.addItem(.separator())
        if frozen {
            let why = s?.settingsLocked(now) == true ? "Frozen from 2 hours before you stop" : "Frozen until your break ends"
            menu.addItem(withTitle: why, action: nil, keyEquivalent: "").isEnabled = false
        }
        add("Quit Nog", "power", #selector(NSApplication.terminate(_:)), NSApp, !frozen)
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }
}

// MARK: Self-test

func selfTest(_ dir: String) {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { // Dec 2026: 25 = Friday, 27 = Sunday
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }
    func check(_ ok: Bool, _ name: String) { print(ok ? "ok  " : "FAIL", name); if !ok { exit(1) } }
    let s = Schedule()
    check(!s.isBlocked(at(25, 18, 59), cal) && s.isBlocked(at(25, 19), cal), "locks at stop")
    check(s.isBlocked(at(26, 6, 59), cal) && !s.isBlocked(at(26, 7), cal), "unlocks at resume")
    check(s.isBlocked(at(27, 12), cal), "day off locked")
    check(s.unlockDate(after: at(26, 20), cal) == at(28, 7), "Saturday night to Monday morning")
    check(!s.shouldWarn(at(25, 18, 44), cal) && s.shouldWarn(at(25, 18, 45), cal) && !s.shouldWarn(at(25, 19), cal), "warning window")
    check(!s.settingsLocked(at(25, 16, 59), cal) && s.settingsLocked(at(25, 17), cal), "settings freeze")
    let late = Schedule(stop: 60, resume: 480, offDays: [])
    check(late.isBlocked(at(25, 2), cal) && !late.isBlocked(at(25, 0, 30), cal) && !late.isBlocked(at(25, 23), cal), "stop after midnight")
    check(!Schedule(stop: 420, resume: 420, offDays: []).isValid && !Schedule(offDays: Set(1...7)).isValid, "invalid schedules rejected")

    let now = at(25, 13, 40)
    let cases: [(String, Date?)] = [
        ("2h", at(25, 15, 40)), ("45m", at(25, 14, 25)), ("45", at(25, 14, 25)), ("1h30", at(25, 15, 10)),
        ("1h 30 min", at(25, 15, 10)), ("1.5 hours", at(25, 15, 10)), ("for 90 minutes", at(25, 15, 10)), ("2 days", at(27, 13, 40)),
        ("18:30", at(25, 18, 30)), ("18.30", at(25, 18, 30)), ("until 18", at(25, 18)), ("6pm", at(25, 18)), ("9:00", at(26, 9)),
        ("tomorrow", at(26, 8)), ("Tomorrow 9", at(26, 9)), ("tomorrow at 9:30", at(26, 9, 30)), ("mon", at(28, 8)),
        ("monday 10", at(28, 10)), ("fri 9", at(32, 9)), ("3 jan 9:00", at(34, 9)), ("2026-12-28 9", at(28, 9)),
        ("", nil), ("0m", nil), ("banana", nil), ("25:00", nil), ("40 days", nil), ("tomorrow 9x", nil), ("2026-12-01", nil),
    ]
    for (text, want) in cases {
        let got = When.parse(text, now: now, cal)
        check(got == want, "parse \"\(text)\"" + (got == want ? "" : " gave \(String(describing: got))"))
    }
    check(lockEnd(now, breakUntil: .distantPast, nil, cal) == nil, "nothing locked by default")
    check(lockEnd(now, breakUntil: at(25, 15), s, cal) == at(25, 15), "break ends on time")
    check(lockEnd(now, breakUntil: at(25, 20), s, cal) == at(26, 7), "break running into the evening ends next morning")
    check(lockEnd(at(25, 20), breakUntil: .distantPast, s, cal) == at(26, 7), "schedule alone")
    NSApp.presentationOptions = App.lockOptions // throws on an illegal combination
    NSApp.presentationOptions = []
    check(true, "presentation options accepted")

    func snap<V: View>(_ v: V, _ name: String, _ size: NSSize? = nil, dark: Bool = true) {
        let h = NSHostingView(rootView: v.background(Color(white: dark ? 0.13 : 0.96), in: .rect(cornerRadius: 24)))
        h.frame.size = size ?? h.fittingSize
        let w = NSWindow(contentRect: h.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        w.contentView = h
        h.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date() + 0.3)
        w.makeFirstResponder(nil)
        RunLoop.main.run(until: Date() + 0.1)
        let rep = h.bitmapImageRepForCachingDisplay(in: h.bounds)!
        h.cacheDisplay(in: h.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
    let big = NSSize(width: 1440, height: 900), back = Date() + 7200
    func lockView(undo: Date = .distantPast, left: Double? = nil, before: Bool = false, reason: String = "", minutes: Int? = nil, own: Bool = true) -> LockView {
        LockView(unlock: back, instead: own ? "Walk by the water" : "", note: own ? "Fix the failing import test" : "",
                 chosenAt: own ? Date() : nil,
                 previous: before ? (Date() - 1200, "Send Anna the insurance papers") : nil, undoUntil: undo, onWaiting: { _ in }, onOverride: { _, _ in }, onUndo: {},
                 deadline: left.map { Date() + $0 }, reason: reason, minutes: minutes)
    }
    for (left, want) in [(44.0, "Is it urgent, or just unfinished?"), (29, "You wanted this break"), (14, "Let the urge pass"), (-1, "What do you need to do?")] {
        check(lockView(left: left).message(Date()).0 == want, "\(Int(left))s left: \(want)")
    }
    snap(lockView(undo: Date() + 9), "3-undo", big)
    snap(lockView(), "4-locked", big)
    snap(lockView(left: 41), "5-urgent", big)
    snap(lockView(left: 26), "6-wanted", big)
    snap(lockView(left: 11), "7-urge", big)
    snap(lockView(left: -1), "8-reason-empty", big)
    snap(lockView(left: -1, reason: "Send Anna the insurance papers", minutes: 15), "8-reason", big)
    snap(lockView(left: 26, before: true), "6-again", big)
    for good in ["Send Anna the insurance papers", "Reply to the email"] { check(LockView.explained(good), "reason accepted: \"\(good)\"") }
    check(LockView.choices(7200) == [5, 15, 30, 60] && LockView.choices(1800) == [5, 15] && LockView.choices(120) == [5], "unlocks shorter than the break")
    check(When.isDuration("2h") && When.isDuration("45") && !When.isDuration("18:30") && !When.isDuration("tomorrow 9"), "only durations are remembered")
    check(lockEnd(at(25, 18), breakUntil: at(25, 20), s, cal) == at(26, 7), "Leave shows the real end")
    var english = Calendar(identifier: .gregorian)
    english.locale = Locale(identifier: "en_GB")
    check(s.summary(english) == "Open Mon–Sat \(clockText(420))–\(clockText(1140)). Locked all day Sun.", "summary: \(s.summary(english))")
    for bad in ["", "work", "aaaaaaaaaaaaaaaaaaaaaaaaa", "a b c d e f g h i j k l"] { check(!LockView.explained(bad), "reason refused: \"\(bad)\"") }
    let menuApp = App()
    menuApp.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    menuApp.item.button?.image = NSImage(systemSymbolName: "moon", accessibilityDescription: "Nog")
    for (left, text) in [(872.0, " 14:32"), (42, " 0:42"), (3600, " 60:00")] {
        menuApp.showCountdown(left)
        check(menuApp.item.button?.title == text, "menu bar shows\(text)")
    }
    menuApp.showCountdown(872)
    RunLoop.main.run(until: Date() + 0.3)
    if let b = menuApp.item.button, let rep = b.bitmapImageRepForCachingDisplay(in: b.bounds) {
        b.cacheDisplay(in: b.bounds, to: rep)
        let img = NSImage(size: b.bounds.size)
        img.addRepresentation(rep)
        let dark = b.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        snap(Image(nsImage: img).scaleEffect(3).frame(width: b.bounds.width * 3 + 60, height: 100), "9-menubar", dark: dark)
    }
    menuApp.showCountdown(nil)
    check(menuApp.item.button?.title == "", "menu bar clears")
    snap(lockView(left: 41, own: false), "plain-urgent", big)
    snap(lockView(left: 26, own: false), "plain-wanted", big)
    snap(LeaveView(firstTime: true, openSchedule: {}, close: {}, leave: { _, _ in }, input: "1h"), "1-leave-first")
    snap(LeaveView(realEnd: { _ in Date() + 60000 }, openSchedule: {}, close: {}, leave: { _, _ in }, input: "8h"), "leave-extended")
    snap(LeaveView(openSchedule: {}, close: {}, leave: { _, _ in }, input: "2h", instead: "Walk by the water", next: "Fix the failing import test"), "2-leave")
    snap(LeaveView(close: {}, leave: { _, _ in }, input: "banana"), "leave-invalid")
    snap(LeaveView(stop: Date() + 900, close: {}, leave: { _, _ in }), "warn")
    snap(ScheduleView(s: s, on: true, close: {}) { _ in }, "schedule")
    let heights = [("", false), ("2h", false), ("banana", false), ("2h", true)].map {
        NSHostingView(rootView: LeaveView(firstTime: $0.1, close: {}, leave: { _, _ in }, input: $0.0)).fittingSize.height }
    let bad = Schedule(stop: 420, resume: 420, offDays: [])
    let plans = [(s, true), (s, false), (bad, true)].map { NSHostingView(rootView: ScheduleView(s: $0.0, on: $0.1, close: {}) { _ in }).fittingSize.height }
    check(Set(heights).count == 1 && Set(plans).count == 1, "cards keep their height")
    snap(NoteView(note: "Fix the failing import test") {}, "10-note")
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--selftest") {
    selfTest(CommandLine.arguments[i + 1])
} else {
    let delegate = App()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
