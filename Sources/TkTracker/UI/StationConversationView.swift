import AppKit
import SwiftUI

/// The conversation has its own short-lived reader. Neither the roster nor
/// the usage archive ever receives the messages in this panel.
struct StationConversationView: View {
    let agent: WorkshopAgent
    let index: StationDeskIndex
    let profile: SourceProfile?
    let policy: PrivacyPolicy
    let demoTime: Date?
    @Binding var expanded: Bool
    let close: () -> Void
    @State private var reader = StationConversationReader()
    @State private var conversation: StationConversation?
    @State private var failure: String?
    @State private var visible = false
    @State private var query = ""
    @State private var limit = 40
    @State private var paused = false
    @State private var copied: String?
    @State private var atBottom = true
    @State private var refresh = 0
    @State private var loadingEarlier = false
    #if DEBUG
    @State private var replying = ProcessInfo.processInfo.arguments.contains("--workshops-snapshot") && ProcessInfo.processInfo.arguments.contains("--reply")
    #else
    @State private var replying = false
    #endif
    @State private var confirmResume = false
    @State private var launchFailed = false
    @FocusState private var searching: Bool

    private struct Request: Equatable {
        let visible, paused, confirmed: Bool
        let path: String?
        let profile: SourceProfile?
        let policy: PrivacyPolicy
        let limit, refresh: Int
        let demo: Date?
    }

