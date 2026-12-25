import AppKit
import SwiftUI

// MARK: Shared pieces

enum Dusk {
    static let base = Color(red: 0.027, green: 0.031, blue: 0.055)
    static let amber = Color(red: 1.0, green: 0.62, blue: 0.36)
    static let rose = Color(red: 0.93, green: 0.33, blue: 0.45)
    static let night = Color(red: 0.22, green: 0.24, blue: 0.62)
}

/// The last light after sunset, breathing slowly along the bottom edge.
struct DuskBackground: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var breathe = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Dusk.base
                glow(Dusk.night, 0.55, w * 1.7, h * 1.5).position(x: w * 0.5, y: h * 1.08)
                glow(Dusk.rose, 0.50, w * 1.25, h * 0.75).position(x: w * (breathe ? 0.56 : 0.46), y: h * 1.08)
                glow(Dusk.amber, 0.60, w * 0.85, h * 0.38).position(x: w * (breathe ? 0.46 : 0.54), y: h * 1.06)
            }
            .opacity(breathe ? 1 : 0.85)
        }
        .background(Dusk.base)
        .ignoresSafeArea()
        .onAppear {
            guard !still else { return }
            withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) { breathe = true }
        }
    }

    func glow(_ c: Color, _ o: Double, _ w: CGFloat, _ h: CGFloat) -> some View {
        EllipticalGradient(stops: [.init(color: c.opacity(o), location: 0), .init(color: c.opacity(o * 0.42), location: 0.4),
                                   .init(color: c.opacity(o * 0.1), location: 0.75), .init(color: c.opacity(0), location: 1)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: w, height: h)
    }
}

struct DragArea: NSViewRepresentable {
    final class V: NSView { override func mouseDown(with e: NSEvent) { window?.performDrag(with: e) } }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
}

struct Keycap: View {
    let key: String
    var body: some View {
        Text(key).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 5, style: .continuous))
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1) }
}

struct Pill: View {
    let text: String
    let on: Bool
    @State private var hover = false
    var body: some View {
        Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? .black : .white)
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(on ? .white : .white.opacity(hover ? 0.14 : 0.08), in: .capsule)
            .contentShape(.capsule).onHover { hover = $0 }.animation(.easeOut(duration: 0.15), value: hover)
    }
}

struct MainButton: ButtonStyle {
    @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 15, weight: .semibold)).monospacedDigit()
            .foregroundStyle(on ? .black : .white.opacity(0.6))
            .frame(maxWidth: .infinity).frame(height: 46)
            .background(on ? .white : .white.opacity(0.08), in: .capsule).contentShape(.capsule)
            .scaleEffect(c.isPressed ? 0.98 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed)
    }
}

/// A small piece of the lock screen's sky. The light rises when the card is ready to go.
struct Card<Content: View>: View {
    let caption: String
    let action: String
    var enabled = true
    var status = ""
    var statusColor = Color.white.opacity(0.6)
    var openSchedule: (() -> Void)? = nil
    let close: () -> Void
    let run: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(caption).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                if let openSchedule {
                    Button(action: openSchedule) {
                        Image(systemName: "calendar").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
                            .frame(width: 28, height: 28).contentShape(.rect)
                    }.buttonStyle(.plain).help("Daily schedule").accessibilityLabel("Daily schedule")
                }
                Button(action: close) { Keycap(key: "esc") }.buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction).accessibilityLabel("Close")
            }
            .frame(height: 56).background(DragArea())
            content.frame(maxWidth: .infinity, alignment: .leading)
            if !status.isEmpty {
                Text(status).font(.system(size: 13)).foregroundStyle(statusColor).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.top, 18)
            }
            Button(action: run) { Text(action).contentTransition(.numericText()) }
                .buttonStyle(MainButton()).keyboardShortcut(.defaultAction).disabled(!enabled)
                .animation(.easeOut(duration: 0.2), value: action)
                .padding(.top, status.isEmpty ? 24 : 14).padding(.bottom, 24)
        }
        .padding(.horizontal, 24).frame(width: 480)
        .foregroundStyle(.white).tint(Dusk.amber)
        .background { DuskBackground().opacity(enabled ? 1 : 0.45).background(Dusk.base).animation(.easeInOut(duration: 0.6), value: enabled) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(
            LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom)))
        .environment(\.colorScheme, .dark)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

