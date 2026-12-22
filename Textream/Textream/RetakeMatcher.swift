import Foundation

/// Match only the latest spoken phrase, independently of the forward scan.
/// Offsets refer to the original space-joined script, including skipped cues.
struct RetakeMatcher {
    private struct Word {
        let text: String
        let start: Int
    }
    private let script: [Word]
    private var previous: [String] = []
    private var consumed = 0

    init(words: [String] = []) {
        let cues = SpeechTextAlignment.annotationFlags(for: words)
        var start = 0
        var indexed: [Word] = []
        for (index, word) in words.enumerated() {
            defer { start += word.count + 1 }
            let text = Self.normalized(word)
            if !cues[index], !text.isEmpty { indexed.append(Word(text: text, start: start)) }
        }
        script = indexed
    }

    nonisolated private static func normalized(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    mutating func resetTranscript() {
        previous = []
        consumed = 0
    }

    /// After a rewind the recognizer continues delivering cumulative partials.
    /// Exclude the old take rather than letting it advance the prompt again.
    mutating func process(_ spoken: String, current: Int) -> (rewind: Int?, forward: String) {
        let tokens = splitTextIntoWords(spoken).map(Self.normalized).filter { !$0.isEmpty }
        defer { previous = tokens }
        let fresh = tokens.dropFirst(consumed)
        let forward = consumed == 0 ? spoken : fresh.joined(separator: " ")
        guard fresh.count >= 2, tokens.count >= previous.count, tokens != previous else {
            return (nil, forward)
        }

        let cursor = script.firstIndex { $0.start >= current } ?? script.count
        let lower = max(0, cursor - 100)
        // Prefer the expected forward reading (including a few skipped words)
        // to an identical phrase earlier on the page.
        for length in stride(from: min(8, fresh.count), through: 2, by: -1) {
            let phrase = fresh.suffix(length)
            let letters = phrase.reduce(0) { $0 + $1.count }
            guard Set(phrase).count > 1,
                  length >= 4 || (length == 3 && letters >= 8) ||
                  (length == 2 && letters >= 10 && phrase.allSatisfy({ $0.count >= 4 })) else { continue }
            let upper = min(script.count - length, cursor + 4)
            guard lower <= upper else { continue }
            for start in stride(from: upper, through: lower, by: -1) {
                guard script[start..<(start + length)].elementsEqual(phrase, by: { $0.text == $1 }) else { continue }
                let next = start + length
                guard next < cursor, script[next].start < current else { return (nil, forward) }
                consumed = tokens.count
                return (script[next].start, "")
            }
        }
        return (nil, forward)
    }
}
