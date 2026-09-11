//
//  BuildIdentity.swift
//  Hal Universal
//
//  Ported from Hal 4 (its LEGO block 120) on 2026-09-11. Same reader, same rules, same
//  stamping script. Nothing here was invented for this app.
//

import Foundation

// ==== LEGO START: 71 Build Identity (which commit this binary actually came from) ====

/// WHERE THIS BUILD CAME FROM.
///
/// **Why this exists (2026-09-11).** Hal Universal reported "version 1.0, build 1" and had
/// reported exactly that since the first build, so no machine could say which build it was
/// running. That became load-bearing the moment we began comparing this app against Hal 4:
/// the Mac turned out to be running a binary older than the source on disk, and the only
/// reason anyone noticed was that one command happened to answer in an obsolete format. A
/// comparison against a binary you cannot identify cannot be read in either direction, so
/// this is a precondition of that comparison rather than a convenience.
///
/// **Two different questions, kept apart on purpose.** `releaseVersion` and `buildNumber`
/// are the App Store's numbers: what a customer would quote in a review. `commit`, `branch`
/// and `builtAt` are the development-cycle facts, written in by
/// `scripts/stamp_build_identity.sh` at build time. The script leaves the store's numbers
/// alone deliberately, because conflating them would make them unreadable as store numbers.
///
/// **Mark's framing, carried over from Hal 4:** this belongs in About, visible to a user,
/// because knowing precisely which version of a thing is speaking to you is the same
/// promise the rest of the app makes. It is transparency, not only an instrument.
///
/// **An unstamped build says so.** Every accessor here can report "not recorded" and the
/// sentence renders it. A build that cannot name its origin must say that out loud;
/// omitting the line would let a mystery build read as a known one.
///
/// **One owner.** About used to read the bundle itself through two private properties.
/// Those are gone: the antenna needs the same facts, and two readers of one truth is the
/// duplication this project keeps paying for.
enum BuildIdentity {

    // MARK: - The App Store's numbers

    /// `CFBundleShortVersionString` — the release number, e.g. "1.0".
    static var releaseVersion: String {
        string(for: "CFBundleShortVersionString") ?? "unknown"
    }

    /// `CFBundleVersion` — the build number the store counts, e.g. "1".
    static var buildNumber: String {
        string(for: "CFBundleVersion") ?? "unknown"
    }

    // MARK: - The development-cycle facts

    /// The short commit hash, with " +uncommitted" appended when the working tree had
    /// changes at build time. That suffix is the important half: a hash on a dirty tree
    /// names a commit the binary does NOT match, which is the one case where a hash
    /// actively misleads.
    static var commit: String? { string(for: "HalGitCommit") }

    /// The branch the build came off.
    static var branch: String? { string(for: "HalGitBranch") }

    /// When the build was produced, local time, e.g. "2026-09-11 12:21:02 EDT".
    static var builtAt: String? { string(for: "HalBuiltAt") }

    /// True when the binary does not match the commit it names.
    static var hasUncommittedChanges: Bool {
        commit?.contains("+uncommitted") ?? false
    }

    /// True when the build could not determine whether the tree was clean. Distinct from
    /// `hasUncommittedChanges` on purpose: Hal 4's first stamping script collapsed "I could
    /// not tell" into "dirty" and reported a clean tree as modified. An unanswered question
    /// must not be able to pass itself off as an answer.
    static var treeStateUnknown: Bool {
        commit?.contains("+unknown-tree-state") ?? false
    }

    /// True when this build carries a real origin. False when it was built outside a git
    /// checkout, or by something that skipped the stamping phase.
    static var isStamped: Bool {
        guard let c = commit else { return false }
        return !c.hasPrefix("unknown")
    }

    // MARK: - For people

    /// "1.0 (1)" — the store's answer, unchanged from what About showed before.
    static var storeLine: String {
        "\(releaseVersion) (\(buildNumber))"
    }

    /// "efaec8c on main, built 2026-09-11 12:21:02 EDT", or a plain statement that the
    /// build does not know. Never nil, because "we don't know" is itself the answer.
    static var provenanceLine: String {
        guard let c = commit else { return "Build origin not recorded" }
        var line = c
        if let b = branch, b != "unknown", !b.isEmpty { line += " on \(b)" }
        if let t = builtAt, !t.isEmpty { line += ", built \(t)" }
        return line
    }

    /// One sentence, for a chat answer or a log line.
    static var sentence: String {
        "Version \(storeLine). \(provenanceLine)."
    }

    // MARK: - Reading

    /// Empty strings are treated as absent. A key present but blank is a stamping failure,
    /// and reporting it as a value would make that failure invisible.
    private static func string(for key: String) -> String? {
        guard let v = Bundle.main.infoDictionary?[key] as? String else { return nil }
        let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// ==== LEGO END: 71 Build Identity (which commit this binary actually came from) ====
