import SwiftACP
import Testing

/// One allowed folder, with the path the public resolver must return for the default roots:
/// cwd `/explicit-cwd`, repoRoot `/explicit-repo`, fallback home `/explicit-home`, empty environment.
private struct SkillFolder {
    let agent: String
    let scope: String
    let path: String
}

/// Public `SkillFolderResolver` coverage. Inputs are synthetic strings and dictionaries:
/// no filesystem, process, or machine environment.
struct SkillFolderResolverTests {
    private static let folders = [
        SkillFolder(agent: "codex", scope: "repo", path: "/explicit-repo/.codex/skills"),
        SkillFolder(agent: "codex", scope: "cwd", path: "/explicit-cwd/.codex/skills"),
        SkillFolder(agent: "codex", scope: "user", path: "/explicit-home/.codex/skills"),
        SkillFolder(agent: "claude", scope: "repo", path: "/explicit-repo/.claude/skills"),
        SkillFolder(agent: "claude", scope: "user", path: "/explicit-home/.claude/skills"),
        SkillFolder(agent: "portable", scope: "repo", path: "/explicit-repo/.agents/skills"),
        SkillFolder(agent: "portable", scope: "user", path: "/explicit-home/.config/agents/skills"),
        SkillFolder(agent: "vscode", scope: "repo", path: "/explicit-repo/.github/skills"),
        SkillFolder(agent: "copilot", scope: "repo", path: "/explicit-repo/.github/skills"),
        SkillFolder(agent: "amp", scope: "repo", path: "/explicit-repo/.agents/skills"),
        SkillFolder(agent: "amp", scope: "user", path: "/explicit-home/.config/agents/skills"),
        SkillFolder(agent: "goose", scope: "repo", path: "/explicit-repo/.agents/skills"),
        SkillFolder(agent: "goose", scope: "user", path: "/explicit-home/.config/agents/skills"),
        SkillFolder(agent: "opencode", scope: "repo", path: "/explicit-repo/.opencode/skill"),
        SkillFolder(agent: "opencode", scope: "user", path: "/explicit-home/.config/opencode/skill"),
        SkillFolder(agent: "factory", scope: "repo", path: "/explicit-repo/.factory/skills"),
        SkillFolder(agent: "factory", scope: "user", path: "/explicit-home/.factory/skills"),
        SkillFolder(agent: "cursor", scope: "repo", path: "/explicit-repo/.cursor/skills"),
        SkillFolder(agent: "grok", scope: "repo", path: "/explicit-repo/.grok/skills"),
        SkillFolder(agent: "grok", scope: "user", path: "/explicit-home/.grok/skills"),
        SkillFolder(agent: "grok-build", scope: "repo", path: "/explicit-repo/.grok/skills"),
        SkillFolder(agent: "grok-build", scope: "user", path: "/explicit-home/.grok/skills"),
        SkillFolder(agent: "antigravity", scope: "repo", path: "/explicit-repo/.agents/skills"),
        SkillFolder(agent: "antigravity", scope: "user", path: "/explicit-home/.agents/skills")
    ]

    private static func resolve(
        _ agent: String,
        _ scope: String,
        environment: [String: String] = [:],
        cwd: String = "/explicit-cwd",
        repoRoot: String = "/explicit-repo",
        home: String = "/explicit-home"
    ) throws -> String {
        try SkillFolderResolver.resolve(
            agent: agent, scope: scope, cwd: cwd, repoRoot: repoRoot, home: home, environment: environment)
    }

