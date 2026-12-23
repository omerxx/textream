import AppKit
import AVFoundation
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
    let routing = NotchSettings()
    precondition(routing.workspaceOutput == .fullscreen)
    routing.externalDisplayMode = .mirror
    precondition(routing.workspaceOutput == .external)
    routing.fullscreenScreenID = 14
    routing.workspaceOutput = .fullscreen
    precondition(routing.overlayMode == .fullscreen && routing.externalDisplayMode == .off)
    precondition(routing.fullscreenScreenID == 14)
    print("Fullscreen default, saved target and single-output routing passed")
    testExternalView()
    testRetakes()
    try! testTakeFile()
}

private func testRetakes() {
    let voice = SpeechRecognizer()
    let script = "Start [pause here] with custom settings then deploy the server before showing the logs"
    let intro = "Start with custom settings then deploy the server"
    voice.updateText(script, preservingCharCount: 0)
    voice.matchCharacters(spoken: intro)
    let original = voice.recognizedCharCount
    precondition(original == script.range(of: "before").map { script.distance(from: script.startIndex, to: $0.lowerBound) })
    voice.matchCharacters(spoken: intro + " custom")
    precondition(voice.recognizedCharCount >= original)
    let repeatText = intro + " CUSTOM settings!"
    voice.matchCharacters(spoken: repeatText)
    let rewind = "Start [pause here] with custom settings ".count
    precondition(voice.recognizedCharCount == rewind)
    // Duplicate partials, punctuation revisions and old transcript cannot
    // resurrect the first take. Continue without restarting recognition.
    voice.matchCharacters(spoken: repeatText)
    voice.matchCharacters(spoken: intro + " custom settings")
    precondition(voice.recognizedCharCount == rewind)
    voice.matchCharacters(spoken: repeatText + " then deploy")
    precondition(voice.recognizedCharCount == rewind + "then deploy ".count)
    voice.matchCharacters(spoken: repeatText + " then deploy start with custom")
    precondition(voice.recognizedCharCount == "Start [pause here] with custom ".count)

    let page = (0..<130).map { "word\($0)" }
    let end = page.joined(separator: " ").count
    var history = RetakeMatcher(words: page)
    precondition(history.process("word27 word28 word29", current: end).rewind == nil)
    precondition(history.process("word30 word31 word32", current: end).rewind ==
                 page.prefix(33).joined(separator: " ").count + 1)
    let repeated = "repeat this phrase between examples repeat this phrase again"
    var forward = RetakeMatcher(words: splitTextIntoWords(repeated))
    precondition(forward.process("repeat this phrase", current: "repeat this phrase between examples ".count).rewind == nil)
    var common = RetakeMatcher(words: splitTextIntoWords("go to the studio and start over"))
    precondition(common.process("go to", current: 24).rewind == nil)
    precondition(common.process("go to the", current: 24).rewind == nil)
    let ending = "make a fresh recording and try the final sentence"
    voice.updateText(ending, preservingCharCount: ending.count)
    voice.matchCharacters(spoken: "make a fresh recording")
    precondition(voice.recognizedCharCount == "make a fresh recording ".count)
    voice.matchCharacters(spoken: "make a fresh recording and try the final sentence")
    precondition(voice.recognizedCharCount == ending.count)
    print("Retake rewind, continuation, final line, duplicate partials, cues, 100-word limit and forward preference passed")
}

// Synthetic AAC only: CI never requests a microphone.
private func testTakeFile() throws {
    let files = FileManager.default
    let dir = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: dir) }
    let source = dir.appendingPathComponent("recovery.m4a")
    let target = dir.appendingPathComponent("chosen.m4a")
    do {
        let file = try AVAudioFile(forWriting: source, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4410)!
        buffer.frameLength = 4410
        buffer.floatChannelData![0].initialize(repeating: 0, count: 4410)
        try file.write(from: buffer)
    }
    try TakeFile.verify(source)
    let second = dir.appendingPathComponent("next.m4a")
    try files.copyItem(at: source, to: second)
    try TakeFile.save(source, to: target)
    let firstBytes = try Data(contentsOf: target)
    let nextTarget = dir.appendingPathComponent("next-saved.m4a")
    try TakeFile.save(second, to: nextTarget)
    try TakeFile.verify(nextTarget)
    let unchanged = try Data(contentsOf: target)
    precondition(unchanged == firstBytes)
    try TakeFile.verify(target)
    precondition(!files.fileExists(atPath: source.path))
    try Data().write(to: source)
    do {
        try TakeFile.save(source, to: target)
        preconditionFailure("Invalid audio must not replace an existing take")
    } catch {
        try TakeFile.verify(target)
        precondition(files.fileExists(atPath: source.path))
    }
    print("Audio file validation, save and failure recovery passed")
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
