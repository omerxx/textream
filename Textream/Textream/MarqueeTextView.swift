//
//  MarqueeTextView.swift
//  Textream
//
//  Created by Fatih Kadir Akın on 8.02.2026.
//

import SwiftUI

// MARK: - CJK-aware word splitting

private extension Unicode.Scalar {
    var wrapsIndividually: Bool {
        let v = value
        return (v >= 0x4E00 && v <= 0x9FFF)    // CJK Unified Ideographs
            || (v >= 0x3400 && v <= 0x4DBF)    // CJK Extension A
            || (v >= 0x20000 && v <= 0x2A6DF)  // CJK Extension B
            || (v >= 0xF900 && v <= 0xFAFF)    // CJK Compatibility Ideographs
            || (v >= 0x3040 && v <= 0x309F)    // Hiragana
            || (v >= 0x30A0 && v <= 0x30FF)    // Katakana
    }
}

/// Splits text into display-ready words. Chinese and Japanese characters can
/// wrap individually. Korean text follows the whitespace boundaries in the script.
func splitTextIntoWords(_ text: String) -> [String] {
    wordsInPromptText(separatingBracketCues(in: text))
}

private func separatingBracketCues(in text: String) -> String {
    guard text.contains("[") else { return text }
    let ranges = SpeechTextAlignment.annotationRanges(in: text)
    guard !ranges.isEmpty else { return text }

    var result = ""
    var cursor = text.startIndex
    var offset = 0
    for range in ranges {
        let start = text.index(cursor, offsetBy: range.lowerBound - offset)
        let end = text.index(start, offsetBy: range.count)
        result += text[cursor..<start]
        result += " "
        result += text[start..<end]
        result += " "
        cursor = end
        offset = range.upperBound
    }
    result += text[cursor...]
    return result
}

