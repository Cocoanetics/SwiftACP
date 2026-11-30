/// Node-compatible lexical POSIX paths, independent of the host platform and filesystem.
enum PortablePOSIXPath {
    /// Joins nonempty parts with `/` and normalizes them; an empty join is `.`.
    /// Absolute-looking later parts do not replace earlier parts.
    static func joined(_ parts: String...) -> String {
        let present = parts.filter { !$0.isEmpty }
        return present.isEmpty ? "." : normalize(present.joined(separator: "/"))
    }

    /// Removes empty and `.` components and collapses `..`, clipping at an absolute root.
    /// Relative leading `..` and trailing slashes survive. Tildes and backslashes are literal.
    static func normalize(_ path: String) -> String {
        guard !path.isEmpty else { return "." }
        // Separators are scalars: a combining mark after `/` must not hide it in a grapheme cluster.
        let scalars = path.unicodeScalars
        let isAbsolute = scalars.first == "/"
        let hasTrailingSeparator = scalars.last == "/"
        var parts: [String] = []
        for component in scalars.split(separator: "/") {
            let part = String(component)
            if part == "." { continue }
            if part != ".." {
                parts.append(part)
            } else if let last = parts.last, last != ".." {
                parts.removeLast()
            } else if !isAbsolute {
                parts.append(part)
            }
        }
        let body = parts.joined(separator: "/")
        if body.isEmpty { return isAbsolute ? "/" : (hasTrailingSeparator ? "./" : ".") }
        return (isAbsolute ? "/" : "") + body + (hasTrailingSeparator ? "/" : "")
    }
}
