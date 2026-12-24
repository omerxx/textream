import AppKit

enum VimMode: String {
    case normal = "NORMAL"
    case insert = "INSERT"
    case visual = "VISUAL"
    case visualLine = "V-LINE"

    var isVisual: Bool { self == .visual || self == .visualLine }
}

/// Only the script editor interprets Vim keys. Insert mode, marked text and
/// macOS shortcuts stay on the native NSTextView input/undo path.
final class VimTextView: NSTextView {
    var vimEnabled = false {
        didSet {
            guard vimEnabled != oldValue else { return }
            resetVim()
            needsDisplay = true
        }
    }
    var onModeChange: (() -> Void)?
    private(set) var mode: VimMode = .normal {
        didSet {
            if mode != oldValue {
                if !mode.isVisual { visualRange = nil }
                needsDisplay = true
                onModeChange?()
            }
        }
    }

    private var buffer: VimBuffer { VimBuffer(text: string as NSString) }
    private var anchor = 0
    private var head = 0
    private var visualRange: NSRange?
    private var column: Int?
    private var count: Int?
    private var pendingOperator: String?
    private var operatorCount = 1
    private var pendingG = false
    private var register: (text: String, linewise: Bool)?
    var pasteboard = NSPasteboard.general

    private func clearCommand() {
        count = nil
        pendingOperator = nil
        operatorCount = 1
        pendingG = false
    }

    // AppKit undo records refer to offsets in this specific text storage.
    // Do not replay them on a new page or discard undo for other controls.
    func loadScript(_ script: String, pageChanged: Bool) {
        breakUndoCoalescing()
        if let textStorage { undoManager?.removeAllActions(withTarget: textStorage) }
        let range = selectedRange()
        string = script
        let length = script.utf16.count
        let start = pageChanged ? 0 : min(range.location, length)
        let end = pageChanged ? 0 : min(NSMaxRange(range), length)
        setSelectedRange(NSRange(start..<end))
        if vimEnabled && (pageChanged || mode != .insert) { resetVim() }
    }

    func resetVim() {
        clearCommand()
        column = nil
        mode = .normal
        if vimEnabled { place(buffer.cursor(selectedRange().location)) }
    }

    private func place(_ pos: Int) {
        let caret = NSRange(location: pos, length: 0)
        setSelectedRange(caret)
        scrollRangeToVisible(caret)
        needsDisplay = true
    }

    override var shouldDrawInsertionPoint: Bool {
        vimEnabled && mode == .normal ? false : super.shouldDrawInsertionPoint
    }