    var body: some View {
        let request = Request(visible: visible || demoTime != nil, paused: paused, confirmed: agent.presenceConfirmed,
                              path: agent.digestPath, profile: profile, policy: policy, limit: limit, refresh: refresh, demo: demoTime)
        VStack(spacing: 0) {
            header
            Divider()
            search
            Divider()
            if !request.confirmed || policy.omitTitles {
                placeholder("Conversation unavailable", "Check session visibility and privacy settings.")
            } else if let failure {
                placeholder("Can’t read this conversation", failure)
            } else if let conversation {
                messages(conversation)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            if replying && request.confirmed && !policy.omitTitles {
                StationReply(agent: agent, demo: demoTime != nil, addSample: { text in
                    var rows = conversation?.messages ?? []
                    rows.append(StationMessage(id: UUID().uuidString, role: .user, text: text, date: Date()))
                    conversation = StationConversation(messages: rows, hasEarlier: false)
                }, close: { replying = false })
            } else {
                actions
            }
        }
        .background(StationDeskColor.base)
        .background { StationLiveVisibility(visible: $visible).allowsHitTesting(false).accessibilityHidden(true) }
        .task(id: request) { await observe(request) }
        .onChange(of: request.confirmed) { _, present in
            if !present { replying = false; paused = false }
        }
        .onChange(of: request.path) { paused = false; conversation = nil; replying = false }
        .onChange(of: request.visible) { _, shown in if !shown { paused = false } }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { copied = nil }
        }
        .onExitCommand {
            if replying { replying = false }
            else if !query.isEmpty { query = "" }
            else if expanded { expanded = false }
            else { close() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                StationDeskPortrait(agent: agent, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.stationName).font(.system(size: 16, weight: .semibold))
                    Text(agent.stationModel + " · " + index.projectName(for: agent))
                        .font(.system(size: 12)).foregroundStyle(StationDeskColor.secondary)
                }.lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                control(expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                        expanded ? "Show room" : "Expand conversation") { expanded.toggle() }
                control("xmark", "Close conversation") { close() }
            }
            Text(index.assignment(for: agent)).font(.system(size: 14, weight: .semibold))
                .lineLimit(2).help(index.assignment(for: agent)).textSelection(.enabled)
            HStack {
                StationDeskState(agent: agent)
                Spacer()
                if demoTime != nil {
                    Text("Sample conversation").foregroundStyle(StationDeskColor.secondary)
                } else {
                    Button { paused.toggle() } label: {
                        Label(paused ? "Resume updates" : "Pause updates", systemImage: paused ? "play" : "pause")
                    }.buttonStyle(.link).disabled(conversation == nil)
                }
            }.font(.system(size: 12)).lineLimit(1)
        }.padding(14).background(StationDeskColor.raised)
    }

    private var search: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(StationDeskColor.secondary)
            TextField("Search loaded messages", text: $query).textFieldStyle(.plain)
                .focused($searching).font(.system(size: 13))
            if !query.isEmpty {
                control("xmark.circle.fill", "Clear search") { query = "" }
            }
            Button("Find in conversation") { searching = true }
                .keyboardShortcut("f", modifiers: .command).frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
        }.padding(.horizontal, 14).frame(height: 39).background(StationDeskColor.panel)
    }

    private func messages(_ feed: StationConversation) -> some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = term.isEmpty ? feed.messages : feed.messages.filter { $0.text.localizedStandardContains(term) }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if feed.hasEarlier {
                        Button(loadingEarlier ? "Loading…" : "Load earlier messages") {
                            paused = false
                            loadingEarlier = true
                            limit = min(300, limit + 60)
                            refresh += 1
                        }.buttonStyle(.link).disabled(loadingEarlier).padding(.vertical, 12).frame(maxWidth: .infinity)
                    } else if feed.messages.count == 300 {
                        Text("Showing the most recent 300 messages").font(.caption).padding(12)
                    }
                    if rows.isEmpty {
                        Text(term.isEmpty ? "No visible messages in this session yet." : "No matches in the loaded messages.")
                            .foregroundStyle(StationDeskColor.secondary).padding(18)
                    } else {
                        ForEach(rows) { message in
                            messageRow(message).id(message.id)
                            Divider()
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .frame(maxWidth: expanded ? 800 : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentSize.height - g.visibleRect.maxY < 48
            } action: { _, near in atBottom = near }
            .onChange(of: rows.last?.id) { old, _ in
                if term.isEmpty && (old == nil || atBottom) { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: term) {
                if term.isEmpty { proxy.scrollTo("end", anchor: .bottom) }
                else if let first = rows.first { proxy.scrollTo(first.id, anchor: .top) }
            }
            .overlay(alignment: .bottomTrailing) {
                if !atBottom && !rows.isEmpty {
                    Button { proxy.scrollTo("end", anchor: .bottom) } label: {
                        Label("Latest", systemImage: "arrow.down")
                    }.controlSize(.small).padding(12)
                }
            }
        }
    }

    private func messageRow(_ message: StationMessage) -> some View {
        let fromUser = message.role == .user
        let name = fromUser ? (agent.parentID == nil ? "You" : "Request") : agent.stationName
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                if fromUser {
                    Image(systemName: "person.crop.circle").font(.system(size: 17)).frame(width: 21)
                } else { StationDeskPortrait(agent: agent, size: 21) }
                Text(name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                if let date = message.date {
                    Text(date, format: .dateTime.hour().minute()).monospacedDigit()
                        .foregroundStyle(StationDeskColor.secondary).help(date.formatted())
                }
                Spacer()
                control(copied == message.id ? "checkmark" : "doc.on.doc", "Copy message") {
                    copy(message.text, as: message.id)
                }
            }.font(.system(size: 11.5))
            Text(verbatim: message.text).font(.system(size: expanded ? 15 : 13.5)).lineSpacing(3)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, expanded ? 22 : 15).padding(.vertical, 12)
            .background(fromUser ? StationDeskColor.panel : StationDeskColor.base)
    }

    private func placeholder(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: "text.bubble").font(.title2).foregroundStyle(StationDeskColor.secondary)
            Text(title).font(.headline)
            Text(detail).font(.callout).multilineTextAlignment(.center).foregroundStyle(StationDeskColor.secondary)
            if failure != nil { Button("Try again") { paused = false; refresh += 1 } }
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var resume: StationResume? {
        guard demoTime == nil, let profile, conversation != nil else { return nil }
        return StationResume(agent: agent, profile: profile)
    }

    private var actions: some View {
        HStack(spacing: 9) {
            if demoTime == nil {
                Menu {
                    if let resume {
                        Button("Resume in Terminal…") { confirmResume = true }
                        Button("Copy resume command") { copy(resume.command, as: "command") }
                        Divider()
                    }
                    Button("Copy session ID") { copy(agent.sessionID, as: "session") }
                } label: {
                    Label(copied == "command" || copied == "session" ? "Copied" : resume == nil ? "Session" : "Continue",
                          systemImage: "ellipsis.circle")
                }.menuStyle(.borderlessButton).fixedSize().controlSize(.small)
                .confirmationDialog("Resume this session in Terminal?", isPresented: $confirmResume) {
                    Button("Resume in Terminal") {
                        Task {
                            do { try await resume?.open() }
                            catch { launchFailed = true }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This opens a new \(agent.source.displayName) terminal for the same session in \(agent.projectPath). The original window stays open. Avoid giving both windows instructions at once.")
                }
                .alert("Couldn’t open Terminal", isPresented: $launchFailed) { Button("OK") {} }
                    message: { Text("Use Copy resume command to continue from your terminal.") }
            } else {
                Label("Demo", systemImage: "lock").foregroundStyle(StationDeskColor.secondary)
            }
            Spacer(minLength: 0)
            Button { replying = true } label: {
                Label(demoTime == nil ? "Reply in Orca" : "Try a reply", systemImage: "arrowshape.turn.up.left")
            }.controlSize(.small).buttonStyle(.borderedProminent).disabled(!agent.presenceConfirmed || policy.omitTitles)
        }.font(.system(size: 12)).padding(.horizontal, 14).frame(height: 42).background(StationDeskColor.panel)
    }

    private func control(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12)).frame(width: 23, height: 23).contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private func copy(_ text: String, as key: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if pasteboard.setString(text, forType: .string) { copied = key }
    }

    private func observe(_ request: Request) async {
        guard request.visible, request.confirmed, !request.policy.omitTitles else {
            reader = StationConversationReader()
            conversation = nil
            failure = nil
            return
        }
        if let now = request.demo {
            conversation = WorkshopDemo.conversation(for: agent, now: now)
            return
        }
        guard let profile = request.profile else {
            conversation = nil
            failure = "This account is no longer available."
            return
        }
        guard !request.paused else { return }
        while !Task.isCancelled {
            do {
                let value: StationConversation
                if loadingEarlier {
                    value = try await reader.loadEarlier(agent: agent, profile: profile, policy: request.policy, limit: request.limit)
                } else {
                    value = try await reader.read(agent: agent, profile: profile, policy: request.policy, limit: request.limit)
                }
                try Task.checkCancellation()
                loadingEarlier = false
                if value != conversation { conversation = value }
                failure = nil
            } catch {
                guard !Task.isCancelled else { return }
                conversation = nil
                loadingEarlier = false
                failure = error.localizedDescription
            }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }
}

extension WorkshopDemo {
    static func conversation(for agent: WorkshopAgent, now: Date) -> StationConversation {
        let updates: [String]
        switch agent.sessionID {
        case "api":
            updates = ["I’ll check the import path and split out the migration, validation and documentation work.",
                       "The importer accepts routes without elevation data. I’m waiting for the team’s checks before finalizing the review."]
        case "auth":
            updates = ["I’m checking the route fixtures for missing elevation points.", "I found two tracks without altitude samples. I’m checking how the importer handles them."]
        case "design":
            updates = ["I compared the two layouts. The wider aisle keeps the desks clear when someone walks past.",
                       "Which layout should I use for Clock Hall?"]
        case "tests":
            updates = ["I’m running the session cleanup tests with two agents leaving the same room.", "The first exit leaves the other agent visible. I’m checking the final window close now."]
        case "docs":
            updates = ["I’m checking how the route importer reports missing fields.", "The examples now include routes with and without elevation data."]
        default:
            updates = [agent.stationActivity + " · " + agent.stationAssignment]
        }
        let text = [agent.stationAssignment] + updates
        return StationConversation(messages: text.enumerated().map { i, body in
            StationMessage(id: "sample-\(i)", role: i == 0 ? .user : .assistant, text: body,
                           date: now.addingTimeInterval(-Double(text.count - i) * 90))
        }, hasEarlier: false)
    }
}
