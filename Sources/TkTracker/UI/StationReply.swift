import AppKit
import SwiftUI

/// A provider session ID is different from an Orca chat address. Only the
/// person sending a message can choose the destination. Never guess by title.
struct StationReply: View {
    let agent: WorkshopAgent
    let demo: Bool
    let addSample: (String) -> Void
    let close: () -> Void
    @State private var bridge = StationOrca()
    @State private var chats: [StationChat] = []
    @State private var destination: StationChat?
    @State private var draft = ""
    @State private var loading = false
    @State private var sending = false
    @State private var result: String?
    @State private var failed = false
    @State private var steer = false
    @State private var reload = 0
    @FocusState private var writing: Bool

    private var validDraft: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            draft.utf8.count <= StationOrca.maximumMessageBytes && !draft.utf8.contains(0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if demo {
                    Label("Demo only · \(agent.stationName)", systemImage: "text.bubble")
                } else {
                    Menu {
                        ForEach(chats) { chat in
                            Button { destination = chat; result = nil } label: {
                                Label(address(chat), systemImage: destination == chat ? "checkmark" : "bubble.left")
                            }
                        }
                    } label: {
                        Text(destination?.title ?? (loading ? "Looking for chats…" : "Choose an Orca chat"))
                            .lineLimit(1).truncationMode(.middle)
                    }
                    .disabled(chats.isEmpty || sending).controlSize(.small)
                    Button { reload += 1 } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.plain).help("Refresh local chats").accessibilityLabel("Refresh local chats")
                        .disabled(sending || loading)
                }
                Spacer(minLength: 0)
                Button { close() } label: { Image(systemName: "xmark").frame(width: 19, height: 19) }
                    .buttonStyle(.plain).disabled(sending).accessibilityLabel("Close reply").help("Close reply")
            }
            if !demo {
                Text(destination.map(address) ?? "Select the exact chat to receive your message.")
                    .foregroundStyle(StationDeskColor.secondary).lineLimit(2).truncationMode(.middle)
                    .help(destination.map(address) ?? "Chats are never paired by name.")
            }
            TextField("Write a message…", text: $draft, axis: .vertical)
                .textFieldStyle(.plain).lineLimit(2...5).font(.system(size: 13.5)).focused($writing)
                .padding(9).background(StationDeskColor.base, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(writing ? WorkshopState.working.tint : StationDeskColor.rule))
                .disabled(sending)
            if draft.utf8.count > StationOrca.maximumMessageBytes {
                Text("Shorten the message to 16 KB.").foregroundStyle(WorkshopState.needsInput.tint)
            } else if let result {
                Text(result).foregroundStyle(failed ? WorkshopState.needsInput.tint : StationDeskColor.secondary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            HStack(spacing: 8) {
                Button("Copy") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    if pasteboard.setString(draft, forType: .string) { result = "Draft copied."; failed = false }
                }.disabled(draft.isEmpty)
                Spacer(minLength: 0)
                if !demo {
                    Toggle("Steer now", isOn: $steer).toggleStyle(.checkbox).disabled(sending)
                        .help("Steer an active turn immediately. Otherwise the message waits for that turn to finish.")
                }
                Button(demo ? "Try reply" : sending ? "Sending…" : steer ? "Steer" : "Send") {
                    submit()
                }
                .buttonStyle(.borderedProminent).disabled(!validDraft || sending || (!demo && destination == nil))
                .keyboardShortcut(.return, modifiers: .command)
            }.controlSize(.small)
        }
        .padding(12).background(StationDeskColor.panel).font(.system(size: 12))
        .task(id: reload) {
            guard !demo else { return }
            loading = true
            destination = nil
            chats = []
            do {
                let found = try await bridge.chats(for: agent.source)
                guard !Task.isCancelled else { return }
                chats = found
                result = found.isEmpty ? "No open \(agent.source.displayName) chats in Orca. You can still copy a draft." : nil
                failed = false
            } catch {
                guard !Task.isCancelled else { return }
                result = error.localizedDescription
                failed = true
            }
            loading = false
        }
    }

    private func address(_ chat: StationChat) -> String {
        "\(chat.workspace) · \(chat.title) · \(chat.id.suffix(8))"
    }

    private func submit() {
        guard !sending, validDraft else { return }
        if demo {
            addSample(draft)
            draft = ""
            result = "Added to this demo only."
            failed = false
            return
        }
        guard let chat = destination else { return }
        sending = true
        result = nil
        let text = draft, immediate = steer
        Task {
            defer { sending = false }
            do {
                let status = try await bridge.send(text, to: chat, steer: immediate)
                result = status
                failed = false
                draft = ""
            } catch {
                result = error.localizedDescription
                failed = true
            }
        }
    }
}

/// A root session can be resumed with the provider's CLI. Only the selected
/// account directory, project and validated session identifier are passed.
/// No prompt, draft or message is written into the launcher.
struct StationResume {
    let command: String
    init?(agent: WorkshopAgent, profile: SourceProfile) {
        guard agent.parentID == nil, agent.presenceConfirmed, !agent.sessionID.isEmpty,
              agent.sessionID.first?.isLetter == true || agent.sessionID.first?.isNumber == true,
              agent.id == WorkshopAgent.key(profile: profile.id, source: profile.source, session: agent.sessionID),
              agent.sessionID.utf8.count <= 160,
              agent.sessionID.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
              profile.enabled, profile.id == agent.profileID, profile.source == agent.source,
              profile.root.lastPathComponent == (agent.source == .codex ? "sessions" : "projects"),
              agent.projectPath.hasPrefix("/"), !agent.projectPath.contains("\0") else { return nil }
        let home = profile.root.deletingLastPathComponent().path
        let variable = agent.source == .codex ? "CODEX_HOME" : "CLAUDE_CONFIG_DIR"
        let resume = agent.source.resumeCommand(sessionId: agent.sessionID)
        command = "cd -- " + Self.quote(agent.projectPath) + " && " + variable + "=" + Self.quote(home) + " " + resume
    }

    private static func quote(_ literal: String) -> String {
        "'" + literal.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    @MainActor func open() async throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("TkTracker-" + UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let script = folder.appendingPathComponent("Resume.command")
        // Terminal opens only on an explicit click. The script removes itself
        // before starting the CLI, even if the configured folder has gone away.
        let launch = """
        #!/bin/zsh -f
        /bin/rm -f -- "$0"
        /bin/rmdir -- "${0:h}"
        export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
        \(command)
        """
        do {
            try Data(launch.utf8).write(to: script, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            _ = try await NSWorkspace.shared.open([script], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                                  configuration: NSWorkspace.OpenConfiguration())
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
    }
}
