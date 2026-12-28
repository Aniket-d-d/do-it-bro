import Foundation

/// A git failure whose raw stderr is surfaced for on-screen display.
struct GitError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Everything the review screen needs about a repo — gathered READ-ONLY.
struct GitRecon {
    let branch: String
    let hasOrigin: Bool
    let originURL: String?
    let changed: [String]        // tracked modifications (staged + unstaged)
    let untracked: [String]
    let conflicts: [String]      // unmerged paths (UU / AA / DD)
    let diff: String             // capped at 15k chars
    let recentSubjects: [String] // last 5 commit subjects (style reference)
    let hasUpstream: Bool

    var isWorkBranch: Bool { branch == GitExecutor.workBranch }
    var onMain: Bool { branch == "main" || branch == "master" }
    var hasChanges: Bool { !changed.isEmpty }
    var isClean: Bool { changed.isEmpty && untracked.isEmpty }
}

/// The ✦ executor for git tasks ("git_commit").
///
/// Trust model (locked with the user):
/// - The app only ever READS the repo on its own (status / diff / log / remotes).
/// - `commit` and `push` run ONLY when the human clicks the matching button —
///   never chained, never automatic. One click = one git action.
/// - Commits and pushes NEVER touch main/master: all work happens on the
///   "bro-bot" branch (the UI makes the switch its own explicit step; any
///   other branch gets a refusal + the manual command).
/// - Every git command runs with fixed argument arrays — no shell, no string
///   interpolation — inside the folder the user explicitly picked.
/// - No upstream set? The exact `git push --set-upstream` command is shown
///   for the human to copy — never auto-run.
enum GitExecutor {

    static let workBranch = "bro-bot"

    // MARK: - Command plumbing

    private static func gitPath() -> String? {
        for candidate in ["/usr/bin/git", "/usr/local/bin/git", "/opt/homebrew/bin/git"]
        where FileManager.default.isExecutableFile(atPath: candidate) {
            return candidate
        }
        return nil
    }

    private struct GitResult {
        let status: Int32
        let out: String
        let err: String
    }

    /// Runs one git command (fixed arguments, no shell) inside `dir`.
    /// Never throws — callers decide what a failure means for them.
    private static func tryGit(_ args: [String], in dir: URL) -> GitResult {
        guard let path = gitPath() else {
            return GitResult(status: -1, out: "",
                             err: "git isn't installed. Run `xcode-select --install` in Terminal, then try again.")
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        proc.currentDirectoryURL = dir
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        // git must never sit waiting on a terminal prompt it can never get.
        proc.standardInput = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return GitResult(status: -1, out: "", err: "couldn't launch git: \(error.localizedDescription)")
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return GitResult(status: proc.terminationStatus,
                         out: String(data: outData, encoding: .utf8) ?? "",
                         err: String(data: errData, encoding: .utf8) ?? "")
    }

    /// Like tryGit, but a non-zero exit throws with the RAW stderr — the UI
    /// shows it verbatim (origin missing, auth denied, conflicts, …).
    @discardableResult
    private static func git(_ args: [String], in dir: URL) throws -> String {
        let r = tryGit(args, in: dir)
        guard r.status == 0 else {
            let detail = r.err.trimmingCharacters(in: .whitespacesAndNewlines)
            throw GitError(message: detail.isEmpty
                ? "git \(args.first ?? "") failed (exit \(r.status))."
                : detail)
        }
        return r.out
    }

    // MARK: - Recon (read-only)

    static func recon(in repo: URL) throws -> GitRecon {
        let probe = tryGit(["rev-parse", "--is-inside-work-tree"], in: repo)
        guard probe.status == 0,
              probe.out.trimmingCharacters(in: .whitespacesAndNewlines) == "true" else {
            throw GitError(message: "\"\(repo.lastPathComponent)\" isn't a git repository — pick the folder that contains .git.")
        }

        // branch --show-current also works on an unborn branch (fresh repo)
        let branch = try git(["branch", "--show-current"], in: repo)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let remote = tryGit(["remote", "get-url", "origin"], in: repo)

        let statusOut = try git(["status", "--porcelain"], in: repo)
        var changed: [String] = []
        var untracked: [String] = []
        var conflicts: [String] = []
        for line in statusOut.split(separator: "\n") {
            let l = String(line)
            guard l.count >= 3 else { continue }
            let code = String(l.prefix(2))
            let path = String(l.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            guard !path.isEmpty else { continue }
            if code == "??" {
                untracked.append(path)
            } else if code == "UU" || code == "AA" || code == "DD" {
                conflicts.append(path)
            } else {
                changed.append(path)
            }
        }

        // staged + unstaged vs HEAD; fails on an unborn branch — fine, empty diff
        let diffResult = tryGit(["diff", "HEAD"], in: repo)
        var diff = diffResult.status == 0 ? diffResult.out : ""
        if diff.count > 15_000 {
            diff = String(diff.prefix(15_000)) + "\n[diff truncated]"
        }

        let logResult = tryGit(["log", "--oneline", "-5"], in: repo)
        let subjects: [String] = logResult.status == 0
            ? Array(logResult.out.split(separator: "\n").prefix(5).map { line -> String in
                let parts = line.split(separator: " ", maxSplits: 1) // strip the short hash
                return parts.count > 1 ? String(parts[1]) : String(line)
            })
            : []

        let upstream = tryGit(["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], in: repo)

        return GitRecon(branch: branch,
                        hasOrigin: remote.status == 0,
                        originURL: remote.status == 0
                            ? remote.out.trimmingCharacters(in: .whitespacesAndNewlines)
                            : nil,
                        changed: changed,
                        untracked: untracked,
                        conflicts: conflicts,
                        diff: diff,
                        recentSubjects: subjects,
                        hasUpstream: upstream.status == 0)
    }

    // MARK: - Actions (each runs ONLY on an explicit button click)

    /// Creates "bro-bot" from the current branch when it doesn't exist yet,
    /// otherwise switches to it. Uncommitted changes carry over (normal git).
    static func switchToWorkBranch(in repo: URL) throws {
        let exists = tryGit(["rev-parse", "--verify", "--quiet", workBranch], in: repo).status == 0
        if exists {
            try git(["checkout", workBranch], in: repo)
        } else {
            try git(["checkout", "-b", workBranch], in: repo)
        }
    }

    /// Commits on the CURRENT branch — the UI guarantees it is bro-bot.
    /// Tracked changes only (`commit -am`) unless `includeUntracked`
    /// (then `git add -A` first — the checkbox is always user-ticked).
    static func commit(in repo: URL, message: String, includeUntracked: Bool) throws {
        if includeUntracked {
            try git(["add", "-A"], in: repo)
            try git(["commit", "-m", message], in: repo)
        } else {
            try git(["commit", "-am", message], in: repo)
        }
    }

    /// True when the current branch tracks a remote branch.
    static func hasUpstream(in repo: URL) -> Bool {
        tryGit(["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], in: repo).status == 0
    }

    /// `git push` — ONLY ever called from an explicit button click.
    /// First push on a fresh branch (no upstream yet) sets the upstream in
    /// the same click — one human click, one git action (user decision:
    /// running set-upstream via the push button beats copy-pasting into
    /// Terminal; it only ever creates origin/bro-bot).
    static func push(in repo: URL) throws {
        if hasUpstream(in: repo) {
            try git(["push"], in: repo)
        } else {
            let branch = try git(["branch", "--show-current"], in: repo)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            try git(["push", "--set-upstream", "origin", branch], in: repo)
        }
    }
}
