import AppKit
import Carbon.HIToolbox

/// Watches one modifier key held on its own (fn, right ⌥, ...). Global hotkeys can't see a lone modifier, so this
/// is a listen-only event tap: it never blocks or changes keys. Needs Accessibility (or Input Monitoring).
final class TalkKeyMonitor {
    var key: TalkKey = .fn
    var onDown: ((_ control: Bool) -> Void)?
    var onUp: (() -> Void)?
    var onChord: (() -> Void)?           // another key pressed while it's held (fn+arrow, ⌥+letter...)
    private var tap: CFMachPort?
    private var isDown = false
    private var mods: CGEventFlags = []   // modifiers held with the key, so letting go of one isn't a chord
    private static let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]
    private var retry: Timer?

    var running: Bool { tap != nil }

    /// Starts now, or keeps trying every 2 s until the permission is given.
    func start() {
        guard tap == nil else { return }
        if !install() {
            retry?.invalidate()
            retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
                if self?.install() == true { t.invalidate() }
            }
        }
    }

    private func install() -> Bool {
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: CGEventMask(mask), callback: { _, type, event, info in
            let me = Unmanaged<TalkKeyMonitor>.fromOpaque(info!).takeUnretainedValue()
            me.handle(type, event)
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// Device-specific flag bits (IOLLEvent.h), so the right-hand key is told apart from the left one.
    private func held(_ flags: CGEventFlags) -> Bool {
        let raw = flags.rawValue
        switch key {
        case .fn: return flags.contains(.maskSecondaryFn)
        case .rightOption: return raw & 0x40 != 0
        case .rightCommand: return raw & 0x10 != 0
        case .rightControl: return raw & 0x2000 != 0
        case .rightShift: return raw & 0x4 != 0
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .flagsChanged:
            let now = event.flags.intersection(TalkKeyMonitor.modifiers)
            guard event.getIntegerValueField(.keyboardEventKeycode) == key.keyCode else {
                // another modifier pressed while held is a chord (⌃ is read at press time); one let go is not
                if isDown, !now.isSubset(of: mods) { onChord?() }
                if isDown { mods = now }
                return
            }
            let down = held(event.flags)
            guard down != isDown else { return }
            isDown = down
            mods = now
            if down { onDown?(event.flags.contains(.maskControl)) } else { onUp?() }
        case .keyDown:
            if isDown { onChord?() }
        default:
            break
        }
    }
}

/// Global key combinations (Carbon hotkeys: they need no permission, and the keys don't reach other apps).
final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var installed = false

    enum ID: UInt32 { case toggle = 1, pasteLast, cancel }

    static func keys(_ c: Combo) -> (Int, Int)? {
        switch c {
        case .optionSpace: return (kVK_Space, optionKey)
        case .ctrlSpace: return (kVK_Space, controlKey)
        case .ctrlOptionSpace: return (kVK_Space, controlKey | optionKey)
        case .cmdShiftSpace: return (kVK_Space, cmdKey | shiftKey)
        case .ctrlCmdV: return (kVK_ANSI_V, controlKey | cmdKey)
        case .ctrlOptionV: return (kVK_ANSI_V, controlKey | optionKey)
        case .cmdShiftV: return (kVK_ANSI_V, cmdKey | shiftKey)
        case .off: return nil
        }
    }

    /// Returns false when another app already owns the combination.
    @discardableResult
    func register(_ id: ID, key: Int, mods: Int, _ action: @escaping () -> Void) -> Bool {
        installHandler()
        unregister(id)
        var ref: EventHotKeyRef?
        let ok = RegisterEventHotKey(UInt32(key), UInt32(mods), EventHotKeyID(signature: 0x4F564F5A, id: id.rawValue),
                                     GetApplicationEventTarget(), 0, &ref) == noErr
        if ok, let ref { refs[id.rawValue] = ref; actions[id.rawValue] = action }
        return ok
    }

    @discardableResult
    func register(_ id: ID, _ combo: Combo, _ action: @escaping () -> Void) -> Bool {
        guard let (k, m) = Hotkeys.keys(combo) else { unregister(id); return true }
        return register(id, key: k, mods: m, action)
    }

    func unregister(_ id: ID) {
        if let r = refs.removeValue(forKey: id.rawValue) { UnregisterEventHotKey(r) }
        actions[id.rawValue] = nil
    }

    private func installHandler() {
        guard !installed else { return }
        installed = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, ev, _ in
            var hk = EventHotKeyID()
            GetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { Hotkeys.shared.actions[id]?() }
            return noErr
        }, 1, &type, nil, nil)
    }
}

/// What the system does when fn / 🌐 is pressed alone. Ovoz works best when that's "Do Nothing".
enum FnKey {
    /// 0 do nothing, 1 change input source, 2 emoji & symbols, 3 start dictation.
    static var usage: Int {
        UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int ?? 2
    }
    static var conflicts: Bool { usage != 0 }
    static var conflictName: String { ["", "changes the input source", "opens Emoji & Symbols", "starts macOS Dictation"][min(max(usage, 0), 3)] }
    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}
