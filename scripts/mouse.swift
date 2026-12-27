// A tiny mouse and keyboard poker for the on-screen smoke test (scripts/smoke-test.sh).
// Positions are screen points counted from the top left.
//
//   mouse move x y | click x y | rightclick x y | drag x1 y1 x2 y2 | key code

import ApplicationServices
import Foundation

let usage = "usage: mouse move x y | click x y | rightclick x y | drag x1 y1 x2 y2 | key code"
let arguments = CommandLine.arguments
let source = CGEventSource(stateID: .hidSystemState)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func number(_ index: Int) -> CGFloat {
    guard index < arguments.count, let value = Double(arguments[index]) else { fail(usage) }
    return CGFloat(value)
}

func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left) {
    guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    else { fail("could not make a mouse event") }
    if type != .mouseMoved {
        event.setIntegerValueField(.mouseEventClickState, value: 1)
    }
    event.post(tap: .cghidEventTap)
    usleep(50_000)
}

guard arguments.count >= 2 else { fail(usage) }
if !AXIsProcessTrusted() {
    FileHandle.standardError.write(Data("note: not trusted for accessibility, events may be ignored\n".utf8))
}

switch arguments[1] {
case "move":
    let point = CGPoint(x: number(2), y: number(3))
    post(.mouseMoved, at: CGPoint(x: point.x - 4, y: point.y - 4))
    post(.mouseMoved, at: point)
case "click":
    let point = CGPoint(x: number(2), y: number(3))
    post(.mouseMoved, at: point)
    post(.leftMouseDown, at: point)
    post(.leftMouseUp, at: point)
case "rightclick":
    let point = CGPoint(x: number(2), y: number(3))
    post(.mouseMoved, at: point)
    post(.rightMouseDown, at: point, button: .right)
    post(.rightMouseUp, at: point, button: .right)
case "drag":
    let from = CGPoint(x: number(2), y: number(3))
    let to = CGPoint(x: number(4), y: number(5))
    post(.mouseMoved, at: from)
    post(.leftMouseDown, at: from)
    let steps = 12
    for step in 1...steps {
        let progress = CGFloat(step) / CGFloat(steps)
        let point = CGPoint(x: from.x + (to.x - from.x) * progress, y: from.y + (to.y - from.y) * progress)
        post(.leftMouseDragged, at: point)
    }
    post(.leftMouseUp, at: to)
case "key":
    let code = CGKeyCode(number(2))
    CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
    usleep(50_000)
    CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
default:
    fail(usage)
}
usleep(100_000)
