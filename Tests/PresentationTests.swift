import AppKit
import SwiftUI

func runPresentationTests() {
    let suite = "com.omerxx.textream.tests.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = PresentationSettings(defaults: defaults)
    let screen = CGSize(width: 1024, height: 600)
    var style = settings[.external]
    precondition(style == .elgato && style.size == 72 && style.line == 1.3)
    let rect = style.column(in: screen)
    precondition(abs(rect.width - 614.4) < 0.001 && rect.height == 480)
    precondition(rect.minY + style.anchor(in: screen, rowHeight: 90) == 240)
    style.independent = true
    style.left = 10
    style.right = 30
    style.bottom = 45
    style.maxWidth = 400
    let narrow = style.column(in: screen)
    precondition(abs(narrow.midX - 409.6) < 0.001 && narrow.width == 400 && narrow.height == 270)
    style.size = 312.5
    style.family = "Helvetica"
    style.weight = .bold
    style.active = Ink(0.2, 0.5, 1)
    settings[.external] = style
    settings.save(style, named: "Studio")
    let loaded = PresentationSettings(defaults: defaults)
    precondition(loaded[.external] == style && loaded[.pinned] == Presentation.pinned.defaults)
    precondition(loaded[.fullscreen] != style && loaded[.floating] != style)
    precondition(loaded.presets["Studio"] == style)
    loaded.resetProfiles()
    precondition(loaded[.external] == .elgato && loaded.presets["Studio"] == style)

    let words = ["One", "[big", "pause]", "two", "extraordinarily", "cafe\u{301}", "👨‍👩‍👧‍👦", "three"]
    let cache = PromptLayoutCache()
    for points in [12, 72, 250, 312.5] {
        style.size = points
        style.letters = 1
        style.paragraph = 21
        for width in [90.0, 614.4] {
            let layout = cache.layout(words: words, breaks: [4], width: width, style: style, dividers: false)
            precondition(layout.positions.count == words.count)
            precondition(layout.activeWord(at: 3) == 3)
            precondition(layout.tokens[4].start == words.prefix(4).joined(separator: " ").count + 1)
            let runs = layout.rows.flatMap(\.runs)
            for index in words.indices {
                precondition(runs.filter { $0.index == index }.map(\.text).joined() == words[index])
            }
            for row in layout.rows {
                precondition(row.width <= width + 0.01 || row.runs.count == 1 && row.runs[0].text.count == 1)
                precondition(abs(row.runs[0].font.pointSize - points) < 0.01)
            }
            let a = layout.positions[3]!, b = layout.positions[4]!
            precondition(b - a >= layout.height * style.line + 20.99)
            precondition(abs(layout.timedCenter(3.5) - (a + b) / 2) < 0.01)
            precondition(abs(layout.progress(at: (a + b) / 2) - 3.5) < 0.001)
        }
    }
    let first = cache.layout(words: ["a", "a"], breaks: [], width: 100, style: ReadingStyle(), dividers: false)
    var spaced = ReadingStyle()
    spaced.words = 100
    spaced.line = 3
    let second = cache.layout(words: ["a", "a"], breaks: [], width: 100, style: spaced, dividers: false)
    precondition(first.rows.count == 1 && second.rows.count == 2)
    let long = cache.layout(words: ["uninterrupted", "reading"], breaks: [], width: 80,
                            style: .elgato, dividers: false)
    precondition(long.center(word: 0, offset: 9) > long.center(word: 0, offset: 0))
    precondition(long.activeWord(at: 9) == 0 && long.activeWord(at: 14) == 1)
    precondition(long.tokens[1].start == 14)
    let compact = cache.layout(words: ["one", "two"], breaks: [1], width: 614,
                               style: ReadingStyle(line: 0.5), dividers: false)
    precondition(compact.rows[1].center - compact.rows[0].center == compact.height * 0.5)
    precondition(second.rows[1].center - second.rows[0].center == second.height * 3)
    print("Presentation profiles, layout, reflow, Unicode and tracking passed")
    let devices = [AudioInputDevice(id: 1, uid: "one", name: "USB"),
                   AudioInputDevice(id: 2, uid: "two", name: "USB")]
    precondition(AudioInputDevice.selected("two", devices: devices)?.id == 2)
    precondition(AudioInputDevice.selected("missing", devices: devices) == nil)
    precondition(QuickTimeRecorder.matches(devices[1], inputs: [2]))
    precondition(!QuickTimeRecorder.matches(devices[1], inputs: [1]))
    precondition(!QuickTimeRecorder.matches(devices[1], inputs: [1, 2]))
    precondition(!QuickTimeRecorder.matches(devices[1], inputs: []))
    precondition(!QuickTimeRecorder.matches(devices[1], inputs: nil))
    testExternalView()
    // Compile only. CI must never start a real recording or request mic access.
    var scriptError: NSDictionary?
    let script = NSAppleScript(source: QuickTimeRecorder.source)!
    precondition(script.compileAndReturnError(&scriptError), String(describing: scriptError))
    print("Microphone UID selection and QuickTime script compilation passed")
}

