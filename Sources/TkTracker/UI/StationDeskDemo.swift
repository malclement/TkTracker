import Foundation

/// A replayable sample with a real transition history for each agent.
enum WorkshopDemo {
    /// A small, continuously observable team for trying the actual room
    /// choreography without connecting accounts or starting a live session.
    static func teamwork(now: Date) -> [WorkshopAgent] {
        agents(step: 0, now: now).filter { ["api", "docs", "auth"].contains($0.sessionID) }
    }

    static func caption(step: Int) -> String {
        switch step % 5 {
        case 1: return "Mina starts a tool. Alba needs input."
        case 2: return "Finn finishes. Cleo’s activity is unavailable."
        case 3: return "The TrailForge session closes."
        case 4: return "A new project opens."
        default: return "Sample sessions"
        }
    }

    static func agents(step: Int, now: Date, crowd: Int = 0) -> [WorkshopAgent] {
        let stage = step % 5
        typealias Change = (Int, WorkshopState, WorkshopToolKind?)
        func agent(_ id: String, _ name: String, _ task: String, _ events: [Change],
                   project: String = "TkTracker", parent: String? = nil,
                   source: UsageSource = .codex, model: String? = "gpt-5.4", order: Double = 0) -> WorkshopAgent {
            let recent = events.filter { $0.0 <= 12 + stage }
            let history = recent.map { offset, state, tool in
                WorkshopEvent(id: "\(id)-\(offset)", date: now.addingTimeInterval(Double(offset - 12 - stage) * 60),
                              state: state, label: tool?.label ?? state.label)
            }
            let state = history.last?.state ?? .unavailable
            var item = WorkshopAgent(id: WorkshopAgent.key(profile: "demo", source: source, session: id),
                sessionID: id, profileID: "demo", source: source, parentSessionID: parent,
                projectPath: "/Demo/" + project, title: task, model: model, state: state,
                activity: history.last?.label ?? state.label, tool: recent.last?.2,
                lastActivity: history.last(where: { $0.state != .unavailable })?.date,
                openedAt: now.addingTimeInterval(-1200 + order), events: history)
            item.agentName = name
            return item
        }
        var result = [
            agent("studio", "Mina", "Fix clipped labels in Workshops",
                  [(0, .working, nil), (2, .usingTool, .read), (7, .usingTool, .edit), (9, .working, nil),
                   (11, .usingTool, .edit), (13, .usingTool, .run), (14, .usingTool, .read),
                   (15, .usingTool, .edit), (16, .completed, nil)]),
            agent("design", "Alba", "Choose the layout for Clock Hall",
                  [(2, .working, nil), (4, .usingTool, .search), (6, .usingTool, .edit), (10, .needsInput, nil),
                   (14, .working, nil), (15, .completed, nil)], parent: "studio", model: "gpt-5.4-mini", order: 1),
            agent("tests", "Finn", "Test session cleanup on exit",
                  [(3, .working, nil), (5, .usingTool, .read), (8, .usingTool, .run), (14, .completed, nil)],
                  parent: "studio", model: "gpt-5.4-mini", order: 2),
            agent("notes", "Leon", "Draft the macOS release notes",
                  [(0, .usingTool, .edit), (4, .working, nil), (6, .completed, nil), (14, .working, nil)],
                  source: .claude, model: "claude-opus-4-6", order: 2.5),
            agent("website", "Rose", "Polish the project gallery",
                  [(0, .completed, nil), (4, .idle, nil)], project: "Portfolio", source: .claude, model: "claude-sonnet-4-6", order: 3)
        ]
        if stage != 3 {
            result += [
                agent("api", "Eli", "Review the route import API",
                      [(0, .working, nil), (1, .usingTool, .edit), (3, .waitingForAgents, nil),
                       (16, .needsInput, nil)], project: "TrailForge", order: 4),
                agent("review", "Hugo", "Compare imported routes", [(1, .usingTool, .search), (11, .working, nil)],
                      project: "TrailForge", parent: "api", order: 5),
                agent("auth", "Cleo", "Find routes missing elevation data",
                      [(1, .working, nil), (4, .usingTool, .read), (9, .usingTool, .search),
                       (14, .unavailable, nil), (16, .usingTool, .read)],
                      project: "TrailForge", parent: "api", model: "gpt-5.4-mini", order: 5.1),
                agent("schema", "June", "Check the route database migration",
                      [(3, .working, nil), (7, .usingTool, .read), (13, .usingTool, .edit), (14, .working, nil)],
                      project: "TrailForge", parent: "api", model: "gpt-5.4-mini", order: 5.2),
                agent("docs", "Lara", "Update the API docs", [(2, .working, nil), (10, .usingTool, .edit)],
                      project: "TrailForge", parent: "api", order: 5.3)
            ]
        }
        if stage == 4 {
            result.append(agent("new", "Kia", "Start a new idea", [(16, .working, nil)], project: "Notebook", source: .claude, model: "claude-sonnet-4-6", order: 6))
        }
        let count = min(max(crowd, 0), 300)
        for i in 0..<count {
            let state: WorkshopState = i == count - 1 ? .needsInput : i == count - 2 ? .unavailable : [.usingTool, .completed, .idle, .interrupted, .working][i % 5]
            let task = ["Check watch events", "Validate session restore", "Review chart labels", "Compare room layouts", "Validate usage totals"][i % 5]
            result.append(agent("extra-\(i)", "Agent \(i + 1)", task,
                                [(1, .working, nil), (4, .usingTool, .read), (7 + i % 5, state, state == .usingTool ? .edit : nil)],
                                parent: "studio", model: state == .unavailable ? nil : "gpt-5.4-mini", order: 7 + Double(i)))
        }
        return result
    }

    static func tokens(for agents: [WorkshopAgent]) -> [String: Int] {
        let samples = ["studio": 3_400_000, "design": 420_000, "tests": 96_000, "notes": 150_000, "website": 1_800_000,
                       "api": 12_000_000, "review": 260_000, "auth": 80_000, "schema": 40_000, "docs": 20_000, "new": 4_000]
        return Dictionary(uniqueKeysWithValues: agents.map { ($0.id, samples[$0.sessionID] ?? 12_000) })
    }
}
