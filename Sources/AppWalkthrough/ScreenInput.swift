import AppKit
import ApplicationServices

enum Modifier {
    case command
    case shift

    var key: CGKeyCode { self == .command ? 55 : 56 }
    var flag: CGEventFlags { self == .command ? .maskCommand : .maskShift }
}

enum ScreenInput {
    static let goToFolder: CGKeyCode = 5

    static func press(_ key: CGKeyCode, holding modifiers: [Modifier] = []) {
        var held: CGEventFlags = []
        for modifier in modifiers {
            held.insert(modifier.flag)
            changeModifier(modifier, isDown: true, held: held)
        }
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
            send(event, holding: held)
        }
        for modifier in modifiers.reversed() {
            held.remove(modifier.flag)
            changeModifier(modifier, isDown: false, held: held)
        }
    }

    static func type(_ text: String) {
        for character in text.utf16 {
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
                var unit = character
                event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
                send(event)
            }
        }
    }

    static func click(_ point: CGPoint) {
        mouse(.mouseMoved, at: point)
        pause(0.3)
        mouse(.leftMouseDown, at: point)
        mouse(.leftMouseUp, at: point)
        pause(0.3)
    }

    static func drag(from start: CGPoint, to end: CGPoint) {
        mouse(.mouseMoved, at: start)
        pause(0.3)
        mouse(.leftMouseDown, at: start)
        pause(0.4)
        for part in stride(from: 0.04, through: 1, by: 0.04) {
            let point = CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
            mouse(.leftMouseDragged, at: point)
        }
        pause(0.6)
        mouse(.leftMouseUp, at: end)
    }

    static func scrollDown(at point: CGPoint) {
        mouse(.mouseMoved, at: point)
        for _ in 0..<20 {
            send(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -120, wheel2: 0, wheel3: 0))
        }
        pause(1)
    }

    private static func changeModifier(_ modifier: Modifier, isDown: Bool, held: CGEventFlags) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: modifier.key, keyDown: isDown)
        event?.type = .flagsChanged
        send(event, holding: held)
    }

    private static func mouse(_ type: CGEventType, at point: CGPoint) {
        send(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left))
    }

    private static func send(_ event: CGEvent?, holding flags: CGEventFlags = []) {
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
        pause(0.04)
    }
}
