import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Putting text where the cursor is, and reading what's around it (Accessibility).
enum Inserter {
    static var trusted: Bool { AXIsProcessTrusted() }

    private static func focused() -> AXUIElement? {
        let sys = AXUIElementCreateSystemWide()
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &v) == .success, let v else { return nil }
        return (v as! AXUIElement)
    }

    /// Text left of the cursor in the focused field ("" at the start of an empty field), or nil when the app
    /// doesn't tell (many web and Electron apps), so callers then change nothing.
    static func textBeforeCursor(max: Int = 200) -> String? {
        guard trusted, let el = focused() else { return nil }
        var rangeRef: CFTypeRef?, valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              AXUIElementCopyAttributeValue(el, kAXValueAttribute as CFString, &valueRef) == .success,
              let value = valueRef as? String, let rangeRef else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rangeRef as! AXValue, .cfRange, &range) else { return nil }
        let ns = value as NSString
        let end = min(range.location, ns.length)
        guard end >= 0 else { return nil }
        let start = Swift.max(0, end - max)
        return ns.substring(with: NSRange(location: start, length: end - start))
    }

    /// The selected text in the frontmost app: via Accessibility, else by copying it (⌘C) and putting the clipboard back.
    static func selectedText() -> String {
        if trusted, let el = focused() {
            var v: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &v) == .success,
               let s = v as? String, !s.isEmpty { return s }
        }
        let pb = NSPasteboard.general
        let saved = snapshot(pb)
        let before = pb.changeCount
        key(kVK_ANSI_C, .maskCommand)
        let deadline = Date().addingTimeInterval(0.25)
        while pb.changeCount == before, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        let copied = pb.changeCount != before ? (pb.string(forType: .string) ?? "") : ""
        restore(pb, saved)
        return copied
    }

    /// Pastes text into the frontmost app. restoreClipboard: put the user's clipboard back afterwards.
    /// Returns false when Accessibility is off (the text is then left on the clipboard to paste by hand).
    @discardableResult
    static func insert(_ text: String, restoreClipboard: Bool) -> Bool {
        let pb = NSPasteboard.general
        let saved = restoreClipboard ? snapshot(pb) : []
        pb.clearContents()
        pb.setString(text, forType: .string)
        guard trusted else { return false }
        let mine = pb.changeCount
        key(kVK_ANSI_V, .maskCommand)
        if restoreClipboard {
            // give the app time to read it; don't clobber anything the user copied meanwhile
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if pb.changeCount == mine { restore(pb, saved) }
            }
        }
        return true
    }

    /// Posts a key press. Flags are set explicitly so modifiers the user still holds (fn, ⌥) don't change it.
    static func key(_ code: Int, _ flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private static func snapshot(_ pb: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pb.pasteboardItems ?? []).map { item in
            var d: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { d[t] = item.data(forType: t) }
            return d
        }
    }

    private static func restore(_ pb: NSPasteboard, _ items: [[NSPasteboard.PasteboardType: Data]]) {
        pb.clearContents()
        guard !items.isEmpty else { return }
        pb.writeObjects(items.map { dict in
            let item = NSPasteboardItem()
            for (t, data) in dict { item.setData(data, forType: t) }
            return item
        })
    }
}
