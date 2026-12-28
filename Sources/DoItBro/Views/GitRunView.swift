import AppKit
import SwiftUI

/// The ✦ flow for git tasks ("git_commit") — approval-first, and bro never
/// touches main:
///   preview → pick the repo folder (remembered for next time)
///   review  → branch guard (commits/pushes only on "bro-bot"), changed
///             files, editable Conventional-Commits message, untracked
///             checkbox
///   action  → an explicit commit button, then an explicit push button —
///             one click = one git action, never chained, never automatic
/// Every git failure (not a repo, origin missing, conflicts, auth, …) shows
/// the raw git output right on screen.
struct GitRunView: View {
    @EnvironmentObject private var store: TaskStore

    let task: TaskItem
    /// The specific step being run — nil when running the whole task.
    var subtask: Subtask? = nil
    var onClose: () -> Void
    var onCelebrate: () -> Void

    private enum Phase: Equatable { case preview, working, review, done }
    @State private var phase: Phase = .preview
    @State private var busy = false
    @State private var progressLine = ""
    @State private var errorText: String?

    @State private var repoURL: URL?
    @State private var recon: GitRecon?

    @State private var subject = ""
    @State private var commitBody = ""
    @State private var includeUntracked = false
    @State private var committed = false
    @State private var showSetUpstream = false

    /// The user points bro at the repo once — remembered across runs.
    @AppStorage("lastGitRepo") private var lastRepoPath = ""

    private var intent: String {
        task.note.isEmpty ? task.title : "\(task.title). \(task.note)"
    }

