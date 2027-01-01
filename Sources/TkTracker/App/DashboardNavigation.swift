import Foundation

enum DashboardSection: String, CaseIterable, Identifiable {
    case overview, workshops, projects, branches, sessions, models

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .overview: "chart.pie"
        case .workshops: "cube"
        case .projects: "folder"
        case .branches: "arrow.triangle.branch"
        case .sessions: "bubble.left"
        case .models: "cpu"
        }
    }
}

struct DashboardNavigation {
    private enum Route: Equatable {
        case page(DashboardSection)
        case sessions(SessionScope)
    }

    private struct Location {
        let route: Route
        var search = ""
    }

    private var current = Location(route: .page(.overview))
    private var past: [Location] = []
    private var future: [Location] = []

    var section: DashboardSection {
        if case .page(let page) = current.route { return page }
        return .sessions
    }
    var scope: SessionScope? {
        if case .sessions(let scope) = current.route { return scope }
        return nil
    }
    var search: String {
        get { current.search }
        set { current.search = newValue }
    }
    var canGoBack: Bool { !past.isEmpty }
    var canGoForward: Bool { !future.isEmpty }

    mutating func show(_ section: DashboardSection) { visit(.page(section)) }
    mutating func inspect(_ scope: SessionScope) { visit(.sessions(scope)) }

    private mutating func visit(_ route: Route) {
        guard current.route != route else { return }
        past.append(current)
        if past.count > 60 { past.removeFirst() }
        future.removeAll()
        current = Location(route: route)
    }

    mutating func back() {
        guard let destination = past.popLast() else { return }
        future.append(current)
        current = destination
    }

    mutating func forward() {
        guard let destination = future.popLast() else { return }
        past.append(current)
        current = destination
    }
}

/// A report row identifies contributing requests. A session can change both
/// model and branch, so its final metadata alone can't identify those requests.
enum SessionScope: Equatable {
    case project(String)
    case branch(project: String, name: String)
    case model(String)

    var label: String {
        switch self {
        case .project(let path): (path as NSString).abbreviatingWithTildeInPath
        case let .branch(project, name): "\((project as NSString).abbreviatingWithTildeInPath)  /  \(name)"
        case .model(let id): ModelIdentity.displayName(id)
        }
    }

    func rows(in stats: DashboardStats, digests: [FileDigest], calendar: Calendar = .current) -> [SessionRow] {
        let now = stats.generatedAt
        let interval = stats.reportFilter?.interval(now: now, calendar: calendar)
        let start = (interval?.start ?? stats.range.start(now: now, calendar: calendar))?.timeIntervalSince1970
        let end = min(interval?.end.timeIntervalSince1970 ?? .infinity, now.timeIntervalSince1970 + 1)
        let candidates = digests.filter { digest in
            switch self {
            case .project(let key), .branch(let key, _): digest.projectKey == key
            case .model: true
            }
        }
        let filtered = stats.reportFilter?.apply(to: candidates) ?? candidates
        let byPath = Dictionary(filtered.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        return stats.sessions.compactMap { row in
            guard var digest = byPath[row.path] else { return nil }
            if case .project = self { return row }
            var totals = TokenTotals()
            var cost = 0.0
            var latest: HourBucket?
            for request in digest.accountingBuckets {
                guard request.epoch >= (start ?? -.infinity), request.epoch < end else { continue }
                switch self {
                case .branch(_, let branch):
                    guard digest.branch(for: request) == branch else { continue }
                case .model(let model):
                    guard request.model == model else { continue }
                case .project: break
                }
                totals.add(request.totals)
                cost += request.cost
                if request.epoch > (latest?.epoch ?? -.infinity) { latest = request }
            }
            guard let latest else { return nil }
            digest.lastModel = latest.model
            digest.gitBranch = digest.branch(for: latest)
            return StatsBuilder.sessionRow(digest: digest, totals: totals, cost: cost, isLive: row.isLive)
        }
    }
}