// MARK: Leaving

struct Plan { var instead: String; var next: String }

/// `stop` is set when the daily schedule is about to lock; then only the plan is asked for.
struct LeaveView: View {
    var stop: Date? = nil
    var firstTime = false
    /// When the lock really ends: a break can run into the daily schedule.
    var realEnd: (Date) -> Date = { $0 }
    var openSchedule: (() -> Void)? = nil
    var draft: (String, Plan) -> Void = { _, _ in }
    let close: () -> Void
    let leave: (Date, Plan) -> Void
    @State var input = ""
    @State var instead = ""
    @State var next = ""
    @FocusState private var focus: Int?

    static let quick = [("30 min", "30m"), ("1 hour", "1h"), ("2 hours", "2h"), ("Tomorrow", "tomorrow 8:00")]

    func action(_ typed: Date?) -> String {
        if stop != nil { return "Save plan" }
        guard let typed else { return "Pick a time" }
        let w = when(realEnd(typed))
        return "Leave until " + (w.hasPrefix("at ") ? String(w.dropFirst(3)) : w)
    }

    func status(_ typed: Date?) -> String {
        // Always one line, so the card never changes height while you type.
        if stop != nil { return "" }
        guard let typed else { return "Try 45m, 18:30 or tomorrow 9" }
        if realEnd(typed) > typed { return "This runs into your daily schedule" }
        return "Your screen locks until then." + (firstTime ? " There's an emergency exit." : "")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let end = stop ?? When.parse(input, now: ctx.date)
            Card(caption: stop.map { "Stopping \(when($0))" } ?? "How long?", action: action(end), enabled: end != nil,
                 status: status(end), openSchedule: openSchedule, close: close,
                 run: { if let e = stop ?? When.parse(input) { leave(e, Plan(instead: instead, next: next)) } }) {
                VStack(alignment: .leading, spacing: 0) {
                    if stop == nil {
                        TextField("", text: $input, prompt: Text("2h").foregroundStyle(.white.opacity(0.22)))
                            .textFieldStyle(.plain).font(.system(size: 52, weight: .semibold)).tracking(-1.4)
                            .focused($focus, equals: 0).accessibilityLabel("How long?")
                        HStack(spacing: 8) {
                            ForEach(Self.quick, id: \.1) { q in
                                Button { input = q.1 } label: { Pill(text: q.0, on: input == q.1) }.buttonStyle(.plain)
                                    .accessibilityAddTraits(input == q.1 ? .isSelected : [])
                            }
                        }.padding(.top, 14).padding(.bottom, 24)
                    }
                    Panel {
                        row("Plan", "Walk, cook, call someone", $instead, 1)
                        Hairline().padding(.leading, 16)
                        row("Resume with", "The next step, so you can let it go", $next, 2)
                    }
                }
            }
        }
        .onAppear { focus = stop == nil ? 0 : 1 }
        .onChange(of: [input, instead, next]) { draft(input, Plan(instead: instead, next: next)) }
    }

    func row(_ name: String, _ hint: String, _ text: Binding<String>, _ i: Int) -> some View {
        HStack(spacing: 0) {
            Text(name).foregroundStyle(.white.opacity(0.6)).frame(width: 104, alignment: .leading)
            TextField("", text: text, prompt: Text(hint).foregroundStyle(.white.opacity(0.35)))
                .textFieldStyle(.plain).focused($focus, equals: i).accessibilityLabel(name)
        }
        .font(.system(size: 15)).padding(.horizontal, 16).frame(height: 50)
        .contentShape(.rect).onTapGesture { focus = i }
    }
}

