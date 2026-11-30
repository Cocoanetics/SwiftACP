/// Resolves a skill folder from caller-supplied context.
///
/// `cwd`, `repoRoot`, `home`, and `environment` are the whole context. Nothing is read from
/// the process environment, a password database, git, or the filesystem.
///
/// Identifiers match exactly, in lower case. The only declared alias is `grok-build` for
/// `grok`; it is not a second provider. Any other string, including a different case or an
/// `AgentRegistry` name this type does not list, throws `ResolutionError.unsupportedAgent`
/// before the scope is checked. A known provider whose own scope list does not contain the
/// requested scope throws `ResolutionError.unsupportedAgentScope`. Both errors keep the
/// strings the caller passed.
///
/// `supportedScopes` is the global order `repo`, `user`, `cwd`. Each provider's
/// `supportedScopes` is its own ordered subset (Codex is `repo`, `cwd`, `user`; `grok` and
/// `antigravity` are `repo`, `user`).
///
/// `supportedAgents` is the library list, in declaration order: the original skillflag ten,
/// then `grok` and `antigravity`. `skillflagAgents` is only that ten. The acpx installer
/// still installs for those ten until #352.
///
/// `resolve` returns a lexical POSIX path. It may stay relative. Empty and relative
/// environment values are kept. Nothing is absolutized, tilde-expanded, or resolved
/// through symlinks.
public enum SkillFolderResolver {
    /// A canonical provider, the aliases it accepts, and the scopes it accepts, in its order.
    ///
    /// `isSkillflagCompatible` is true for the original installer ten and false for `grok`
    /// and `antigravity`. The library resolves both; the installer does not gain them until #352.
    public struct Agent: Equatable, Sendable {
        public let identifier: String
        public let aliases: [String]
        public let supportedScopes: [String]
        public let isSkillflagCompatible: Bool
    }

    /// Resolution failures preserve the identifier and scope supplied by the caller.
    public enum ResolutionError: Error, Equatable, Sendable {
        /// Not a canonical provider and not a declared alias.
        case unsupportedAgent(String)
        /// The provider does not list this scope. `agent` may be a declared alias.
        case unsupportedAgentScope(agent: String, scope: String)
    }

    /// Canonical providers in declaration order. Aliases do not add entries to this list.
    public static let supportedAgents: [Agent] = [
        Agent(identifier: "codex", aliases: [], supportedScopes: ["repo", "cwd", "user"], isSkillflagCompatible: true),
        Agent(identifier: "claude", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "portable", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "vscode", aliases: [], supportedScopes: ["repo"], isSkillflagCompatible: true),
        Agent(identifier: "copilot", aliases: [], supportedScopes: ["repo"], isSkillflagCompatible: true),
        Agent(identifier: "amp", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "goose", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "opencode", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "factory", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: true),
        Agent(identifier: "cursor", aliases: [], supportedScopes: ["repo"], isSkillflagCompatible: true),
        Agent(identifier: "grok", aliases: ["grok-build"], supportedScopes: ["repo", "user"],
              isSkillflagCompatible: false),
        Agent(identifier: "antigravity", aliases: [], supportedScopes: ["repo", "user"], isSkillflagCompatible: false)
    ]

    /// The original ten skillflag providers, in installer order.
    ///
    /// Derived from `isSkillflagCompatible`, so `grok` and `antigravity` are absent. The acpx
    /// installer keeps this list until #352.
    public static let skillflagAgents: [String] = supportedAgents
        .filter(\.isSkillflagCompatible).map(\.identifier)

    /// Global scope order: `repo`, then `user`, then `cwd`.
    ///
    /// A provider's own list can be shorter and ordered differently. Codex is
    /// `repo`, `cwd`, `user`.
    public static let supportedScopes = ["repo", "user", "cwd"]

    /// Returns the provider's scopes, accepting canonical identifiers and declared aliases.
    public static func supportedScopes(for agent: String) throws -> [String] {
        try provider(for: agent).supportedScopes
    }

    /// Returns a lexical POSIX path, which may remain relative.
    ///
    /// `repo` uses `repoRoot`; Codex's `cwd` scope uses `cwd`. For `user`, supplied `HOME`
    /// overrides `home`. `CODEX_HOME`, `CLAUDE_CONFIG_DIR`, and `XDG_CONFIG_HOME` override
    /// the corresponding user folders, including empty or relative values. Grok and
    /// Antigravity use the effective home directly and ignore XDG configuration.
    /// No input is absolutized, tilde-expanded, or resolved through symlinks.
    ///
    /// - Throws: `ResolutionError`, validating the agent before its scope.
    public static func resolve(
        agent: String,
        scope: String,
        cwd: String,
        repoRoot: String,
        home: String,
        environment: [String: String]
    ) throws -> String {
        let provider = try provider(for: agent)
        guard provider.supportedScopes.contains(scope) else {
            throw ResolutionError.unsupportedAgentScope(agent: agent, scope: scope)
        }
        if scope == "user" {
            let home = environment["HOME"] ?? home
            let configRoot = environment["XDG_CONFIG_HOME"] ?? PortablePOSIXPath.joined(home, ".config")
            switch provider.identifier {
            case "codex":
                return PortablePOSIXPath.joined(
                    environment["CODEX_HOME"] ?? PortablePOSIXPath.joined(home, ".codex"), "skills")
            case "claude":
                return PortablePOSIXPath.joined(
                    environment["CLAUDE_CONFIG_DIR"] ?? PortablePOSIXPath.joined(home, ".claude"), "skills")
            case "portable", "amp", "goose": return PortablePOSIXPath.joined(configRoot, "agents/skills")
            case "opencode": return PortablePOSIXPath.joined(configRoot, "opencode/skill")
            case "factory": return PortablePOSIXPath.joined(home, ".factory/skills")
            case "grok": return PortablePOSIXPath.joined(home, ".grok/skills")
            case "antigravity": return PortablePOSIXPath.joined(home, ".agents/skills")
            default: throw ResolutionError.unsupportedAgentScope(agent: agent, scope: scope)
            }
        }
        let base = scope == "cwd" ? cwd : repoRoot
        switch provider.identifier {
        case "codex": return PortablePOSIXPath.joined(base, ".codex/skills")
        case "claude": return PortablePOSIXPath.joined(base, ".claude/skills")
        case "portable", "amp", "goose", "antigravity": return PortablePOSIXPath.joined(base, ".agents/skills")
        case "vscode", "copilot": return PortablePOSIXPath.joined(base, ".github/skills")
        case "opencode": return PortablePOSIXPath.joined(base, ".opencode/skill")
        case "factory": return PortablePOSIXPath.joined(base, ".factory/skills")
        case "cursor": return PortablePOSIXPath.joined(base, ".cursor/skills")
        case "grok": return PortablePOSIXPath.joined(base, ".grok/skills")
        default: throw ResolutionError.unsupportedAgent(agent)
        }
    }

    private static func provider(for identifier: String) throws -> Agent {
        guard let provider = supportedAgents.first(where: {
            $0.identifier == identifier || $0.aliases.contains(identifier)
        }) else {
            throw ResolutionError.unsupportedAgent(identifier)
        }
        return provider
    }
}