    // A real zero-length selection keeps copy, dictation and native undo
    // independent of the Normal-mode block cursor.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard vimEnabled, mode == .normal, let window, window.firstResponder === self,
              selectedRange().length == 0 else { return }
        let pos = selectedRange().location
        let end = max(pos, min(buffer.next(pos), buffer.line(pos).end))
        let screenRect = firstRect(forCharacterRange: NSRange(location: pos, length: end - pos), actualRange: nil)
        var rect = convert(window.convertFromScreen(screenRect), from: nil)
        if rect.width < 2 { rect.size.width = max(6, rect.height * 0.45) }
        NSColor.controlAccentColor.withAlphaComponent(0.42).setFill()
        rect.fill()
    }

    override func resignFirstResponder() -> Bool {
        clearCommand()
        column = nil
        return super.resignFirstResponder()
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        adoptSelection()
    }

    // Native menu actions like Select All can change the selection without
    // delivering a keyDown or mouseDown to the view.
    func syncNativeSelection() {
        if mode.isVisual || selectedRange().length > 0 { adoptSelection() }
    }

    private func adoptSelection() {
        let range = selectedRange()
        guard vimEnabled, mode != .insert, range != visualRange else { return }
        clearCommand()
        column = nil
        if range.length == 0 {
            mode = .normal
            place(buffer.cursor(range.location))
        } else {
            anchor = range.location
            head = buffer.previous(NSMaxRange(range))
            mode = .visual
            visualRange = range
        }
    }

    override func keyDown(with event: NSEvent) {
        guard vimEnabled, !hasMarkedText() else { return super.keyDown(with: event) }
        syncNativeSelection()
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        let key = event.charactersIgnoringModifiers ?? ""
        if (flags.isEmpty && event.keyCode == 53) || (flags == .control && key == "[") {
            let pos = selectedRange().location
            let back = mode == .insert && pos > buffer.line(pos).start
            let target = mode.isVisual ? head : (back ? buffer.previous(pos) : pos)
            breakUndoCoalescing()
            mode = .normal
            clearCommand()
            column = nil
            place(buffer.cursor(target))
            return
        }
        if mode == .insert { return super.keyDown(with: event) }
        if flags == .control && key == "r" {
            undoManager?.redo()
            resetVim()
            return
        }
        guard flags.isEmpty else {
            clearCommand()
            column = nil
            return super.keyDown(with: event)
        }
        switch event.keyCode {
        case 123: command("h")
        case 124: command("l")
        case 125: command("j")
        case 126: command("k")
        default: command(key)
        }
    }

    private func command(_ key: String) {
        if let digit = Int(key), digit > 0 || count != nil {
            count = min(9999, (count ?? 0) * 10 + digit)
            return
        }
        if key == "g" && !pendingG { pendingG = true; return }
        if !mode.isVisual && pendingOperator == nil && !pendingG && ["d", "y", "c"].contains(key) {
            pendingOperator = key
            operatorCount = count ?? 1
            count = nil
            return
        }
        defer { clearCommand() }
        guard !pendingG || key == "g" else { return }
        let motion = pendingG ? "gg" : key
        let repetitions = min(9999, operatorCount * (count ?? 1))
        let b = buffer
        let pos = mode.isVisual ? head : b.cursor(selectedRange().location)
        if let op = pendingOperator, op == key {
            operate(op, from: pos, to: b.rows(from: pos, by: repetitions - 1).start, linewise: true)
            return
        }
        let amount = count == nil && operatorCount == 1 ? nil : repetitions
        if let end = b.destination(motion, from: pos, count: amount, column: &column, operation: pendingOperator) {
            if let op = pendingOperator {
                if (motion == "j" || motion == "k") && b.line(end).start == b.line(pos).start { return }
                let linewise = ["j", "k", "gg", "G"].contains(motion)
                let inclusive = ["e", "E", "$"].contains(motion)
                let limit = inclusive ? min(b.next(end), b.line(end).end) : end
                operate(op, from: pos, to: limit, linewise: linewise)
            } else if mode.isVisual {
                head = b.cursor(end)
                selectVisual()
            } else {
                place(b.cursor(end))
            }
            return
        }
        guard pendingOperator == nil else { return }
        if mode.isVisual || key == "v" || key == "V" {
            visualCommand(key, at: pos)
        } else {
            normalCommand(key, at: pos, count: repetitions)
        }
    }

    private func visualCommand(_ key: String, at pos: Int) {
        switch key {
        case "v", "V":
            let newMode: VimMode = key == "v" ? .visual : .visualLine
            if mode == newMode {
                mode = .normal
                place(pos)
            } else {
                if !mode.isVisual { anchor = pos; head = pos }
                mode = newMode
                selectVisual()
            }
        case "o":
            swap(&head, &anchor)
            selectVisual()
        case "d", "x", "y", "c":
            if mode == .visualLine {
                operate(key, from: anchor, to: head, linewise: true)
            } else {
                let range = selectedRange()
                operate(key, from: range.location, to: NSMaxRange(range))
            }
        default: break
        }
    }

    private func normalCommand(_ key: String, at pos: Int, count: Int) {
        let b = buffer
        let row = b.line(pos)
        switch key {
        case "i", "a", "I", "A":
            mode = .insert
            switch key {
            case "a": place(min(b.next(pos), row.end))
            case "I": place(b.firstNonblank(row))
            case "A": place(row.end)
            default: place(pos)
            }
        case "o", "O":
            let at = key == "o" ? row.end : row.start
            replace(at..<at, with: "\n", caret: at + (key == "o" ? 1 : 0), inserting: true)
        case "x":
            operate("d", from: pos, to: b.advance(pos, by: count, until: row.end))
        case "D", "C": operate(key.lowercased(), from: pos, to: row.end)
        case "p", "P":
            guard let register else { return }
            let after = key == "p"
            if register.linewise {
                let at = after ? row.end : row.start
                let value = after ? "\n" + register.text : register.text + "\n"
                replace(at..<at, with: value, caret: at + (after ? 1 : 0))
            } else {
                let at = after ? min(b.next(pos), row.end) : pos
                replace(at..<at, with: register.text, caret: at + register.text.utf16.count - 1)
            }
        case "u":
            undoManager?.undo()
            resetVim()
        default: break // Unsupported Normal keys must never type into the script.
        }
    }

    private func selectVisual() {
        let b = buffer
        let first = min(anchor, head), last = max(anchor, head)
        let range = mode == .visualLine ? b.line(first).start..<b.line(last).next : first..<b.next(last)
        visualRange = NSRange(range)
        setSelectedRange(NSRange(range))
        scrollRangeToVisible(NSRange(location: head, length: 0))
    }

    private func operate(_ op: String, from: Int, to: Int, linewise: Bool = false) {
        let b = buffer
        let first = min(from, to), last = max(from, to)
        var start = linewise ? b.line(first).start : first
        var end = linewise ? b.line(last).end : last
        column = nil
        mode = .normal
        if start < end || linewise {
            let value = b.text.substring(with: NSRange(start..<end))
            register = (value, linewise)
            if op == "y" {
                pasteboard.clearContents()
                pasteboard.setString(linewise ? value + "\n" : value, forType: .string)
                place(start)
                return
            }
        }
        if linewise && op != "c" {
            let next = b.line(last).next
            if next == end && start > 0 { start = b.previous(start) }
            end = next
        }
        replace(start..<end, with: "", caret: start, inserting: op == "c")
    }

    private func replace(_ range: Range<Int>, with text: String, caret: Int, inserting: Bool = false) {
        if !range.isEmpty || !text.isEmpty {
            breakUndoCoalescing()
            insertText(text, replacementRange: NSRange(range))
            breakUndoCoalescing()
        }
        mode = inserting ? .insert : .normal
        place(inserting ? caret : buffer.cursor(caret))
    }
}