struct NoteView: View {
    let note: String
    let done: () -> Void
    var body: some View {
        Card(caption: "Pick up here", action: "Continue", close: done, run: done) {
            Text(note).font(.system(size: 30, weight: .semibold)).tracking(-0.6).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Lock screen

struct LockView: View {
    let unlock: Date
    var instead = ""
    var note = ""
    var chosenAt: Date? = nil
    var previous: (at: Date, reason: String)? = nil
    var undoUntil = Date.distantPast
    var waitSeconds: TimeInterval = 45
    let onWaiting: (Bool) -> Void
    let onOverride: (String, Int) -> Void
    let onUndo: () -> Void
    @State var deadline: Date? = nil
    @State var reason = ""
    @State var minutes: Int? = nil

    static func explained(_ s: String) -> Bool {
        s.split(whereSeparator: \.isWhitespace).filter { $0.count > 1 }.count >= 4
    }

    /// Unlocks that end before the break does; 5 minutes always stays available.
    static func choices(_ remaining: TimeInterval) -> [Int] {
        [5] + [15, 30, 60].filter { Double($0) * 60 < remaining }
    }

    func stayOff() { deadline = nil; reason = ""; minutes = nil; onWaiting(false) }
    @FocusState private var focused: Bool

    /// Headline and line below it. While waiting, three thoughts take turns, built from the user's own words.
    func message(_ now: Date) -> (String, String) {
        let back = "Back \(when(unlock))"
        guard let deadline else { return (instead.isEmpty ? "Enough for now" : instead, back) }
        let left = deadline.timeIntervalSince(now)
        if left <= 0 {
            return ("What do you need to do?", unlock.timeIntervalSince(now) > 300
                    ? "Be specific, and pick how long. Then it locks again." : "Be specific. Your break is almost over anyway.") }
        switch left / waitSeconds {
        case (2.0 / 3)...:
            return ("Is it urgent, or just unfinished?",
                    note.isEmpty ? "If it's unfinished, it will keep until you're back." : "Your next step is saved: \(note)")
        case (1.0 / 3)...:
            if let previous {
                return ("You already unlocked once", "At \(previous.at.formatted(date: .omitted, time: .shortened)), to: \(previous.reason)")
            }
            let time = chosenAt.map { "At \($0.formatted(date: .omitted, time: .shortened)) you chose" }
            return ("You wanted this break",
                    instead.isEmpty ? (time ?? "You chose") + " time away from the screen." : (time ?? "You chose") + " this instead: \(instead)")
        default:
            return ("Let the urge pass", "Take three slow breaths. Then decide.")
        }
    }

    var body: some View {
        ZStack {
            DuskBackground()
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let m = message(ctx.date)
                VStack(spacing: 20) {
                    Text(m.0).font(.system(size: 72, weight: .semibold)).tracking(-1.8)
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.4).frame(maxWidth: 1200)
                    Text(m.1).font(.system(size: 21)).monospacedDigit().foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center).lineLimit(3).frame(maxWidth: 800)
                }
                .id(m.0).transition(.opacity).animation(.easeInOut(duration: 0.8), value: m.0)
            }
            .padding(.horizontal, 60).padding(.bottom, 60)
            VStack {
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    controls(ctx.date).onChange(of: ctx.date) { _, now in
                        // Walked away with the form open: go back to rest so the display can turn off.
                        if let deadline, now > deadline + 60, idleSeconds() > 60 { stayOff() }
                    }
                }
                    .frame(height: 190, alignment: .bottom).padding(.bottom, 56)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    func quiet(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 16).frame(height: 32).background(Dusk.base.opacity(0.35), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
    }

    @ViewBuilder func controls(_ now: Date) -> some View {
        if now < undoUntil {
            Button(action: onUndo) { quiet("Undo  \(Int(undoUntil.timeIntervalSince(now).rounded(.up)))") }.buttonStyle(.plain)
        } else if let deadline {
            let left = max(0, deadline.timeIntervalSince(now))
            VStack(spacing: 18) {
                if left > 0 {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().stroke(.white.opacity(0.2), lineWidth: 2)
                            Circle().trim(from: 0, to: 1 - left / waitSeconds)
                                .stroke(.white, style: .init(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(-90))
                        }.frame(width: 16, height: 16)
                        Text("Take a moment").font(.system(size: 14)).foregroundStyle(.white.opacity(0.8))
                    }
                } else {
                    TextField("", text: $reason, prompt: Text("4 words or more, like: Send Anna the insurance papers").foregroundStyle(.white.opacity(0.5)))
                        .textFieldStyle(.plain).font(.system(size: 14)).focused($focused).onAppear { focused = true }
                        .accessibilityLabel("What do you need to do?")
                        .padding(.horizontal, 20).frame(width: 520, height: 44)
                        .background(Dusk.base.opacity(0.55), in: .capsule)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                    HStack(spacing: 8) {
                        ForEach(Self.choices(unlock.timeIntervalSince(now)), id: \.self) { m in
                            Button { minutes = m } label: {
                                Text(m == 60 ? "1 hour" : "\(m) min").font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(minutes == m ? .black : .white)
                                    .padding(.horizontal, 14).frame(height: 32)
                                    .background(minutes == m ? .white : Dusk.base.opacity(0.35), in: .capsule)
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                            }.buttonStyle(.plain).accessibilityAddTraits(minutes == m ? .isSelected : [])
                        }
                    }
                }
                HStack(spacing: 12) {
                    Button(action: stayOff) {
                    Text("Stay off").font(.system(size: 14, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 24).frame(height: 40).background(.white, in: .capsule)
                    }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
                    if left <= 0 {
                        let ready = Self.explained(reason) && minutes != nil
                        Button { onOverride(reason, minutes!) } label: {
                            Text("Unlock").font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 24).frame(height: 40).background(Dusk.base.opacity(0.35), in: .capsule)
                                .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
                        }.buttonStyle(.plain).disabled(!ready).opacity(ready ? 1 : 0.4)
                    }
                }
            }
        } else {
            Button { deadline = Date() + waitSeconds; onWaiting(true) } label: { quiet("Emergency") }.buttonStyle(.plain)
        }
    }
}

// MARK: Daily schedule

struct ScheduleView: View {
    @State var s: Schedule
    @State var on: Bool
    let close: () -> Void
    let save: (Schedule?) -> Void

