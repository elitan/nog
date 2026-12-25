import Foundation

struct Schedule: Codable, Equatable {
    var stop = 19 * 60          // minutes after midnight
    var resume = 7 * 60
    var offDays: Set<Int> = [1] // Calendar weekday, 1 = Sunday

    static let settingsLock: TimeInterval = 2 * 3600
    static let warning: TimeInterval = 15 * 60

    /// Working minutes per working day.
    var workMinutes: Int { (stop - resume + 1440) % 1440 }

    /// Guarantees there is always a moment when settings can be changed.
    var isValid: Bool { offDays.count < 7 && workMinutes >= 180 }

    /// "Open Mon–Sat 07:00–19:00. Locked all day Sun."
    func summary(_ cal: Calendar = .current) -> String {
        let order = (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }
        func names(_ days: [Int]) -> String {
            var runs: [[Int]] = []
            for i in order.indices where days.contains(order[i]) {
                if i > 0, runs.last?.last == order[i - 1] { runs[runs.count - 1].append(order[i]) } else { runs.append([order[i]]) }
            }
            let n = { cal.shortWeekdaySymbols[$0 - 1] }
            return runs.flatMap { $0.count > 2 ? ["\(n($0.first!))–\(n($0.last!))"] : $0.map(n) }.joined(separator: ", ")
        }
        let open = "Open \(names(order.filter { !offDays.contains($0) })) \(clockText(resume))–\(clockText(stop))."
        return offDays.isEmpty ? open : open + " Locked all day \(names(order.filter(offDays.contains)))."
    }

    func isBlocked(_ date: Date, _ cal: Calendar = .current) -> Bool {
        let c = cal.dateComponents([.weekday, .hour, .minute], from: date)
        if offDays.contains(c.weekday!) { return true }
        let t = c.hour! * 60 + c.minute!
        return stop > resume ? (t >= stop || t < resume) : (t >= stop && t < resume)
    }

    func shouldWarn(_ now: Date, _ cal: Calendar = .current) -> Bool {
        !isBlocked(now, cal) && isBlocked(now + Self.warning, cal)
    }

    func settingsLocked(_ now: Date, _ cal: Calendar = .current) -> Bool {
        isBlocked(now, cal) || isBlocked(now + Self.settingsLock, cal)
    }

    func unlockDate(after now: Date, _ cal: Calendar = .current) -> Date {
        var d = cal.dateInterval(of: .minute, for: now)!.start
        for _ in 0..<(8 * 1440) where isBlocked(d, cal) { d += 60 }
        return d
    }
}

/// Minutes after midnight in the system's own time format.
func clockText(_ m: Int) -> String {
    Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date())!.formatted(date: .omitted, time: .shortened)
}
