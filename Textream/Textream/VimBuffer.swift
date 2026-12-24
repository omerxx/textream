import Foundation

/// Motions use AppKit's UTF-16 offsets, but step by composed characters and
/// logical script lines, independent of font, window width and soft wrapping.
struct VimBuffer {
    let text: NSString

    struct Line {
        var start = 0
        var end = 0        // before the line break
        var next = 0       // after the line break
    }

    func line(_ pos: Int) -> Line {
        var result = Line()
        text.getLineStart(&result.start, end: &result.next, contentsEnd: &result.end,
                          for: NSRange(location: pos, length: 0))
        return result
    }

    // NSString reports CR and LF separately even when they form one line break.
    private func isCRLF(at pos: Int) -> Bool {
        pos >= 0 && pos + 1 < text.length && text.character(at: pos) == 13 && text.character(at: pos + 1) == 10
    }

    func previous(_ pos: Int) -> Int {
        guard pos > 0 else { return 0 }
        let start = text.rangeOfComposedCharacterSequence(at: pos - 1).location
        return isCRLF(at: start - 1) ? start - 1 : start
    }

    func next(_ pos: Int) -> Int {
        guard pos < text.length else { return text.length }
        if isCRLF(at: pos) { return pos + 2 }
        return NSMaxRange(text.rangeOfComposedCharacterSequence(at: pos))
    }

    func advance(_ pos: Int, by count: Int, until limit: Int) -> Int {
        var result = pos
        for _ in 0..<count {
            guard result < limit else { break }
            result = next(result)
        }
        return result
    }

    /// Normal mode sits on a character rather than after it. Empty lines
    /// (including a final empty line) have one possible cursor position.
    func cursor(_ pos: Int) -> Int {
        let offset = min(max(0, pos), text.length)
        let row = line(offset)
        if offset >= row.end { return row.end > row.start ? previous(row.end) : row.start }
        return text.rangeOfComposedCharacterSequence(at: offset).location
    }

    private enum Kind { case space, word, punctuation }

    private func kind(_ pos: Int, big: Bool = false) -> Kind {
        guard pos < text.length else { return .space }
        let char = text.substring(with: text.rangeOfComposedCharacterSequence(at: pos)).first!
        if char.isWhitespace { return .space }
        return big || char.isLetter || char.isNumber || char == "_" ? .word : .punctuation
    }

    func firstNonblank(_ row: Line) -> Int {
        var pos = row.start
        while pos < row.end && kind(pos) == .space { pos = next(pos) }
        return cursor(pos)
    }

    func rows(from pos: Int, by delta: Int) -> Line {
        var row = line(pos)
        for _ in 0..<abs(delta) {
            if delta < 0 {
                guard row.start > 0 else { break }
                row = line(previous(row.start))
            } else {
                guard row.next > row.end else { break }
                row = line(row.next)
            }
        }
        return row
    }

    /// Return the untrimmed destination: e.g. `dl` on the last character
    /// needs the end insertion point, while plain `l` stops on the character.
    func destination(_ key: String, from start: Int, count: Int?, column: inout Int?, operation: String?) -> Int? {
        let n = count ?? 1
        let row = line(start)
        var pos = start
        if key != "j" && key != "k" { column = nil }
        switch key {
        case "h":
            for _ in 0..<n where pos > row.start { pos = previous(pos) }
        case "l":
            return advance(pos, by: n, until: row.end)
        case "j", "k":
            if column == nil {
                var index = row.start, distance = 0
                while index < start { index = next(index); distance += 1 }
                column = distance
            }
            let target = rows(from: start, by: key == "j" ? n : -n)
            return advance(target.start, by: column ?? 0, until: target.end)
        case "0": return row.start
        case "^": return firstNonblank(row)
        case "$": return cursor(rows(from: start, by: n - 1).end)
        case "gg", "G":
            if let count { return firstNonblank(rows(from: 0, by: count - 1)) }
            return firstNonblank(line(key == "gg" ? 0 : text.length))
        case "w", "W", "b", "B", "e", "E":
            let big = key == key.uppercased()
            // Vim's cw changes the word itself, not the space after it.
            let changeWord = operation == "c" && key.lowercased() == "w" && kind(pos) != .space
            for step in 0..<n {
                if key == "b" || key == "B" {
                    guard pos > 0 else { break }
                    pos = previous(pos)
                    while pos > 0 && kind(pos) == .space { pos = previous(pos) }
                    let group = kind(pos, big: big)
                    while pos > 0 && kind(previous(pos), big: big) == group { pos = previous(pos) }
                } else if key == "e" || key == "E" || changeWord {
                    if !changeWord || step > 0 { pos = next(pos) }
                    while pos < text.length && kind(pos) == .space { pos = next(pos) }
                    guard pos < text.length else { return cursor(text.length) }
                    let group = kind(pos, big: big)
                    while kind(next(pos), big: big) == group { pos = next(pos) }
                } else {
                    guard pos < text.length else { break }
                    // The last step of dw/yw stops before the line break.
                    let limit = operation != nil && step == n - 1 && pos < line(pos).end ? line(pos).end : text.length
                    let group = kind(pos, big: big)
                    while pos < limit && kind(pos, big: big) == group { pos = next(pos) }
                    while pos < limit && kind(pos) == .space { pos = next(pos) }
                }
            }
            if changeWord { return next(pos) }
        default: return nil
        }
        return pos
    }
}