    var body: some View {
        ZStack {
            DepthBackground()
            VStack(spacing: 12) {
                header
                switch phase {
                case .preview: ScrollView { previewStage }
                case .working: workingStage
                case .review:  ScrollView { reviewStage }
                case .done:    doneStage
                }
                if phase == .review { actionBar }
                if let err = errorText { errorCard(err) }
            }
            .padding(16)
        }
        .onAppear(perform: restoreLastRepo)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                (Text("bro's got ").foregroundStyle(Palette.text)
                 + Text("this").foregroundStyle(Palette.accentSoft))
                    .font(.system(size: 16, weight: .heavy))
                Text("you click commit. you click push. always on bro-bot, never main")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.faint)
            }
            Spacer()
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .opacity(busy ? 0.4 : 1)
            .help(busy ? "working…" : "close")
        }
    }

    // MARK: - Preview (approval-first)

    private var previewStage: some View {
        VStack(spacing: 12) {
            taskCard

            VStack(alignment: .leading, spacing: 8) {
                Text("BRO WILL")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.top, 2)
                    Text("read the diff → write a conventional commit message → YOU click commit, then YOU push. bro never pushes on his own.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                repoChip
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))

            HStack {
                Button {
                    onClose()
                } label: {
                    Text("not now")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Palette.card))
                        .overlay(Capsule().stroke(Palette.edge, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: startRecon) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle")
                        Text("go bro")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(repoURL == nil ? Palette.faint : Palette.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(repoURL == nil ? Palette.chip : Palette.accent))
                }
                .buttonStyle(.plain)
                .disabled(repoURL == nil)
                .help(repoURL == nil ? "pick the repo folder first" : "read the repo (read-only)")
            }
        }
    }

    private var taskCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(subtask == nil ? "THE TASK" : "THE STEP")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.faint)
            if let subtask {
                Text(task.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.faint)
                    .lineLimit(1)
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                    Text(subtask.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(task.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    private var repoChip: some View {
        Button(action: pickRepo) {
            HStack(spacing: 6) {
                Image(systemName: repoURL == nil ? "folder.badge.plus" : "folder.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(repoURL == nil ? Palette.blueSoft : Palette.accentSoft)
                Text(repoLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(repoURL == nil ? Palette.blueSoft : Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if repoURL != nil {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Palette.faint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(repoURL == nil ? Palette.blue.opacity(0.5) : Palette.edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("point bro at the repo folder")
    }

    private var repoLabel: String {
        guard let url = repoURL else { return "choose the repo folder…" }
        return shortPath(url.path)
    }

    // MARK: - Working

    private var workingStage: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34))
                .foregroundStyle(Palette.accent)
                .scaleEffect(busy ? 1.15 : 0.9)
                .opacity(busy ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                           value: busy)
            Text(progressLine.isEmpty ? "working on it…" : progressLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
        .frame(maxWidth: .infinity, minHeight: 380)
    }

    // MARK: - Review

    @ViewBuilder
    private var reviewStage: some View {
        if let r = recon {
            VStack(spacing: 12) {
                repoInfoCard(r)
                changesCard(r)
                messageCard(r)
                branchCard(r)
            }
        }
    }

    private func repoInfoCard(_ r: GitRecon) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("THE REPO")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.faint)
            infoRow("repo", repoURL?.lastPathComponent ?? "—")
            infoRow("branch", r.branch,
                    valueColor: r.isWorkBranch ? Palette.blueSoft : Palette.accentSoft)
            infoRow("origin", r.hasOrigin ? (r.originURL ?? "set") : "not set — add it on github first",
                    valueColor: r.hasOrigin ? Palette.textDim : Palette.accentSoft)
            if !r.hasUpstream {
                infoRow("upstream", "none yet — first push shows the command",
                        valueColor: Palette.faint)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    private func changesCard(_ r: GitRecon) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("THE CHANGES")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.faint)
            if r.isClean {
                Text("working tree clean — nothing to commit")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.accentSoft)
            } else {
                if !r.changed.isEmpty {
                    Text("\(r.changed.count) changed file\(r.changed.count == 1 ? "" : "s")")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    fileLines(r.changed)
                }
                if !r.untracked.isEmpty {
                    Text("\(r.untracked.count) untracked file\(r.untracked.count == 1 ? "" : "s")")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.blueSoft)
                    fileLines(r.untracked)
                }
                if !r.conflicts.isEmpty {
                    Text("merge conflicts — resolve them first: \(r.conflicts.joined(separator: ", "))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    /// Up to 5 file paths, then "+N more" — keeps the card scannable.
    private func fileLines(_ files: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(files.prefix(5), id: \.self) { f in
                Text("· \(f)")
                    .font(.system(size: 10, weight: .medium).monospaced())
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if files.count > 5 {
                Text("· +\(files.count - 5) more")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.faint)
            }
        }
    }

    private func messageCard(_ r: GitRecon) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("COMMIT MESSAGE")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                Spacer()
                Button(action: regenerateMessage) {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkle")
                        Text("rewrite")
                    }
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                }
                .buttonStyle(.plain)
                .disabled(busy || !r.hasChanges)
                .opacity(busy || !r.hasChanges ? 0.4 : 1)
                .help("let 105B write it again")
            }
            TextField("feat: …", text: $subject)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold).monospaced())
                .foregroundStyle(Palette.text)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

            ZStack(alignment: .topLeading) {
                TextEditor(text: $commitBody)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 11).monospaced())
                    .foregroundStyle(Palette.text)
                    .frame(minHeight: 40, maxHeight: 76)
                    .padding(4)
                if commitBody.isEmpty {
                    Text("body (optional) — what & why")
                        .font(.system(size: 11).monospaced())
                        .foregroundStyle(Palette.faint)
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.deep))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.edge, lineWidth: 1))

            if !r.untracked.isEmpty {
                Button {
                    includeUntracked.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: includeUntracked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 12))
                            .foregroundStyle(includeUntracked ? Palette.blueSoft : Palette.textDim)
                        Text("include untracked files (git add -A)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.textDim)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    /// The bro-bot guard, made visible: switch is its own explicit click,
    /// other branches are refused with the manual command.
    private func branchCard(_ r: GitRecon) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("THE BRANCH")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.faint)
            if r.isWorkBranch {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.blueSoft)
                    Text("on bro-bot — good to go")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                }
            } else if r.onMain {
                Text("you're on main — bro never commits on main")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.accentSoft)
                Button(action: doSwitchBranch) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                        Text("switch to bro-bot")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Palette.accent))
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .opacity(busy ? 0.4 : 1)
                .help("creates bro-bot if needed; your uncommitted changes come along")
            } else {
                Text("bro only commits on \"bro-bot\" — switch manually:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.accentSoft)
                monoCommand("git checkout \(GitExecutor.workBranch)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.stroke, lineWidth: 1))
    }

    /// The command shown for a first push on a fresh branch — displayed with
    /// a copy button, never auto-run (locked decision).
    @ViewBuilder
    private var setUpstreamCard: some View {
        if showSetUpstream, let r = recon {
            VStack(alignment: .leading, spacing: 6) {
                Text("FIRST PUSH — RUN THIS IN TERMINAL")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.faint)
                monoCommand(GitExecutor.setUpstreamCommand(branch: r.branch))
                Text("bro never runs set-upstream for you — copy it, run it, then push again.")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.faint)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accentDeep))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.accent.opacity(0.35), lineWidth: 1))
        }
    }

    // MARK: - Action bar (pinned — one click = one git action)

    private var actionBar: some View {
        VStack(spacing: 8) {
            setUpstreamCard
            HStack(spacing: 8) {
                Text(actionStatus)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.faint)
                    .lineLimit(1)
                Spacer()
                Button(action: doCommit) {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                        Text("commit")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(canCommit ? Palette.onAccent : Palette.faint)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(canCommit ? Palette.accent : Palette.chip))
                }
                .buttonStyle(.plain)
                .disabled(!canCommit)
                .help("git commit — runs once, on your click")

                Button(action: doPush) {
                    HStack(spacing: 5) {
                        Image(systemName: "paperplane.fill")
                        Text("push")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(canPush ? Palette.onAccent : Palette.faint)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(canPush ? Palette.blue : Palette.chip))
                }
                .buttonStyle(.plain)
                .disabled(!canPush)
                .help("git push — runs once, on your click, after commit")
            }
        }
    }

    private var actionStatus: String {
        guard let r = recon else { return "" }
        if r.isClean { return "nothing to commit" }
        if !r.conflicts.isEmpty { return "resolve merge conflicts first" }
        if !r.isWorkBranch { return r.onMain ? "switch to bro-bot to commit" : "switch to bro-bot manually first" }
        if committed { return "committed ✓" }
        if !r.hasOrigin { return "origin not set — commit locally, add origin later" }
        return "review the message, then commit"
    }

    private var canCommit: Bool {
        guard let r = recon, !busy, !committed else { return false }
        guard r.isWorkBranch, r.conflicts.isEmpty, !r.isClean else { return false }
        let hasSomething = r.hasChanges || (includeUntracked && !r.untracked.isEmpty)
        return hasSomething && !subject.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var canPush: Bool {
        guard let r = recon, !busy, committed else { return false }
        return r.hasOrigin
    }

    // MARK: - Done

    private var doneStage: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 36))
                .foregroundStyle(Palette.blueSoft)
            Text("pushed to origin/\(GitExecutor.workBranch) ✦")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.text)
            Text(subject)
                .font(.system(size: 11, weight: .medium).monospaced())
                .foregroundStyle(Palette.textDim)
                .multilineTextAlignment(.center)
            Button {
                onClose()
            } label: {
                Text("nice")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Palette.accent))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, minHeight: 380)
    }

    // MARK: - Error card (raw git output, shown verbatim)

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.accentSoft)
                Text("git said")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.accentSoft)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(message, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                }
                .buttonStyle(.plain)
                .help("copy the error")
            }
            ScrollView {
                Text(message)
                    .font(.system(size: 10, weight: .medium).monospaced())
                    .foregroundStyle(Palette.accentSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 84)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accentDeep))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.accent.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Small helpers

    private func infoRow(_ label: String, _ value: String,
                         valueColor: Color = Palette.text) -> some View {
        HStack(alignment: .top) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Palette.faint)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
        }
    }

    /// A monospace command line with a copy button (branch refusals,
    /// set-upstream) — shown, never executed by bro.
    private func monoCommand(_ command: String) -> some View {
        HStack {
            Text(command)
                .font(.system(size: 10, weight: .semibold).monospaced())
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
            }
            .buttonStyle(.plain)
            .help("copy the command")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(Palette.deep))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Palette.edge, lineWidth: 1))
    }

    private func shortPath(_ path: String) -> String {
        path.replacingOccurrences(of: NSHomeDirectory() + "/", with: "~/")
    }

    // MARK: - Actions

    private func restoreLastRepo() {
        guard repoURL == nil, !lastRepoPath.isEmpty else { return }
        let url = URL(fileURLWithPath: lastRepoPath)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
           isDir.boolValue {
            repoURL = url
        }
    }

    private func pickRepo() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.message = "Pick the repo folder (the one containing .git)"
        panel.directoryURL = repoURL ?? URL(fileURLWithPath: NSHomeDirectory())
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            repoURL = url
            lastRepoPath = url.path
            errorText = nil
        }
    }

    /// Recon + commit-message generation, all off the main thread.
    private func startRecon() {
        guard let repo = repoURL, !busy else { return }
        errorText = nil
        committed = false
        showSetUpstream = false
        phase = .working
        progressLine = "reading \(repo.lastPathComponent)…"
        busy = true
        let userIntent = intent
        Task.detached {
            do {
                let r = try GitExecutor.recon(in: repo)
                var generatedSubject = ""
                var generatedBody = ""
                if r.hasChanges {
                    await MainActor.run { progressLine = "writing the commit message… ✦" }
                    let msg = try await TaskParser.gitCommitMessage(
                        repo: repo.lastPathComponent,
                        branch: r.branch,
                        changedFiles: r.changed,
                        diff: r.diff,
                        intent: userIntent)
                    generatedSubject = msg.subject
                    generatedBody = msg.body
                }
                // immutable copies — no mutable state crosses into the
                // MainActor closure (Swift 6 sendability-clean)
                let finalSubject = generatedSubject
                let finalBody = generatedBody
                await MainActor.run {
                    busy = false
                    recon = r
                    subject = finalSubject
                    commitBody = finalBody
                    includeUntracked = false
                    phase = .review
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = error.localizedDescription
                    phase = .preview
                }
            }
        }
    }

    private func regenerateMessage() {
        guard let r = recon, !busy else { return }
        busy = true
        let repoName = repoURL?.lastPathComponent ?? "repo"
        let userIntent = intent
        Task.detached {
            do {
                let msg = try await TaskParser.gitCommitMessage(
                    repo: repoName,
                    branch: r.branch,
                    changedFiles: r.changed,
                    diff: r.diff,
                    intent: userIntent)
                await MainActor.run {
                    busy = false
                    subject = msg.subject
                    commitBody = msg.body
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    /// One click = one git action. Runs off-main, shows raw stderr on failure.
    private func runBlocked(_ work: @escaping () throws -> Void, done: @escaping () -> Void) {
        busy = true
        Task.detached {
            let result: Result<Void, Error> = Result { try work() }
            await MainActor.run {
                busy = false
                switch result {
                case .success:
                    errorText = nil
                    done()
                case .failure(let e):
                    errorText = e.localizedDescription
                }
            }
        }
    }

    private func doSwitchBranch() {
        guard let repo = repoURL else { return }
        runBlocked({
            try GitExecutor.switchToWorkBranch(in: repo)
        }, done: {
            refreshRecon()
        })
    }

    private func refreshRecon() {
        guard let repo = repoURL, !busy else { return }
        busy = true
        Task.detached {
            do {
                let r = try GitExecutor.recon(in: repo)
                await MainActor.run {
                    busy = false
                    recon = r
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func doCommit() {
        guard let repo = repoURL else { return }
        let message = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let withUntracked = includeUntracked
        runBlocked({
            try GitExecutor.commit(in: repo, message: message, includeUntracked: withUntracked)
        }, done: {
            committed = true
        })
    }

    private func doPush() {
        guard let repo = repoURL, committed else { return }
        // no upstream → show the exact command, never run it (locked decision)
        if let r = recon, !r.hasUpstream {
            showSetUpstream = true
            return
        }
        runBlocked({
            try GitExecutor.push(in: repo)
        }, done: {
            finishPush()
        })
    }

    private func finishPush() {
        if let s = subtask {
            store.setSubtaskDone(taskID: task.id, subtaskID: s.id, done: true)
        } else {
            store.setStatus(.done, for: task.id)
        }
        onCelebrate()
        phase = .done
    }
}
