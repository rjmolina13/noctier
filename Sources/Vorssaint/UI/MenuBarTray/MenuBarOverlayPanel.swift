// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

/// Non-interactive AppKit overlay panel placed cleanly behind menu bar status icons
/// to render tint, gradient, rounded/split shapes, borders, and drop shadows.
final class MenuBarOverlayPanel: NSPanel {
    static let shadowBleedHeight: CGFloat = 10.0

    private let canvasView = MenuBarOverlayCanvasView()

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        contentView = canvasView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func apply(config: MenuBarAppearanceConfig, geometry: MenuBarOverlayGeometry) {
        let barFrame = geometry.barFrame
        guard !barFrame.isEmpty else {
            orderOut(nil)
            return
        }

        let extraBottom = config.shadowEnabled ? Self.shadowBleedHeight : 0
        let windowFrame = CGRect(
            x: barFrame.minX,
            y: barFrame.minY - extraBottom,
            width: barFrame.width,
            height: barFrame.height + extraBottom
        )

        if frame != windowFrame {
            setFrame(windowFrame, display: false)
        }

        canvasView.frame = CGRect(origin: .zero, size: windowFrame.size)
        canvasView.update(config: config, geometry: geometry, windowOrigin: windowFrame.origin)
        orderFrontRegardless()
    }
}

/// Custom AppKit view rendering the Menu Bar Appearance fill, shape, border, and bottom drop shadow.
final class MenuBarOverlayCanvasView: NSView {
    private var config = MenuBarAppearanceConfig()
    private var geometry = MenuBarOverlayGeometry(
        barFrame: .zero,
        leftSegment: nil,
        rightSegment: nil,
        bottomLeftCorner: nil,
        bottomRightCorner: nil
    )
    private var windowOrigin: CGPoint = .zero

    override var isOpaque: Bool { false }

    func update(
        config: MenuBarAppearanceConfig,
        geometry: MenuBarOverlayGeometry,
        windowOrigin: CGPoint
    ) {
        self.config = config
        self.geometry = geometry
        self.windowOrigin = windowOrigin
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        let localBar = CGRect(
            x: geometry.barFrame.minX - windowOrigin.x,
            y: geometry.barFrame.minY - windowOrigin.y,
            width: geometry.barFrame.width,
            height: geometry.barFrame.height
        )
        guard !localBar.isEmpty else { return }

        let targetRects = resolvedShapeRects(localBar: localBar)
        guard !targetRects.isEmpty else { return }

        let radius = clampedCornerRadius(for: localBar)

        if config.shadowEnabled {
            drawDropShadow(in: context, rects: targetRects, radius: radius)
        }

        if config.tintEnabled {
            drawTint(in: context, rects: targetRects, fullSpan: localBar, radius: radius)
        }

        if config.borderEnabled {
            drawBorder(in: context, rects: targetRects, radius: radius)
        }
    }

    private func resolvedShapeRects(localBar: CGRect) -> [CGRect] {
        switch config.shape {
        case .none:
            return [localBar]
        case .fullRounded:
            let insetX: CGFloat = min(4, localBar.width * 0.05)
            let insetY: CGFloat = 2
            let rect = localBar.insetBy(dx: insetX, dy: insetY)
            return rect.isEmpty ? [] : [rect]
        case .split:
            var rects: [CGRect] = []
            for segment in [geometry.leftSegment, geometry.rightSegment].compactMap({ $0 }) {
                let local = CGRect(
                    x: segment.minX - windowOrigin.x,
                    y: segment.minY - windowOrigin.y,
                    width: segment.width,
                    height: segment.height
                ).insetBy(dx: 0, dy: 2)
                if !local.isEmpty {
                    rects.append(local)
                }
            }
            return rects
        }
    }

    private func clampedCornerRadius(for localBar: CGRect) -> CGFloat {
        guard config.shape != .none else { return 0 }
        let requested = CGFloat(config.cornerRadius)
        let maxAllowed = max(0, (localBar.height - 4) / 2.0)
        return min(max(0, requested), maxAllowed)
    }

    private func makePath(for rect: CGRect, radius: CGFloat) -> CGPath {
        if radius <= 0.5 || config.shape == .none {
            return CGPath(rect: rect, transform: nil)
        }
        let safeRadius = min(radius, min(rect.width, rect.height) / 2.0)
        return CGPath(roundedRect: rect, cornerWidth: safeRadius, cornerHeight: safeRadius, transform: nil)
    }

    private func drawDropShadow(in context: CGContext, rects: [CGRect], radius: CGFloat) {
        let shadowHeight = min(MenuBarOverlayPanel.shadowBleedHeight, max(0, bounds.height))
        guard shadowHeight > 0 else { return }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let topColor = NSColor.black.withAlphaComponent(0.24).cgColor
        let bottomColor = NSColor.black.withAlphaComponent(0.0).cgColor
        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [topColor, bottomColor] as CFArray,
            locations: [0.0, 1.0]
        ) else {
            return
        }