    /// Canonical providers, aliases, scope lists, and the skillflag flag, in declaration order.
    /// Global scopes stay `repo`, `user`, `cwd`. Codex's own list stays `repo`, `cwd`, `user`.
    @Test func metadataKeepsDeclarationOrder() {
        let agents = SkillFolderResolver.supportedAgents
        #expect(agents.map(\.identifier) == [
            "codex", "claude", "portable", "vscode", "copilot", "amp", "goose", "opencode", "factory", "cursor",
            "grok", "antigravity"
        ])
        #expect(agents.map(\.aliases) == Array(repeating: [String](), count: 10) + [["grok-build"], []])
        #expect(agents.map(\.isSkillflagCompatible) == Array(repeating: true, count: 10) + [false, false])
        #expect(agents.map(\.supportedScopes) == [
            ["repo", "cwd", "user"],
            ["repo", "user"], ["repo", "user"], ["repo"], ["repo"],
            ["repo", "user"], ["repo", "user"], ["repo", "user"], ["repo", "user"], ["repo"],
            ["repo", "user"], ["repo", "user"]
        ])
        #expect(SkillFolderResolver.supportedScopes == ["repo", "user", "cwd"])
        #expect(agents[0].supportedScopes != SkillFolderResolver.supportedScopes)
    }

    /// The original ten installer providers, derived from the compatibility flag, aliases excluded.
    @Test func skillflagAgentsAreTheOriginalTen() {
        #expect(SkillFolderResolver.skillflagAgents == [
            "codex", "claude", "portable", "vscode", "copilot", "amp", "goose", "opencode", "factory", "cursor"
        ])
        let derived = SkillFolderResolver.supportedAgents.filter(\.isSkillflagCompatible).map(\.identifier)
        #expect(SkillFolderResolver.skillflagAgents == derived)
        #expect(derived.contains("grok") == false)
        #expect(derived.contains("antigravity") == false)
        #expect(derived.contains("grok-build") == false)
    }

    /// `supportedScopes(for:)` returns that provider's ordered list, including the grok alias.
    @Test func eachProviderReportsItsOwnScopeOrder() throws {
        for agent in SkillFolderResolver.supportedAgents {
            #expect(try SkillFolderResolver.supportedScopes(for: agent.identifier) == agent.supportedScopes)
            for alias in agent.aliases {
                #expect(try SkillFolderResolver.supportedScopes(for: alias) == agent.supportedScopes)
            }
        }
        #expect(try SkillFolderResolver.supportedScopes(for: "grok-build") == ["repo", "user"])
    }

    /// Every allowed scope of every provider, with repoRoot kept distinct from cwd.
    @Test func everyAllowedScopeResolvesToThatAgentsFolder() throws {
        let covered = SkillFolderResolver.supportedAgents.flatMap { agent in
            ([agent.identifier] + agent.aliases).flatMap { name in
                agent.supportedScopes.map { "\(name)/\($0)" }
            }
        }
        #expect(Set(Self.folders.map { "\($0.agent)/\($0.scope)" }) == Set(covered))
        for folder in Self.folders {
            #expect(try Self.resolve(folder.agent, folder.scope) == folder.path)
        }
    }

    /// Scopes a provider does not list, including the installer's `global`, throw the typed scope error.
    /// The associated values keep the agent and scope strings the caller passed.
    @Test func aDisallowedScopeThrowsTheTypedScopeError() throws {
        for agent in SkillFolderResolver.supportedAgents {
            for name in [agent.identifier] + agent.aliases {
                let allowed = try SkillFolderResolver.supportedScopes(for: name)
                for scope in ["repo", "user", "cwd", "global"] where !allowed.contains(scope) {
                    #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgentScope(
                        agent: name, scope: scope
                    )) {
                        try Self.resolve(name, scope)
                    }
                }
            }
        }
    }

    /// Scope text is exact: case and surrounding whitespace are not the canonical scopes.
    @Test func scopeTextIsMatchedExactly() {
        for scope in [" repo", "repo ", "REPO", "Repo", "user ", "CWD", "cwd ", ""] {
            #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgentScope(agent: "codex", scope: scope)) {
                try Self.resolve("codex", scope)
            }
        }
    }

    /// `repo` reads `repoRoot`. `cwd` reads `cwd`. A user override stays on the user scope.
    @Test func repoScopeUsesTheExplicitRepoRoot() throws {
        let environment = ["CLAUDE_CONFIG_DIR": "/claude-cfg", "HOME": "/from-env", "CODEX_HOME": "/codex"]
        #expect(try Self.resolve(
            "claude", "repo", environment: environment, cwd: "/work", repoRoot: "/repo-top", home: "/fallback"
        ) == "/repo-top/.claude/skills")
        #expect(try Self.resolve("codex", "cwd", environment: environment, cwd: "/work", repoRoot: "/repo-top")
            == "/work/.codex/skills")
        #expect(try Self.resolve("vscode", "repo", cwd: "/work", repoRoot: "/repo-top") == "/repo-top/.github/skills")
        #expect(try Self.resolve("goose", "repo", cwd: "/work", repoRoot: "rel/repo") == "rel/repo/.agents/skills")
        #expect(try Self.resolve("codex", "repo", cwd: "/work", repoRoot: "") == ".codex/skills")
        #expect(try Self.resolve("codex", "cwd", cwd: "..", repoRoot: "/repo-top") == "../.codex/skills")
    }

    /// Installer rows from `SkillflagTests.eachAgentKeepsItsSkillsWhereSkillflagSays`.
    /// `repo` there is the working directory when git cannot answer, so these rows pass that
    /// directory as `repoRoot`. Claude's user rows are the ones an absent `CLAUDE_CONFIG_DIR` keeps.
    @Test func installerParityRowsStayOnTheSamePaths() throws {
        let cwd = "/synthetic-cwd"
        let home = "/synthetic-home"
        #expect(try Self.resolve("codex", "cwd", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.codex/skills")
        #expect(try Self.resolve("codex", "user", cwd: cwd, repoRoot: cwd, home: home) == "\(home)/.codex/skills")
        #expect(try Self.resolve(
            "codex", "user", environment: ["CODEX_HOME": "/codex/"], cwd: cwd, repoRoot: cwd, home: home
        ) == "/codex/skills")
        #expect(try Self.resolve(
            "codex", "user", environment: ["CODEX_HOME": ""], cwd: cwd, repoRoot: cwd, home: home
        ) == "skills")
        #expect(try Self.resolve("claude", "user", cwd: cwd, repoRoot: cwd, home: home) == "\(home)/.claude/skills")
        #expect(try Self.resolve(
            "claude", "user", environment: ["HOME": ""], cwd: cwd, repoRoot: cwd, home: home
        ) == ".claude/skills")
        #expect(try Self.resolve(
            "claude", "user", environment: ["HOME": ".."], cwd: cwd, repoRoot: cwd, home: home
        ) == "../.claude/skills")
        #expect(try Self.resolve("portable", "user", cwd: cwd, repoRoot: cwd, home: home)
            == "\(home)/.config/agents/skills")
        #expect(try Self.resolve(
            "amp", "user", environment: ["XDG_CONFIG_HOME": "rel/x"], cwd: cwd, repoRoot: cwd, home: home
        ) == "rel/x/agents/skills")
        #expect(try Self.resolve(
            "opencode", "user", environment: ["XDG_CONFIG_HOME": "../a/y/../z"], cwd: cwd, repoRoot: cwd, home: home
        ) == "../a/z/opencode/skill")
        #expect(try Self.resolve("factory", "user", cwd: cwd, repoRoot: cwd, home: home) == "\(home)/.factory/skills")
        #expect(try Self.resolve("vscode", "repo", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.github/skills")
        #expect(try Self.resolve("copilot", "repo", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.github/skills")
        #expect(try Self.resolve("opencode", "repo", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.opencode/skill")
        #expect(try Self.resolve("factory", "repo", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.factory/skills")
        #expect(try Self.resolve("cursor", "repo", cwd: cwd, repoRoot: cwd, home: home) == "\(cwd)/.cursor/skills")
    }

    /// Absent `HOME` uses the explicit fallback, including a relative one. Other keys do not invent a home.
    @Test func absentHomeUsesTheExplicitFallback() throws {
        #expect(try Self.resolve("claude", "user", environment: [:], home: "/fallback") == "/fallback/.claude/skills")
        #expect(try Self.resolve("codex", "user", environment: ["PATH": "/bin"], home: "rel/home")
            == "rel/home/.codex/skills")
        #expect(try Self.resolve(
            "portable", "user", environment: ["USER": "synthetic", "TMPDIR": "/tmp"], home: "/fallback"
        ) == "/fallback/.config/agents/skills")
    }

    /// A present `HOME` wins over the fallback, including when it is empty or relative.
    @Test func emptyOrRelativeHomeWinsOverTheFallback() throws {
        #expect(try Self.resolve("claude", "user", environment: ["HOME": ""], home: "/fallback") == ".claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["HOME": ".."], home: "/fallback")
            == "../.claude/skills")
        #expect(try Self.resolve("portable", "user", environment: ["HOME": "rel"], home: "/fallback")
            == "rel/.config/agents/skills")
        #expect(try Self.resolve("factory", "user", environment: ["HOME": ""], home: "/fallback") == ".factory/skills")
        #expect(try Self.resolve("grok", "user", environment: ["HOME": "rel/g"], home: "/fallback")
            == "rel/g/.grok/skills")
    }

    /// `CODEX_HOME` absent, absolute, empty, and relative. An empty value stays on `skills`.
    @Test func codexHomeCoversAbsentAbsoluteEmptyAndRelative() throws {
        #expect(try Self.resolve("codex", "user", home: "/explicit-home") == "/explicit-home/.codex/skills")
        #expect(try Self.resolve("codex", "user", environment: ["CODEX_HOME": "/codex/"]) == "/codex/skills")
        #expect(try Self.resolve("codex", "user", environment: ["CODEX_HOME": ""]) == "skills")
        #expect(try Self.resolve("codex", "user", environment: ["CODEX_HOME": "rel/codex"]) == "rel/codex/skills")
        #expect(try Self.resolve("codex", "user", environment: ["CODEX_HOME": "../cx"]) == "../cx/skills")
    }

    /// `XDG_CONFIG_HOME` absent, absolute, empty, and relative, for the providers that read it.
    @Test func xdgConfigHomeCoversAbsentAbsoluteEmptyAndRelative() throws {
        #expect(try Self.resolve("portable", "user", home: "/explicit-home") == "/explicit-home/.config/agents/skills")
        #expect(try Self.resolve("amp", "user", environment: ["XDG_CONFIG_HOME": "/xdg"]) == "/xdg/agents/skills")
        #expect(try Self.resolve("goose", "user", environment: ["XDG_CONFIG_HOME": ""]) == "agents/skills")
        #expect(try Self.resolve("amp", "user", environment: ["XDG_CONFIG_HOME": "rel/x"]) == "rel/x/agents/skills")
        #expect(try Self.resolve("opencode", "user", environment: ["XDG_CONFIG_HOME": "../a/y/../z"])
            == "../a/z/opencode/skill")
        #expect(try Self.resolve("opencode", "user", environment: ["XDG_CONFIG_HOME": "/xdg/"])
            == "/xdg/opencode/skill")
    }

    /// Absent `CLAUDE_CONFIG_DIR` keeps the installer user rows. A set value replaces `~/.claude`,
    /// including an empty or relative directory. The repo scope stays on `repoRoot`.
    @Test func claudeConfigDirOverridesTheUserFolderOnly() throws {
        #expect(try Self.resolve("claude", "user", home: "/explicit-home") == "/explicit-home/.claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["HOME": ""], home: "/fallback") == ".claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["HOME": ".."], home: "/fallback")
            == "../.claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["CLAUDE_CONFIG_DIR": "/claude"]) == "/claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["CLAUDE_CONFIG_DIR": ""]) == "skills")
        #expect(try Self.resolve("claude", "user", environment: ["CLAUDE_CONFIG_DIR": "rel/claude"])
            == "rel/claude/skills")
        #expect(try Self.resolve("claude", "user", environment: ["CLAUDE_CONFIG_DIR": "../cfg/"]) == "../cfg/skills")
        #expect(try Self.resolve(
            "claude", "repo", environment: ["CLAUDE_CONFIG_DIR": "/claude"], repoRoot: "/repo-top"
        ) == "/repo-top/.claude/skills")
    }

    /// Each override applies to its own provider. The others keep the folder they already had.
    @Test func overridesApplyOnlyToTheirProvider() throws {
        let noisy = [
            "HOME": "/from-env", "PATH": "/bin", "USER": "synthetic", "TMPDIR": "/tmp",
            "CODEX_HOME": "/codex", "XDG_CONFIG_HOME": "/xdg", "CLAUDE_CONFIG_DIR": "/claude-cfg"
        ]
        #expect(try Self.resolve("factory", "user", environment: noisy, home: "/fallback")
            == "/from-env/.factory/skills")
        #expect(try Self.resolve("codex", "user", environment: noisy, home: "/fallback") == "/codex/skills")
        #expect(try Self.resolve("claude", "user", environment: noisy, home: "/fallback") == "/claude-cfg/skills")
        #expect(try Self.resolve("portable", "user", environment: noisy, home: "/fallback") == "/xdg/agents/skills")
        #expect(try Self.resolve("goose", "user", environment: noisy, home: "/fallback") == "/xdg/agents/skills")
        #expect(try Self.resolve("opencode", "user", environment: noisy, home: "/fallback") == "/xdg/opencode/skill")
        #expect(try Self.resolve("amp", "user", environment: noisy, home: "/fallback") == "/xdg/agents/skills")
        let unrelated = ["PATH": "/bin", "CODEX_HOME": "/codex", "XDG_CONFIG_HOME": "/xdg"]
        #expect(try Self.resolve("claude", "user", environment: unrelated, home: "/fallback")
            == "/fallback/.claude/skills")
        #expect(try Self.resolve("claude", "repo", environment: noisy) == "/explicit-repo/.claude/skills")
        #expect(try Self.resolve("codex", "cwd", environment: noisy) == "/explicit-cwd/.codex/skills")
        #expect(try Self.resolve("codex", "repo", environment: noisy) == "/explicit-repo/.codex/skills")
    }

    /// `grok` and `grok-build` are one provider. The alias is not a second metadata entry, and it is
    /// outside the original skillflag list. User and repo folders ignore XDG and the other overrides.
    @Test func grokAndGrokBuildAreOneProvider() throws {
        let grok = try #require(SkillFolderResolver.supportedAgents.first { $0.identifier == "grok" })
        #expect(grok.aliases == ["grok-build"])
        #expect(grok.isSkillflagCompatible == false)
        #expect(grok.supportedScopes == ["repo", "user"])
        let named = SkillFolderResolver.supportedAgents.filter {
            $0.identifier == "grok" || $0.aliases.contains("grok-build")
        }
        #expect(named.count == 1)
        let repo = try Self.resolve("grok", "repo")
        let user = try Self.resolve("grok", "user")
        #expect(repo == (try Self.resolve("grok-build", "repo")))
        #expect(user == (try Self.resolve("grok-build", "user")))
        #expect(repo == "/explicit-repo/.grok/skills")
        #expect(try Self.resolve("grok", "user", environment: ["HOME": "/from-env"], home: "/fallback")
            == "/from-env/.grok/skills")
        #expect(try Self.resolve("grok-build", "user", environment: ["HOME": ""], home: "/fallback") == ".grok/skills")
        let noisy = ["XDG_CONFIG_HOME": "/xdg", "CODEX_HOME": "/codex", "CLAUDE_CONFIG_DIR": "/claude"]
        #expect(try Self.resolve("grok", "user", environment: noisy, home: "/fallback") == "/fallback/.grok/skills")
        #expect(try Self.resolve("grok-build", "repo", environment: noisy) == "/explicit-repo/.grok/skills")
        #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgentScope(agent: "grok-build", scope: "cwd")) {
            try Self.resolve("grok-build", "cwd")
        }
    }

    /// Antigravity's repo and user folders are `.agents/skills` under the explicit roots.
    /// `XDG_CONFIG_HOME` belongs to the portable providers, so an absolute value leaves these paths.
    @Test func antigravityUsesAgentRootsAndIgnoresXdg() throws {
        let agent = try #require(SkillFolderResolver.supportedAgents.first { $0.identifier == "antigravity" })
        #expect(agent.aliases.isEmpty)
        #expect(agent.isSkillflagCompatible == false)
        #expect(agent.supportedScopes == ["repo", "user"])
        #expect(SkillFolderResolver.skillflagAgents.contains("antigravity") == false)
        #expect(try Self.resolve("antigravity", "repo", cwd: "/work", repoRoot: "/repo") == "/repo/.agents/skills")
        let xdg = ["XDG_CONFIG_HOME": "/xdg", "CODEX_HOME": "/codex", "CLAUDE_CONFIG_DIR": "/claude"]
        #expect(try Self.resolve("antigravity", "user", environment: xdg, home: "/fallback")
            == "/fallback/.agents/skills")
        #expect(try Self.resolve(
            "antigravity", "user", environment: ["HOME": "rel", "XDG_CONFIG_HOME": "/xdg"], home: "/fallback"
        ) == "rel/.agents/skills")
        #expect(try Self.resolve("antigravity", "repo", environment: xdg, repoRoot: "/repo") == "/repo/.agents/skills")
        #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgentScope(agent: "antigravity", scope: "cwd")) {
            try Self.resolve("antigravity", "cwd")
        }
    }

    /// Unknown names, case and whitespace variants, and AgentRegistry providers and aliases that this
    /// resolver does not declare. The agent fails first, so a bad scope does not change the error.
    /// Nothing here falls through to the portable folder.
    @Test func unknownAndNoncanonicalNamesAreRejected() {
        let rejected = [
            "nope", "", " ", "codex ", " codex", "\tcodex", "CODEX", "Codex", "Claude",
            "grok ", "Grok", "GROK-BUILD", "Grok-Build", "grok_build", "grok build",
            "pi", "openclaw", "gemini", "devin", "droid", "fast-agent", "fx", "iflow",
            "junie", "kilocode", "kimi", "kiro", "mcode", "mux", "pool", "qoder", "qwen",
            "trae", "zeroclaw", "factory-droid", "factorydroid"
        ]
        for name in rejected {
            #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgent(name)) {
                try Self.resolve(name, "repo")
            }
            #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgent(name)) {
                try Self.resolve(name, "global")
            }
            #expect(throws: SkillFolderResolver.ResolutionError.unsupportedAgent(name)) {
                try SkillFolderResolver.supportedScopes(for: name)
            }
        }
    }
}
