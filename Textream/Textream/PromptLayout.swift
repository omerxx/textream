import AppKit
import CoreText

/// One set of metrics for rendering, taps, manual scroll, and keyboard navigation.
/// A long word can span rows, but retains the recognizer's original word index.
struct PromptLayout {
    struct Token {
        let start: Int
        let end: Int
        let spokenEnd: Int
        let cue: Bool
    }

    struct Run {
        let index: Int
        let start: Int
        let text: String
        let width: CGFloat
        let font: NSFont
    }

    struct Row {
        var runs: [Run] = []
        var width: CGFloat = 0
        var center: CGFloat
        var divider = false
    }

    let tokens: [Token]
    let height: CGFloat
    let gap: CGFloat
    let rtl: Bool
    private(set) var rows: [Row] = []
    private(set) var positions: [Int: CGFloat] = [:]

    init(words: [String], breaks: Set<Int>, width: CGFloat, style: ReadingStyle, dividers: Bool) {
        let font = style.font
        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        let flags = SpeechTextAlignment.annotationFlags(for: words)
        var offset = 0
        tokens = words.enumerated().map { i, word in
            let count = word.filter { $0.isLetter || $0.isNumber }.count
            defer { offset += word.count + 1 }
            return Token(start: offset, end: offset + word.count, spokenEnd: offset + max(1, count),
                         cue: flags[i] || count == 0)
        }
        let first = tokens.firstIndex { !$0.cue }
        rtl = first.map { textBaseDirection(in: words[$0]) == .rightToLeft } ?? false
        height = ceil(font.ascender - font.descender + font.leading)
        gap = max(0, (" " as NSString).size(withAttributes: [.font: font]).width + style.words)
        var row = Row(center: height / 2)
        for (index, word) in words.enumerated() {
            if breaks.contains(index), !row.runs.isEmpty {
                rows.append(row)
                row = Row(center: row.center + height * style.line + style.paragraph + (dividers ? 14 : 0),
                          divider: dividers)
            }
            let face = tokens[index].cue ? italic : font
            let attributes: [NSAttributedString.Key: Any] = [.font: face, .kern: style.letters]
            let typesetter = CTTypesetterCreateWithAttributedString(
                NSAttributedString(string: word, attributes: attributes))
            var start = word.startIndex
            var utf16Start = 0
            var charStart = tokens[index].start
            while start < word.endIndex {
                // Fit whole tokens when possible. Split only oversized tokens,
                // never splitting a Swift Character or changing speech offsets.
                let count = CTTypesetterSuggestClusterBreak(typesetter, utf16Start, width)
                var end = String.Index(utf16Offset: utf16Start + count, in: word)
                if end <= start || end.samePosition(in: word) == nil {
                    end = word.index(after: start)
                }
                let text = String(word[start..<end])
                let length = text.utf16.count
                let line = CTTypesetterCreateLine(typesetter, CFRange(location: utf16Start, length: length))
                let measured = max(0, CTLineGetTypographicBounds(line, nil, nil, nil))
                if !row.runs.isEmpty && (start != word.startIndex || end != word.endIndex ||
                    row.width + gap + measured > width) {
                    rows.append(row)
                    row = Row(center: row.center + height * style.line)
                }
                if positions[index] == nil { positions[index] = row.center }
                row.width += (row.runs.isEmpty ? 0 : gap) + measured
                row.runs.append(Run(index: index, start: charStart, text: text, width: measured, font: face))
                start = end
                charStart += text.count
                utf16Start += length
            }
        }
        if !row.runs.isEmpty { rows.append(row) }
    }

    func activeWord(at offset: Int) -> Int {
        tokens.firstIndex { !$0.cue && offset < $0.spokenEnd } ?? max(0, tokens.count - 1)
    }

    func center(word: Int, offset: Int) -> CGFloat {
        guard let y = positions[word] else { return 0 }
        let token = tokens[word]
        guard offset > token.start, (positions[word + 1] ?? rows.last?.center ?? y) > y else { return y }
        let index = rows.lastIndex { ($0.runs.first?.start ?? 0) <= min(offset, token.end - 1) }
        return index.map { rows[$0].center } ?? y
    }

    func timedCenter(_ progress: Double) -> CGFloat {
        let index = max(0, Int(progress))
        guard let y = positions[index] else { return rows.last?.center ?? 0 }
        let next = positions[index + 1] ?? rows.last?.center ?? y
        return y + (next - y) * (progress - Double(index))
    }

    func firstWord(near y: CGFloat) -> Int? {
        let closest = rows.min { abs($0.center - y) < abs($1.center - y) }
        return closest?.runs.first?.index
    }

    func progress(at y: CGFloat) -> Double {
        guard let upper = tokens.indices.first(where: { (positions[$0] ?? 0) >= y }) else {
            return Double(max(0, tokens.count - 1))
        }
        guard upper > 0, let a = positions[upper - 1], let b = positions[upper], b > a else {
            return Double(upper)
        }
        return Double(upper - 1) + (y - a) / (b - a)
    }
}

// Each simultaneous output keeps its own cache. Advancing the recognizer or
// changing a color never measures a script again.
final class PromptLayoutCache {
    private struct Key: Equatable {
        let words: [String]
        let breaks: Set<Int>
        let width, size, letters, gap, line, paragraph: Double
        let family: String
        let weight: ScriptWeight
        let dividers: Bool
    }
    private var last: (Key, PromptLayout)?

    func layout(words: [String], breaks: Set<Int>, width: CGFloat, style: ReadingStyle,
                dividers: Bool) -> PromptLayout {
        let key = Key(words: words, breaks: breaks, width: width, size: style.size,
                      letters: style.letters, gap: style.words, line: style.line,
                      paragraph: style.paragraph, family: style.family, weight: style.weight,
                      dividers: dividers)
        if let last, last.0 == key { return last.1 }
        let result = PromptLayout(words: words, breaks: breaks, width: width, style: style, dividers: dividers)
        last = (key, result)
        return result
    }
}
