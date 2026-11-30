import SwiftACP

/// Client-only caller of `SkillFolderResolver`.
///
/// Every input is passed through. This target does not read the process environment
/// or the filesystem, and it depends only on the SwiftACP product.
public enum SkillFolderResolverClient {
    /// Forwards the caller's context to `SkillFolderResolver.resolve`.
    public static func skillFolder(
        agent: String,
        scope: String,
        cwd: String,
        repoRoot: String,
        home: String,
        environment: [String: String]
    ) throws -> String {
        try SkillFolderResolver.resolve(
            agent: agent,
            scope: scope,
            cwd: cwd,
            repoRoot: repoRoot,
            home: home,
            environment: environment)
    }
}
