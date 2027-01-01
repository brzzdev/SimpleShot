// Usage: drag <x1> <y1> <x2> <y2>   Presses, moves, and releases the pointer, in points.
import CoreGraphics
import Foundation
let v = CommandLine.arguments.dropFirst().map { Double($0)! }
func post(_ type: CGEventType, _ x: Double, _ y: Double) { CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)!.post(tap: .cghidEventTap); usleep(25_000) }
post(.mouseMoved, v[0], v[1]); post(.leftMouseDown, v[0], v[1]); usleep(200_000)
for i in 1...30 { post(.leftMouseDragged, v[0] + (v[2] - v[0]) * Double(i) / 30, v[1] + (v[3] - v[1]) * Double(i) / 30) }
usleep(500_000); post(.leftMouseUp, v[2], v[3])