        for rect in rects {
            let stripRect = CGRect(
                x: rect.minX + (config.shape == .none ? 0 : radius * 0.4),
                y: max(0, rect.minY - shadowHeight),
                width: max(0, rect.width - (config.shape == .none ? 0 : radius * 0.8)),
                height: min(shadowHeight, rect.minY)
            )
            guard !stripRect.isEmpty else { continue }

            context.saveGState()
            context.clip(to: stripRect)
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: stripRect.midX, y: stripRect.maxY),
                end: CGPoint(x: stripRect.midX, y: stripRect.minY),
                options: []
            )
            context.restoreGState()
        }
    }

    private func drawTint(
        in context: CGContext,
        rects: [CGRect],
        fullSpan: CGRect,
        radius: CGFloat
    ) {
        let opacity = min(max(config.tintOpacity, MenuBarAppearanceConfig.tintOpacityRange.lowerBound),
                          MenuBarAppearanceConfig.tintOpacityRange.upperBound)
        guard opacity > 0.001 else { return }

        let startHex = MenuBarHexColor.parse(config.tintHex)
            ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultTintHex)
            ?? MenuBarHexColor(r: 0.11, g: 0.11, b: 0.12)
        let startColor = startHex.nsColor.withAlphaComponent(opacity).cgColor

        switch config.tintKind {
        case .solid:
            context.saveGState()
            context.setFillColor(startColor)
            for rect in rects {
                context.addPath(makePath(for: rect, radius: radius))
            }
            context.fillPath()
            context.restoreGState()

        case .gradient:
            let endHex = MenuBarHexColor.parse(config.tintEndHex)
                ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultTintEndHex)
                ?? startHex
            let endColor = endHex.nsColor.withAlphaComponent(opacity).cgColor
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let gradient = CGGradient(
                colorsSpace: colorSpace,
                colors: [startColor, endColor] as CFArray,
                locations: [0.0, 1.0]
            ) else {
                return
            }

            for rect in rects {
                context.saveGState()
                context.addPath(makePath(for: rect, radius: radius))
                context.clip()
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: fullSpan.minX, y: rect.midY),
                    end: CGPoint(x: fullSpan.maxX, y: rect.midY),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
                context.restoreGState()
            }
        }
    }

    private func drawBorder(in context: CGContext, rects: [CGRect], radius: CGFloat) {
        let lineWidth = CGFloat(min(max(config.borderWidth, MenuBarAppearanceConfig.borderWidthRange.lowerBound),
                                    MenuBarAppearanceConfig.borderWidthRange.upperBound))
        let borderHex = MenuBarHexColor.parse(config.borderHex)
            ?? MenuBarHexColor.parse(MenuBarAppearanceConfig.defaultBorderHex)
            ?? MenuBarHexColor(r: 1.0, g: 1.0, b: 1.0)
        let strokeColor = borderHex.nsColor.withAlphaComponent(0.75).cgColor

        context.saveGState()
        context.setStrokeColor(strokeColor)
        context.setLineWidth(lineWidth)

        if config.shape == .none {
            for rect in rects {
                let y = rect.minY + (lineWidth / 2.0)
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            context.strokePath()
        } else {
            let half = lineWidth / 2.0
            for rect in rects {
                let strokeRect = rect.insetBy(dx: half, dy: half)
                guard !strokeRect.isEmpty else { continue }
                let innerRadius = max(0, radius - half)
                context.addPath(makePath(for: strokeRect, radius: innerRadius))
            }
            context.strokePath()
        }

        context.restoreGState()
    }
}

/// Non-interactive AppKit overlay panel drawing crisp black concave quarter-circle corner masks
/// at the bottom-left and bottom-right corners of a display (#960).
final class MenuBarScreenCornerOverlay: NSPanel {
    private let maskView = MenuBarScreenCornerMaskView()

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .statusBar
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        contentView = maskView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func apply(bottomLeft: CGRect?, bottomRight: CGRect?) {
        guard let left = bottomLeft, let right = bottomRight, !left.isEmpty, !right.isEmpty else {
            orderOut(nil)
            return
        }

        let unionFrame = left.union(right)
        guard !unionFrame.isEmpty else {
            orderOut(nil)
            return
        }

        if frame != unionFrame {
            setFrame(unionFrame, display: false)
        }

        maskView.frame = CGRect(origin: .zero, size: unionFrame.size)
        maskView.update(radius: min(left.width, left.height))
        orderFrontRegardless()
    }
}

private final class MenuBarScreenCornerMaskView: NSView {
    private var radius: CGFloat = 0

    override var isOpaque: Bool { false }

    func update(radius: CGFloat) {
        self.radius = max(0, radius)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        let r = min(radius, min(bounds.width / 2.0, bounds.height))
        guard r > 0.5 else { return }

        context.saveGState()
        context.setFillColor(NSColor.black.cgColor)

        // Bottom-left concave quarter-circle spandrel.
        let leftPath = CGMutablePath()
        leftPath.move(to: CGPoint(x: 0, y: 0))
        leftPath.addLine(to: CGPoint(x: 0, y: r))
        leftPath.addArc(
            center: CGPoint(x: r, y: r),
            radius: r,
            startAngle: .pi,
            endAngle: 1.5 * .pi,
            clockwise: false
        )
        leftPath.closeSubpath()
        context.addPath(leftPath)
        context.fillPath()

        // Bottom-right concave quarter-circle spandrel.
        let w = bounds.width
        let rightPath = CGMutablePath()
        rightPath.move(to: CGPoint(x: w, y: 0))
        rightPath.addLine(to: CGPoint(x: w - r, y: 0))
        rightPath.addArc(
            center: CGPoint(x: w - r, y: r),
            radius: r,
            startAngle: 1.5 * .pi,
            endAngle: 2.0 * .pi,
            clockwise: false
        )
        rightPath.closeSubpath()
        context.addPath(rightPath)
        context.fillPath()

        context.restoreGState()
    }
}
