import AppKit

@MainActor
func testVimEditor() {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 240),
                          styleMask: .titled, backing: .buffered, defer: false)
    let editor = VimTextView(frame: window.contentView!.bounds)
    editor.isRichText = false
    editor.allowsUndo = true
    editor.pasteboard = NSPasteboard.withUniqueName()
    defer { editor.pasteboard.releaseGlobally() }
    window.contentView = editor
    window.makeFirstResponder(editor)

    func load(_ text: String) {
        editor.string = text
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        editor.undoManager?.removeAllActions()
        editor.resetVim()
    }
    func keys(_ keys: String, flags: NSEvent.ModifierFlags = []) {
        for key in keys {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: key.isUppercase ? flags.union(.shift) : flags,
                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: String(key), charactersIgnoringModifiers: String(key),
                isARepeat: false, keyCode: key == "\u{1b}" ? 53 : 0)!
            editor.keyDown(with: event)
            // Let AppKit finish native undo grouping as it does between real keystrokes.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.001))
        }
    }
    func selected() -> String { (editor.string as NSString).substring(with: editor.selectedRange()) }
    let esc = "\u{1b}"
    load("")
    keys("hjkl")
    expectEqual(editor.string, "hjkl")
    editor.vimEnabled = true
    expectEqual(editor.mode, .normal)
    keys("ggiq")
    expectEqual(editor.mode, .insert)
    keys(esc + "l")
    expectEqual(editor.mode, .normal)
    expectEqual(editor.string, "qhjkl")
    expectEqual(editor.selectedRange().location, 1)
    keys("A!" + esc)
    expectEqual(editor.string, "qhjkl!")
    expectEqual(editor.selectedRange().location, 5)

    load("  One, two\n3\n  Four five")
    keys("^w")
    expectEqual(editor.selectedRange().location, 5)
    keys("we")
    expectEqual(editor.selectedRange().location, 9)
    keys("bj")
    expectEqual(editor.selectedRange().location, 11)
    keys("j")
    expectEqual(editor.selectedRange().location, 20)
    keys("2k0")
    expectEqual(editor.selectedRange().location, 0)
    keys("G")
    expectEqual(editor.selectedRange().location, 15)
    keys("2gg")
    expectEqual(editor.selectedRange().location, 11)
    keys("gg$vh")
    expectEqual(editor.mode, .visual)
    expectEqual(selected(), "wo")
    keys("b")
    expectEqual(selected(), "two")
    keys("y")
    expectEqual(editor.pasteboard.string(forType: .string), "two")
    expectEqual(editor.mode, .normal)
    keys("$p")
    expectEqual(editor.string, "  One, twotwo\n3\n  Four five")

    load("one\ntwo\nthree")
    keys("Vj")
    expectEqual(editor.mode, .visualLine)
    expectEqual(selected(), "one\ntwo\n")
    keys("d")
    expectEqual(editor.string, "three")
    keys("P")
    expectEqual(editor.string, "one\ntwo\nthree")
    keys("Gdd")
    expectEqual(editor.string, "one\ntwo")
    keys("oabc" + esc + "Ohello" + esc)
    expectEqual(editor.string, "one\ntwo\nhello\nabc")

    load("red green blue")
    keys("cwnew" + esc)
    expectEqual(editor.string, "new green blue")
    keys("0d2w")
    expectEqual(editor.string, "blue")
    keys("u")
    expectEqual(editor.string, "new green blue")
    keys("r", flags: .control)
    expectEqual(editor.string, "blue")
    keys("ggvec")
    expectEqual(editor.mode, .insert)
    expectEqual(editor.string, "")
    keys("ok" + esc)
    expectEqual(editor.string, "ok")

    load("👋🏽e\u{301}🇮🇱\r\n\r\nend")
    keys("lv")
    expectEqual(selected(), "e\u{301}")
    keys("ld")
    expectEqual(editor.string, "👋🏽\r\n\r\nend")
    keys("j")
    expectEqual(editor.selectedRange().location, 6)
    keys("kxp")
    expectEqual(editor.string, "👋🏽\r\n\r\nend")
    expectEqual(editor.selectedRange().location, 0)

    load("")
    keys("hjklwbeGggxv" + esc + "iabc" + esc)
    expectEqual(editor.string, "abc")
    keys("d" + esc + "h")
    expectEqual(editor.string, "abc")
    keys("v")
    editor.resetVim()
    expectEqual(editor.mode, .normal)
    expectEqual(editor.selectedRange().length, 0)
    editor.vimEnabled = false
    keys("h")
    expectEqual(editor.string, "ahbc")

    editor.vimEnabled = true
    keys("V")
    editor.loadScript("new page\nnext", pageChanged: true)
    expectEqual(editor.mode, .normal)
    expectFalse(editor.undoManager!.canUndo)
    keys("uwdw")
    expectEqual(editor.string, "new \nnext")
    keys("dk")
    expectEqual(editor.string, "new \nnext")
    keys("d")
    editor.loadScript("copy", pageChanged: true)
    keys("d" + esc)
    expectEqual(editor.string, "copy")
}
