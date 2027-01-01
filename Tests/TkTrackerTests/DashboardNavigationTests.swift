import Foundation
import Testing
@testable import TkTracker

@Suite("Dashboard journeys")
struct DashboardNavigationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let opus = "claude-opus-4-8"
    private let sonnet = "claude-sonnet-5"

    private func sample(_ path: String, _ project: String) -> FileDigest {
        let records = [(opus, "main", 800_000.0), (opus, "main", 900.0), (sonnet, "main-fix", 300.0)]
            .map { model, branch, age in
                HourBucket(hour: 0, model: model, totals: TokenTotals(input: 1000, messages: 1),
                           timestamp: now.timeIntervalSince1970 - age, branch: branch)
            }
        return FileDigest(path: path, sessionId: path, projectDir: "demo", cwd: project,
                          gitBranch: "main-fix", aiTitle: "main", lastTs: records.last?.epoch,
                          lastModel: sonnet, records: records, buckets: records)
    }

    @Test func exactScopeSurvivesIdenticalNamesAndBranchChanges() throws {
        let samples = [sample("one", "/a/demo"), sample("two", "/b/demo")]
        let stats = StatsBuilder.build(digests: samples, range: .week, now: now)
        let branch = try #require(stats.branches.first { $0.branch == "main" && $0.projectId == "/b/demo" })
        let rows = SessionScope.branch(project: "/b/demo", name: "main").rows(in: stats, digests: samples)
        #expect(rows.map(\.path) == ["two"])
        #expect(rows.first?.cost == branch.cost)
        #expect(rows.first?.totals.messages == 1)
        #expect(rows.first?.gitBranch == "main")
        #expect(rows.first?.model == opus)
        let project = SessionScope.project("/a/demo").rows(in: stats, digests: samples)
        #expect(project.map(\.path) == ["one"])
        #expect(project.first?.totals.messages == 2)
        let model = SessionScope.model(opus).rows(in: stats, digests: samples)
        #expect(model.count == 2)
        #expect(model.allSatisfy { $0.totals.messages == 1 && $0.model == opus })
    }

    @Test func reportFilterAndArchiveFallback() {
        var archive = sample("archive", "/a/demo")
        archive.records = nil
        archive.buckets = archive.buckets.map { var item = $0; item.branch = nil; return item }
        let stats = StatsBuilder.build(digests: [archive], range: .week, now: now, filter: ReportFilter(model: sonnet))
        let rows = SessionScope.branch(project: "/a/demo", name: "main-fix").rows(in: stats, digests: [archive])
        #expect(rows.first?.totals.messages == 1)
        #expect(SessionScope.model(opus).rows(in: stats, digests: [archive]).isEmpty)
    }

    @Test func navigationRestoresSearchAndClearsObsoleteForwardHistory() {
        var navigation = DashboardNavigation()
        #expect(navigation.section == .overview)
        navigation.show(.branches)
        navigation.search = "main"
        navigation.inspect(.branch(project: "/repo", name: "main"))
        #expect(navigation.section == .sessions)
        #expect(navigation.search.isEmpty)
        navigation.back()
        #expect(navigation.section == .branches)
        #expect(navigation.search == "main")
        navigation.forward()
        #expect(navigation.scope == .branch(project: "/repo", name: "main"))
        navigation.back()
        navigation.show(.workshops)
        #expect(!navigation.canGoForward)
        navigation.show(.sessions)
        #expect(navigation.scope == nil)
        #expect(navigation.search.isEmpty)
    }

    @Test func customPeriodReopensAndSwitchesWithoutStaleDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-03-10T12:00:00Z"))
        var filter = ReportFilter(project: "/repo")
        filter.selectPeriod(.custom, now: now, calendar: calendar)
        let interval = try #require(filter.interval(now: now, calendar: calendar))
        #expect(interval.duration == 167 * 3600)
        let data = try JSONEncoder().encode(filter)
        var saved = try JSONDecoder().decode(ReportFilter.self, from: data)
        #expect(saved.period == .custom)
        saved.setDay(now, start: true, calendar: calendar)
        #expect(saved.interval(now: now, calendar: calendar)?.duration == 86400)
        saved.selectPeriod(.month)
        #expect(saved.start == nil && saved.end == nil && saved.calendarMonth)
        saved.selectPeriod(.preset)
        #expect(!saved.hasDateOverride && saved.project == "/repo")
    }
}
