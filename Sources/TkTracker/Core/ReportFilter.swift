import Foundation

struct ReportFilter: Codable, Equatable, Identifiable, Sendable {
    var id = UUID().uuidString
    var name = "Custom view"
    var start: Date?
    /// Exclusive upper bound.
    var end: Date?
    var calendarMonth = false
    var project: String = ""
    var model: String = ""

    var hasDateOverride: Bool { calendarMonth || (start != nil && end != nil) }
    var isActive: Bool { hasDateOverride || !project.isEmpty || !model.isEmpty }

    mutating func clearDates() {
        start = nil
        end = nil
        calendarMonth = false
    }

    func interval(now: Date, calendar: Calendar) -> DateInterval? {
        if calendarMonth { return calendar.dateInterval(of: .month, for: now) }
        guard let start, let end, end > start else { return nil }
        return DateInterval(start: start, end: end)
    }

    func apply(to digests: [FileDigest]) -> [FileDigest] {
        digests.compactMap { digest in
            guard project.isEmpty || digest.projectKey == project else { return nil }
            guard !model.isEmpty else { return digest }
            var d = digest
            d.buckets = d.buckets.filter { ModelIdentity.canonical($0.model) == ModelIdentity.canonical(model) }
            d.records = d.records?.filter { ModelIdentity.canonical($0.model) == ModelIdentity.canonical(model) }
            return d.accountingBuckets.isEmpty ? nil : d
        }
    }
}

extension ReportFilter {
    enum Period { case preset, month, custom }

    var period: Period {
        if calendarMonth { return .month }
        return hasDateOverride ? .custom : .preset
    }

    mutating func selectPeriod(_ period: Period, now: Date = Date(), calendar: Calendar = .current) {
        guard self.period != period else { return }
        clearDates()
        switch period {
        case .month: calendarMonth = true
        case .custom:
            let today = calendar.startOfDay(for: now)
            start = calendar.date(byAdding: .day, value: -6, to: today)
            end = calendar.date(byAdding: .day, value: 1, to: today)
        case .preset: break
        }
    }

    mutating func setDay(_ date: Date, start isStart: Bool, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: date)
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return }
        calendarMonth = false
        if isStart || day < (start ?? .distantFuture) { start = day }
        if !isStart || day >= (end ?? .distantPast) { end = next }
    }
}
