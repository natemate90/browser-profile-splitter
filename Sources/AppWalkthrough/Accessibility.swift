import ApplicationServices
import AppKit

struct Element {
    let ref: AXUIElement

    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(ref, name as CFString, &value) == .success ? value : nil
    }

    private func text(_ name: String) -> String {
        attribute(name) as? String ?? ""
    }

    var role: String { text(kAXRoleAttribute) }
    var subrole: String { text(kAXSubroleAttribute) }
    var title: String { text(kAXTitleAttribute) }
    var summary: String { text(kAXDescriptionAttribute) }
    var value: String { text(kAXValueAttribute) }
    var placeholder: String { text(kAXPlaceholderValueAttribute) }
    var isOn: Bool { (attribute(kAXValueAttribute) as? NSNumber)?.boolValue ?? false }
    var isEnabled: Bool { (attribute(kAXEnabledAttribute) as? NSNumber)?.boolValue ?? true }
    var isSelected: Bool { (attribute(kAXSelectedAttribute) as? NSNumber)?.boolValue ?? false }

    var children: [Element] {
        (attribute(kAXChildrenAttribute) as? [AXUIElement] ?? []).map(Element.init)
    }

    var descendants: [Element] {
        children.flatMap { [$0] + $0.descendants }
    }

    var frame: CGRect? {
        guard let position = attribute(kAXPositionAttribute), let size = attribute(kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    func isNamed(_ name: String) -> Bool {
        title == name || summary == name
    }

    func texts() -> [String] {
        descendants.filter { $0.role == kAXStaticTextRole }.map(\.value)
    }

    func first(_ role: String, named name: String? = nil) -> Element? {
        descendants.first { $0.role == role && (name == nil || $0.isNamed(name!)) }
    }

    func control(_ role: String, _ label: String) -> Element? {
        first(role, named: label) ?? descendants.lazy.compactMap { $0.control(after: label, role: role) }.first
    }

    private func control(after label: String, role: String) -> Element? {
        let siblings = children
        guard let index = siblings.firstIndex(where: { $0.role == kAXStaticTextRole && $0.value == label }) else { return nil }
        return siblings[(index + 1)...].first { $0.role == role }
    }

    func all(_ role: String) -> [Element] {
        descendants.filter { $0.role == role }
    }

    @discardableResult
    func press() -> Bool {
        AXUIElementPerformAction(ref, kAXPressAction as CFString) == .success
    }

    @discardableResult
    func select() -> Bool {
        AXUIElementSetAttributeValue(ref, kAXSelectedAttribute as CFString, kCFBooleanTrue) == .success
    }

    @discardableResult
    func focus() -> Bool {
        AXUIElementSetAttributeValue(ref, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }
}

enum Keyboard {
    static let returnKey: CGKeyCode = 36
    static let selectAll: CGKeyCode = 0
    static let undo: CGKeyCode = 6

    static func press(_ key: CGKeyCode, holding flags: CGEventFlags = [], to process: pid_t) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            event?.postToPid(process)
        }
    }

    static func type(_ text: String, to process: pid_t) {
        for character in text.utf16 {
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
                event?.flags = []
                var unit = character
                event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
                event?.postToPid(process)
            }
        }
    }
}

func pause(_ seconds: TimeInterval) {
    RunLoop.current.run(until: Date().addingTimeInterval(seconds))
}

func waitUntil(_ seconds: TimeInterval, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return condition()
}
