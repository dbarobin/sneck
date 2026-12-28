import AppKit
import SneckCore

/// The menu bar icons, drawn in code on an 18-point grid as template images.
extension MenuBarIcon {
    var image: NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            draw()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Sneck"
        return image
    }

    private func draw() {
        func line(_ from: NSPoint, _ to: NSPoint, _ width: CGFloat) {
            let path = NSBezierPath()
            path.move(to: from)
            path.line(to: to)
            path.lineWidth = width
            path.lineCapStyle = .round
            path.stroke()
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
            NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)).fill()
        }
        func outline(_ rect: NSRect, _ radius: CGFloat) {
            let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
            path.lineWidth = 1.5
            path.stroke()
        }
        /// The hook that catches the bar.
        func catchHook() {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 11.5, y: 4))
            path.line(to: NSPoint(x: 15.5, y: 4))
            path.line(to: NSPoint(x: 15.5, y: 13.5))
            path.lineWidth = 1.7
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        switch self {
        case .latch: // the bar rests in its catch
            dot(3.9, 8, 2.6)
            line(NSPoint(x: 4, y: 8), NSPoint(x: 12.4, y: 8), 2.4)
            catchHook()
        case .toggle:
            outline(NSRect(x: 1.5, y: 4.5, width: 15, height: 9), 4.5)
            line(NSPoint(x: 12.4, y: 7.3), NSPoint(x: 12.4, y: 10.7), 2.2)
        case .lever: // a bat-handle switch
            outline(NSRect(x: 2, y: 2, width: 14, height: 6), 3)
            line(NSPoint(x: 9, y: 5), NSPoint(x: 12.6, y: 14), 2.2)
            dot(12.9, 14.5, 1.9)
        case .keeper: // the bar lifted out of its catch
            dot(3.9, 6, 2.6)
            line(NSPoint(x: 4, y: 6), NSPoint(x: 11.2, y: 13), 2.4)
            catchHook()
        }
    }
}
