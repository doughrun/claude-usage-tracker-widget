import Foundation

/// Strips ANSI escape sequences and normalizes line endings on TUI output
/// captured from a pseudo-terminal.
enum ANSI {
    private static let esc = "\u{1B}"
    private static let bel = "\u{07}"

    /// Cursor-right (CUF): ESC [ <N> C  — must be replaced with N spaces so the
    /// columns the TUI was leaving for previously-drawn glyphs aren't lost.
    /// Without this, `25%[1Cused` becomes `25%used` instead of `25% used`.
    private static let cursorRight = try! NSRegularExpression(
        pattern: esc + #"\[(\d*)C"#
    )

    /// CSI sequences: ESC [ ... letter (cursor moves, color codes, modes)
    private static let csi = try! NSRegularExpression(
        pattern: esc + #"\[[0-?]*[ -/]*[@-~]"#
    )

    /// OSC sequences: ESC ] ... BEL (window titles, hyperlinks)
    private static let osc = try! NSRegularExpression(
        pattern: esc + #"\][^"# + bel + #"]*"# + bel
    )

    /// Single-character ESC sequences and other C0/C1 controls we don't care about.
    private static let escSingle = try! NSRegularExpression(
        pattern: esc + #"[=>78cDEHM]"#
    )

    static func strip(_ input: String) -> String {
        // 1) Cursor-right → spaces, BEFORE the generic CSI pass (which would
        //    otherwise eat them).
        var out = expandCursorRight(input)
        // 2) Drop remaining CSI sequences.
        let range1 = NSRange(out.startIndex..., in: out)
        out = csi.stringByReplacingMatches(in: out, range: range1, withTemplate: "")
        // 3) Drop OSC.
        let range2 = NSRange(out.startIndex..., in: out)
        out = osc.stringByReplacingMatches(in: out, range: range2, withTemplate: "")
        // 4) Drop standalone ESC chars.
        let range3 = NSRange(out.startIndex..., in: out)
        out = escSingle.stringByReplacingMatches(in: out, range: range3, withTemplate: "")
        // 5) Normalize line endings.
        out = out.replacingOccurrences(of: "\r\n", with: "\n")
        out = out.replacingOccurrences(of: "\r", with: "\n")
        return out
    }

    private static func expandCursorRight(_ input: String) -> String {
        let nsInput = input as NSString
        let matches = cursorRight.matches(in: input, range: NSRange(location: 0, length: nsInput.length))
        guard !matches.isEmpty else { return input }

        var result = ""
        var lastEnd = 0
        for m in matches {
            let r = m.range
            // Append everything before this match.
            result += nsInput.substring(with: NSRange(location: lastEnd, length: r.location - lastEnd))
            // Determine N (default 1 when absent).
            let nRange = m.range(at: 1)
            let n: Int = {
                guard nRange.location != NSNotFound, nRange.length > 0,
                      let parsed = Int(nsInput.substring(with: nRange))
                else { return 1 }
                return max(1, parsed)
            }()
            result += String(repeating: " ", count: n)
            lastEnd = r.location + r.length
        }
        result += nsInput.substring(from: lastEnd)
        return result
    }
}
