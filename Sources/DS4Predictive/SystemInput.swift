#if os(macOS)
import AppKit
import ApplicationServices
import PredictiveCore

struct EditorSnapshot: Equatable {
    let element: AXUIElement
    let value: String
    let range: NSRange
    var context: TextContext {
        let text = value as NSString
        return TextContext(before: text.substring(to: range.location), after: text.substring(from: NSMaxRange(range)))
    }
    static func == (a: Self, b: Self) -> Bool { CFEqual(a.element, b.element) && a.value == b.value && a.range == b.range }
}

final class SystemInput {
    private let system = AXUIElementCreateSystemWide()
    private let source = CGEventSource(stateID: .hidSystemState)

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    func snapshot() -> EditorSnapshot? {
        guard let item = attribute(system, kAXFocusedUIElementAttribute), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        let element = item as! AXUIElement
        guard attribute(element, kAXSubroleAttribute) as? String != "AXSecureTextField",
              let value = attribute(element, kAXValueAttribute) as? String,
              let selection = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(selection) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0,
              range.location <= value.utf16.count, range.length <= value.utf16.count - range.location else { return nil }
        return EditorSnapshot(element: element, value: value, range: NSRange(location: range.location, length: range.length))
    }

    func key(_ code: CGKeyCode) {
        guard CGPreflightPostEventAccess() else { return }
        for down in [true, false] { CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap) }
    }

    func type(_ text: String) {
        guard CGPreflightPostEventAccess() else { return }
        if text == "\n" { key(36); return }
        if text == "\t" { key(48); return }
        if text == " " { key(49); return }
        let units = Array(text.utf16)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { return }
            units.withUnsafeBufferPointer { event.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress) }
            event.post(tap: .cghidEventTap)
        }
    }

    func complete(_ word: String, expected: EditorSnapshot) -> Bool {
        guard CGPreflightPostEventAccess(), snapshot() == expected, expected.range.length == 0 else { return false }
        let context = expected.context
        guard word.lowercased().hasPrefix(context.prefix.lowercased()) else { return false }
        if !context.suffix.isEmpty {
            var range = CFRange(location: expected.range.location - context.prefix.utf16.count, length: context.prefix.utf16.count + context.suffix.utf16.count)
            guard let selection = AXValueCreate(.cfRange, &range), AXUIElementSetAttributeValue(expected.element, kAXSelectedTextRangeAttribute as CFString, selection) == .success else { return false }
            let tail = (expected.value as NSString).substring(from: range.location + range.length)
            type(word + (tail.first?.isWhitespace == true ? "" : " "))
        } else {
            let tail = (expected.value as NSString).substring(from: expected.range.location)
            let completion = String(word.dropFirst(context.prefix.count)) + (tail.first?.isWhitespace == true ? "" : " ")
            if !completion.isEmpty { type(completion) }
        }
        return true
    }
}
#endif