private func wordsInPromptText(_ text: String) -> [String] {
    let tokens = text
        .split(omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
        .map { String($0) }

    var result: [String] = []
    for token in tokens {
        guard token.unicodeScalars.contains(where: \.wrapsIndividually) else {
            result.append(token)
            continue
        }
        // Keep consecutive characters that don't wrap individually together.
        var buffer = ""
        for char in token {
            if char.unicodeScalars.first?.wrapsIndividually == true {
                if !buffer.isEmpty {
                    result.append(buffer)
                    buffer = ""
                }
                result.append(String(char))
            } else {
                buffer.append(char)
            }
        }
        if !buffer.isEmpty {
            result.append(buffer)
        }
    }
    return result
}

/// Returns the word indices that begin a new paragraph. Consecutive and
/// whitespace-only lines collapse into a single visual separator.
func paragraphBreakWordIndices(in text: String) -> Set<Int> {
    let normalizedLineEndings = separatingBracketCues(in: text)
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
    let lines = normalizedLineEndings.split(
        separator: "\n",
        omittingEmptySubsequences: false
    )

    var result = Set<Int>()
    var wordCount = 0
    var hasContent = false
    var hasPendingBreak = false

    for (index, line) in lines.enumerated() {
        let lineWords = wordsInPromptText(String(line))
        if !lineWords.isEmpty {
            if hasContent && hasPendingBreak {
                result.insert(wordCount)
            }
            wordCount += lineWords.count
            hasContent = true
            hasPendingBreak = false
        }

        if index < lines.count - 1, hasContent {
            hasPendingBreak = true
        }
    }

    return result
}

// MARK: - Native script viewport

struct SpeechScrollView: View {
    let words: [String]
    let highlightedCharCount: Int
    let style: ReadingStyle
    var cueColor: Color = .white
    var cueUnreadOpacity: Double = 0.2
    var cueReadOpacity: Double = 0.5
    var voice: SpeechRecognizer?
    var onWordTap: ((Int) -> Void)?
    var onManualScroll: ((Bool, Double) -> Void)?
    var smoothScroll = false
    var smoothWordProgress: Double = 0
    var isListening = true
    var navigationRevision = 0
    var handlesNavigation: () -> Bool = { false }
    var paragraphBreakBeforeWordIndices: Set<Int> = []
    @State private var cache = PromptLayoutCache()
    @State private var manualProgress: Double?
    @State private var resumeTracking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let column = style.column(in: geo.size)
            let layout = cache.layout(words: words, breaks: paragraphBreakBeforeWordIndices,
                                      width: column.width, style: style,
                                      dividers: NotchSettings.shared.showParagraphDividers)
            let anchor = style.anchor(in: geo.size, rowHeight: layout.height)
            viewport(layout, column.size, anchor)
                .frame(width: column.width, height: column.height)
                .clipped()
                .position(x: column.midX, y: column.midY)
        }
        .onChange(of: navigationRevision) {
            manualProgress = nil
            resumeIfNeeded()
        }
        .onChange(of: words) { manualProgress = nil }
        .onChange(of: isListening) { if isListening { manualProgress = nil } }
    }

    private func viewport(_ layout: PromptLayout, _ size: CGSize, _ anchor: CGFloat) -> some View {
        let active = smoothScroll ? min(Int(smoothWordProgress), max(0, words.count - 1))
                                  : layout.activeWord(at: highlightedCharCount)
        let tracked = smoothScroll ? layout.timedCenter(smoothWordProgress)
                                   : layout.center(word: active, offset: highlightedCharCount)
        let center = manualProgress.map(layout.timedCenter) ?? tracked
        let offset = anchor - center
        let buffer = max(size.height, layout.height * 3)
        let visible = layout.rows.indices.filter {
            let y = layout.rows[$0].center + offset
            return y >= -buffer && y <= size.height + buffer
        }
        return ZStack(alignment: .topLeading) {
            ForEach(visible, id: \.self) { i in
                let row = layout.rows[i]
                let x = rowCenter(width: row.width, available: size.width)
                HStack(spacing: layout.gap) {
                    ForEach(row.runs, id: \.start) { run in
                        word(run, token: layout.tokens[run.index], active: active)
                    }
                }
                .fixedSize()
                .environment(\.layoutDirection, layout.rtl ? .rightToLeft : .leftToRight)
                .position(x: x, y: row.center)
                if row.divider {
                    Text("• • •").font(.system(size: 10))
                        .foregroundStyle(style.unread.color.opacity(0.4))
                        .position(x: size.width / 2, y: row.center - layout.height / 2 - 7)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .offset(y: offset)
        .animation(reduceMotion || manualProgress != nil ? nil :
                    (smoothScroll ? .linear(duration: 0.05) : .easeOut(duration: 0.25)),
                   value: smoothScroll ? smoothWordProgress : Double(active))
        .overlay {
            if onManualScroll != nil { scrollWheel(layout, tracked: tracked) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .navigatePrompter)) { notification in
            guard handlesNavigation(), let command = notification.object as? PromptNavigationCommand else { return }
            let target = PromptNavigation.targetWord(for: command, currentWord: active,
                viewportHeight: size.height, wordPositions: layout.positions, words: words)
            if layout.tokens.indices.contains(target) {
                manualProgress = nil
                onWordTap?(layout.tokens[target].start)
            }
        }
    }

    private func resumeIfNeeded() {
        if resumeTracking {
            resumeTracking = false
            voice?.resume()
        }
    }

    private func scrollWheel(_ layout: PromptLayout, tracked: CGFloat) -> some View {
        ScrollWheelView(onScroll: { delta in
            guard !layout.rows.isEmpty else { return }
            if manualProgress == nil {
                if smoothScroll {
                    onManualScroll?(true, 0)
                } else if let voice, voice.isListening || voice.isStarting {
                    resumeTracking = true
                    voice.stop()
                }
            }
            let current = manualProgress.map(layout.timedCenter) ?? tracked
            manualProgress = layout.progress(at: current - delta)
        }, onScrollEnd: {
            guard let progress = manualProgress else { return }
            manualProgress = nil
            if smoothScroll {
                onManualScroll?(false, progress)
            } else {
                if let index = layout.firstWord(near: layout.timedCenter(progress)) {
                    onWordTap?(layout.tokens[index].start)
                }
                resumeIfNeeded()
            }
        })
    }

    private func rowCenter(width: CGFloat, available: CGFloat) -> CGFloat {
        switch style.alignment {
        case .left: return width / 2
        case .center: return available / 2
        case .right: return available - width / 2
        }
    }

    private func word(_ run: PromptLayout.Run, token: PromptLayout.Token, active: Int) -> some View {
        let current = !token.cue && run.index == active
        let spoken = smoothScroll ? run.index < active : highlightedCharCount >= token.spokenEnd
        let color = token.cue ? cueColor.opacity(spoken ? cueReadOpacity : cueUnreadOpacity)
            : current ? style.active.color : spoken ? style.spoken.color.opacity(style.opacity / 100)
            : style.unread.color
        return Text(verbatim: run.text)
            .font(Font(run.font))
            .kerning(style.letters)
            .underline(current && !smoothScroll, color: color)
            .foregroundStyle(color)
            .fixedSize()
            .frame(width: run.width)
            .contentShape(Rectangle())
            .onTapGesture {
                manualProgress = nil
                onWordTap?(token.start)
            }
    }
}

struct ElapsedTimeView: View {
    let fontSize: CGFloat

    @State private var startDate = Date()

    var body: some View {
        TimelineView(.periodic(from: startDate, by: 1)) { context in
            let elapsed = context.date.timeIntervalSince(startDate)
            let minutes = Int(elapsed) / 60
            let seconds = Int(elapsed) % 60
            Text(String(format: "%02d:%02d", minutes, seconds))
                .font(.system(size: fontSize, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

// MARK: - Audio Waveform + Progress

struct AudioWaveformProgressView: View {
    let levels: [CGFloat]
    let progress: Double // 0.0 to 1.0

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { index, level in
                let barProgress = Double(index) / Double(max(1, levels.count - 1))
                let isLit = barProgress <= progress

                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isLit
                          ? Color.yellow.opacity(0.9)
                          : Color.white.opacity(0.15)
                    )
                    .frame(width: 3, height: max(3, level * 28))
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
    }
}

// Keep the old one for backward compat
struct AudioWaveformView: View {
    let levels: [CGFloat]
    var color: Color = .white

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color.opacity(0.4 + Double(level) * 0.6))
                    .frame(width: 3, height: max(3, level * 28 + 3))
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
    }
}

// MARK: - Scroll Wheel Handler

struct ScrollWheelView: NSViewRepresentable {
    var onScroll: (CGFloat) -> Void
    var onScrollEnd: (() -> Void)?

    init(onScroll: @escaping (CGFloat) -> Void, onScrollEnd: (() -> Void)? = nil) {
        self.onScroll = onScroll
        self.onScrollEnd = onScrollEnd
    }

    func makeNSView(context: Context) -> ScrollWheelNSView {
        let view = ScrollWheelNSView()
        view.onScroll = onScroll
        view.onScrollEnd = onScrollEnd
        return view
    }

    func updateNSView(_ nsView: ScrollWheelNSView, context: Context) {
        nsView.onScroll = onScroll
        nsView.onScrollEnd = onScrollEnd
    }
}

class ScrollWheelNSView: NSView {
    var onScroll: ((CGFloat) -> Void)?
    var onScrollEnd: (() -> Void)?
    private var scrollMonitor: Any?
    private var endTimer: Timer?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        endTimer?.invalidate()
        endTimer = nil
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let window = self.window, event.window == window,
                  self.visibleRect.contains(self.convert(event.locationInWindow, from: nil)),
                  event.scrollingDeltaY != 0 else { return event }
            self.onScroll?(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 20))
            // Physical wheels often lack gesture phases. Coalesce a whole
            // burst (including trackpad momentum) into a single recognition seek.
            self.endTimer?.invalidate()
            self.endTimer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: false) { [weak self] _ in
                DispatchQueue.main.async { self?.onScrollEnd?() }
            }
            return nil
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }
}