// Render through the same hosting view used by the secondary NSPanel, without
// opening a window, starting audio, or touching either installed app's preferences.
private final class TestVoice: SpeechRecognizer {
    var resumes = 0
    override func stop() { isListening = false }
    override func resume() { resumes += 1; isListening = true }
}

private func testExternalView() {
    _ = NSApplication.shared
    let content = OverlayContent()
    content.words = ["One", "two", "three", "four", "five", "six", "seven", "eight"]
    content.totalCharCount = content.words.joined(separator: " ").count
    let speech = TestVoice()
    speech.updateText(content.words.joined(separator: " "), preservingCharCount: 8)
    speech.playback.seek(to: 2)
    let profiles = PresentationSettings.shared
    var style = ReadingStyle.elgato
    style.active = Ink(1, 0, 0)
    profiles[.external] = style
    // A simultaneous fullscreen output must not overwrite the external profile.
    profiles[.fullscreen] = ReadingStyle(size: 30, position: 10)
    let view = NSHostingView(rootView: ExternalDisplayView(content: content, speechRecognizer: speech,
                                                           mirrorAxis: nil, handlesAutoNextPage: false))
    view.frame = CGRect(x: 0, y: 0, width: 1024, height: 600)
    func redBounds() -> CGRect {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        var bounds = CGRect.null
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 3) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 3) {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if pixel.redComponent > 0.8 && pixel.greenComponent < 0.2 && pixel.blueComponent < 0.2 {
                    bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        return bounds
    }
    let before = redBounds()
    style.size = 110
    style.position = 65
    style.horizontal = 30
    profiles[.external] = style
    let after = redBounds()
    precondition(!before.isNull && !after.isNull && after.width > before.width && after.midY > before.midY)
    precondition(speech.recognizedCharCount == 8 && speech.playback.wordProgress == 2)
    print("Live external view: \(before) → \(after); speech and playback positions preserved")
    func findWheel(_ root: NSView) -> ScrollWheelNSView? {
        if let wheel = root as? ScrollWheelNSView { return wheel }
        return root.subviews.compactMap(findWheel).first
    }
    guard let wheel = findWheel(view) else { fatalError("Missing live scroll surface") }
    wheel.onScroll?(-250)
    wheel.onScrollEnd?()
    precondition(speech.recognizedCharCount > 8 && speech.playback.wordProgress > 2)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    wheel.onScroll?(2000)
    wheel.onScrollEnd?()
    precondition(speech.recognizedCharCount == 0 && speech.playback.wordProgress == 0)
    precondition(!speech.isListening && !speech.isStarting)
    speech.isListening = true
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    wheel.onScroll?(-210)
    wheel.onScroll?(-90)
    precondition(!speech.isListening && speech.resumes == 0)
    wheel.onScrollEnd?()
    precondition(speech.isListening && speech.resumes == 1 && speech.recognizedCharCount > 0)
    print("Scroll forward/backward, paused seek and automatic tracking resume passed")
}
