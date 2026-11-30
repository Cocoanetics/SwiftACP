/// Resolves skill folders from explicit context without discovering or accessing the filesystem.
/// Identifiers and scopes are matched exactly; only declared aliases are accepted.
public enum SkillFolderResolver {
    /// A canonical provider and its accepted aliases and ordered scopes.
    public struct Agent: Equatable, Sendable {
        public let identifier: String
        public let aliases: [String]
        public let supportedScopes: [String]
        public let isSkillflagCompatible: Bool
    }

    /// Resolution failures preserve the identifier and scope supplied by the caller.
    public enum ResolutionError: Error, Equatable, Sendable {
        case unsupportedAgent(String)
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
    public static let skillflagAgents: [String] = supportedAgents
        .filter(\.isSkillflagCompatible).map(\.identifier)

    /// All scope identifiers in global order; each provider supports its own ordered subset.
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
