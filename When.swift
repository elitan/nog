import Foundation

/// Turns "2h", "1h 30m", "18:30", "tomorrow 9", "mon", "3 jan 9:00" or "2027-01-03 9" into a date.
enum When {
    static let maxDays = 14
    static let morning = (8, 0)

    static func parse(_ raw: String, now: Date = Date(), _ cal: Calendar = .current) -> Date? {
        var s = raw.lowercased().trimmingCharacters(in: .whitespaces)
        var clockOnly = false
        for p in ["until ", "till ", "til ", "for ", "in ", "at "] where s.hasPrefix(p) {
            s = String(s.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
            clockOnly = p != "for " && p != "in "
            break
        }
        let found = (clockOnly ? nil : duration(s, now, cal)) ?? clock(s).flatMap { next($0, now, cal) } ?? day(s, now, cal)
        guard let d = found, d > now, d <= cal.date(byAdding: .day, value: maxDays, to: now)! else { return nil }
        return d
    }

    /// True for "2h", false for "18:30": worth offering again next time.
    static func isDuration(_ s: String) -> Bool {
        let a = Date(), b = a + 60
        guard let x = parse(s, now: a), let y = parse(s, now: b) else { return false }
        return abs(y.timeIntervalSince(x) - 60) < 1
    }

    private static func duration(_ s: String, _ now: Date, _ cal: Calendar) -> Date? {
        if let m = s.wholeMatch(of: /(\d{1,5})/) { return now + (Double(m.1)! * 60) }
        guard let m = s.wholeMatch(of: /(?:(\d{1,2})\s*d(?:ays?)?)?\s*(?:(\d{1,3}(?:[.,]\d+)?)\s*h(?:(?:ou)?rs?)?)?\s*(?:(\d{1,5})\s*(?:m(?:in(?:ute)?s?)?)?)?/),
              m.1 != nil || m.2 != nil || m.3 != nil else { return nil }
        let hours = m.2.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } ?? 0
        let base = cal.date(byAdding: .day, value: m.1.flatMap { Int($0) } ?? 0, to: now)!
        return base + hours * 3600 + (m.3.flatMap { Double($0) } ?? 0) * 60
    }

    private static func clock(_ s: String) -> (Int, Int)? {
        guard let m = s.wholeMatch(of: /(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?/) else { return nil }
        var h = Int(m.1)!
        let min = m.2.flatMap { Int($0) } ?? 0
        if let half = m.3 {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (half == "pm" ? 12 : 0)
        }
        return h < 24 && min < 60 ? (h, min) : nil
    }

    private static func next(_ t: (Int, Int), _ now: Date, _ cal: Calendar) -> Date? {
        cal.nextDate(after: now, matching: DateComponents(hour: t.0, minute: t.1, second: 0), matchingPolicy: .nextTime)
    }

    private static func day(_ s: String, _ now: Date, _ cal: Calendar) -> Date? {
        let today = cal.startOfDay(for: now)
        func at(_ day: Date?, _ rest: Substring) -> Date? {
            let r = rest.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "at ", with: "")
            guard let day, let t = r.isEmpty ? morning : clock(r) else { return nil }
            return cal.date(bySettingHour: t.0, minute: t.1, second: 0, of: day)
        }
        if let m = s.wholeMatch(of: /(?:tomorrow|tmrw|tom|imorgon)(|\s.*)/) {
            return at(cal.date(byAdding: .day, value: 1, to: today), m.1)
        }
        if let m = s.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})(|\s.*)/) {
            return at(cal.date(from: DateComponents(year: Int(m.1), month: Int(m.2), day: Int(m.3))), m.4)
        }
        if let m = s.wholeMatch(of: /(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*(|\s.*)/) {
            let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            let c = DateComponents(month: months.firstIndex(of: String(m.2))! + 1, day: Int(m.1))
            return at(cal.nextDate(after: today - 1, matching: c, matchingPolicy: .strict), m.3)
        }
        if let m = s.wholeMatch(of: /(sun|mon|tue|wed|thu|fri|sat)[a-z]*(|\s.*)/) {
            let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
            let c = DateComponents(weekday: names.firstIndex(of: String(m.1))! + 1)
            let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
            return at(cal.nextDate(after: tomorrow - 1, matching: c, matchingPolicy: .nextTime), m.2)
        }
        return nil
    }
}

func when(_ date: Date) -> String {
    let time = date.formatted(date: .omitted, time: .shortened), cal = Calendar.current
    if cal.isDateInToday(date) { return "at \(time)" }
    if cal.isDateInTomorrow(date) { return "tomorrow at \(time)" }
    let far = date.timeIntervalSinceNow > 6 * 86400
    return "\(date.formatted(far ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.weekday(.wide))) at \(time)"
}
