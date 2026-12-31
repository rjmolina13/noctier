// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// Vector template marks used as fallbacks when Antigravity or Gemini CLI is
/// installed without a corresponding desktop app icon.
enum AgentDrawnMarks {
    /// Clean four-point concave star representing Gemini.
    static func geminiImage(size: CGFloat) -> NSImage {
        let side = max(1, size)
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let w = rect.width
            let h = rect.height
            let cx = rect.midX
            let cy = rect.midY
            let r = min(w, h) * 0.46
            let waist = r * 0.16

            let path = NSBezierPath()
            path.move(to: NSPoint(x: cx, y: cy + r))
            path.curve(
                to: NSPoint(x: cx + r, y: cy),
                controlPoint1: NSPoint(x: cx + waist, y: cy + waist),
                controlPoint2: NSPoint(x: cx + waist, y: cy + waist)
            )
            path.curve(
                to: NSPoint(x: cx, y: cy - r),
                controlPoint1: NSPoint(x: cx + waist, y: cy - waist),
                controlPoint2: NSPoint(x: cx + waist, y: cy - waist)
            )
            path.curve(
                to: NSPoint(x: cx - r, y: cy),
                controlPoint1: NSPoint(x: cx - waist, y: cy - waist),
                controlPoint2: NSPoint(x: cx - waist, y: cy - waist)
            )
            path.curve(
                to: NSPoint(x: cx, y: cy + r),
                controlPoint1: NSPoint(x: cx - waist, y: cy + waist),
                controlPoint2: NSPoint(x: cx - waist, y: cy + waist)
            )
            path.close()
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Clean upward orbital arch representing Antigravity.
    static func antigravityImage(size: CGFloat) -> NSImage {
        let side = max(1, size)
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let w = rect.width
            let h = rect.height
            let cx = rect.midX
            let bottom = rect.minY + h * 0.14
            let top = rect.minY + h * 0.84
            let halfWidth = w * 0.36
            let archHeight = top - bottom
            let strokeWidth = max(1.2, min(w, h) * 0.14)

            let arch = NSBezierPath()
            arch.move(to: NSPoint(x: cx - halfWidth, y: bottom))
            arch.curve(
                to: NSPoint(x: cx, y: top),
                controlPoint1: NSPoint(x: cx - halfWidth * 0.55, y: bottom + archHeight * 0.72),
                controlPoint2: NSPoint(x: cx - halfWidth * 0.18, y: top)
            )
            arch.curve(
                to: NSPoint(x: cx + halfWidth, y: bottom),
                controlPoint1: NSPoint(x: cx + halfWidth * 0.18, y: top),
                controlPoint2: NSPoint(x: cx + halfWidth * 0.55, y: bottom + archHeight * 0.72)
            )
            arch.lineWidth = strokeWidth
            arch.lineCapStyle = .round
            arch.lineJoinStyle = .round
            NSColor.black.setStroke()
            arch.stroke()

            let dotRadius = max(0.8, min(w, h) * 0.10)
            let dotRect = NSRect(
                x: cx - dotRadius,
                y: bottom + archHeight * 0.14 - dotRadius,
                width: dotRadius * 2,
                height: dotRadius * 2
            )
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
