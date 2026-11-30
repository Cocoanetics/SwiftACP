@testable import SwiftACP
import Testing

/// Direct checks of the internal POSIX helper. The join and normalize vectors are the ones
/// `SkillflagTests.pathsJoinAsNodeJoinsThem` and `pathsNormalizeAsNodeNormalizesThem` already run
/// through `NodePath`, including the all-empty `.`, a relative `..`, trailing slashes, and
/// `join("a", "/b") == "a/b"`. Tilde and backslash stay literal characters. No filesystem.
struct PortablePOSIXPathTests {
    @Test(arguments: [
        (["", ".claude/skills"], ".claude/skills"), (["/a/", "b"], "/a/b"),
        (["..", ".claude/skills"], "../.claude/skills"),
        (["a/../..", "b"], "../b"), (["", ""], "."), (["/x/", "skills/"], "/x/skills/"), (["/", "..", "a"], "/a"),
        (["./a", "./b/."], "a/b"), (["a", "/b"], "a/b")
    ])
    func pathsJoinAsNodeJoinsThem(_ parts: [String], _ joined: String) {
        let result = parts.count == 3
            ? PortablePOSIXPath.joined(parts[0], parts[1], parts[2]) : PortablePOSIXPath.joined(parts[0], parts[1])
        #expect(result == joined)
    }

    @Test(arguments: [("/..", "/"), ("./", "./"), ("a/./b/../../..", ".."), ("//a//b/", "/a/b/"), (".", ".")])
    func pathsNormalizeAsNodeNormalizesThem(_ path: String, _ normalized: String) {
        #expect(PortablePOSIXPath.normalize(path) == normalized)
    }

    /// An empty path, and a join of only empty parts, is `.`.
    @Test func emptyNormalizeIsDot() {
        #expect(PortablePOSIXPath.normalize("") == ".")
        #expect(PortablePOSIXPath.joined() == ".")
        #expect(PortablePOSIXPath.joined("", "") == ".")
        #expect(PortablePOSIXPath.joined("", "", "") == ".")
    }

    /// `~` is not a home directory, and `\` is not a separator.
    @Test func tildeAndBackslashStayLiteral() {
        #expect(PortablePOSIXPath.normalize("~") == "~")
        #expect(PortablePOSIXPath.normalize("~/skills") == "~/skills")
        #expect(PortablePOSIXPath.normalize("~/.claude/skills") == "~/.claude/skills")
        #expect(PortablePOSIXPath.normalize("/tmp/~/x") == "/tmp/~/x")
        #expect(PortablePOSIXPath.joined("~", "skills") == "~/skills")
        #expect(PortablePOSIXPath.normalize("a\\b") == "a\\b")
        #expect(PortablePOSIXPath.normalize("a\\b/c") == "a\\b/c")
        #expect(PortablePOSIXPath.normalize("a\\b/../c") == "c")
        #expect(PortablePOSIXPath.joined("a\\b", "c") == "a\\b/c")
        #expect(PortablePOSIXPath.joined("~\\dir", "x") == "~\\dir/x")
    }
}