    func time(_ key: WritableKeyPath<Schedule, Int>) -> Binding<Date> {
        let cal = Calendar.current
        return Binding(
            get: { cal.date(bySettingHour: s[keyPath: key] / 60, minute: s[keyPath: key] % 60, second: 0, of: Date())! },
            set: { let c = cal.dateComponents([.hour, .minute], from: $0); s[keyPath: key] = c.hour! * 60 + c.minute! })
    }

    func row<V: View>(_ name: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack { Text(name); Spacer(); v() }.font(.system(size: 15)).padding(.horizontal, 16).frame(height: 50)
    }

    var body: some View {
        let cal = Calendar.current
        let days = (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }
        Card(caption: "Daily schedule", action: on && s.isValid && s.isBlocked(Date()) ? "Save and lock" : "Save", enabled: !on || s.isValid,
             status: status.0, statusColor: status.1, close: close, run: { save(on ? s : nil) }) {
            Panel {
                row("Lock every day") { Toggle("Lock every day", isOn: $on).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                Group {
                    Hairline().padding(.leading, 16)
                    row("Stop") { DatePicker("Stop", selection: time(\.stop), displayedComponents: .hourAndMinute).labelsHidden() }
                    Hairline().padding(.leading, 16)
                    row("Back") { DatePicker("Back", selection: time(\.resume), displayedComponents: .hourAndMinute).labelsHidden() }
                    Hairline().padding(.leading, 16)
                    row("Workdays") {
                        HStack(spacing: 4) {
                            ForEach(days, id: \.self) { d in
                                let on = !s.offDays.contains(d)
                                Button { if on { s.offDays.insert(d) } else { s.offDays.remove(d) } } label: {
                                    Text(cal.veryShortWeekdaySymbols[d - 1]).font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(on ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                                        .frame(width: 28, height: 28)
                                        .background(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.primary.opacity(0.07)), in: .circle)
                                        .contentShape(.circle)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(cal.weekdaySymbols[d - 1]).accessibilityValue(on ? "Open" : "Locked all day")
                            }
                        }
                    }
                }.disabled(!on).opacity(on ? 1 : 0.4)
            }
        }
    }

    var status: (String, Color) {
        if !on { return ("You decide when to leave.\nTurn this on to stop at the same time every day.", .white.opacity(0.6)) }
        if !s.isValid { return ("Keep one workday of 3 hours or more,\nso there's time to change this later.", Dusk.amber) }
        if s.isBlocked(Date()) { return ("Locks now. Back \(when(s.unlockDate(after: Date()))).\n" + s.summary(), Dusk.amber) }
        return (s.summary() + "\nChanges freeze 2 hours before you stop.", .white.opacity(0.6))
    }
}

func idleSeconds() -> TimeInterval {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}
