// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

/// On-demand icon and thumbnail resolution for Menu Bar Tray items.
///
/// Never runs background capture timers or polling loops, preventing
/// WindowServer surface accumulation (#1037, #1038). Transient live captures
/// are bounded to `maxCacheEntries` (#804) and purged whenever the Ice Bar,
/// Search panel, or layout view closes.
final class MenuBarTrayCapture {
    /// Maximum cached live thumbnails retained during a single open panel session (#804).
    static let maxCacheEntries = 64

    /// Target icon point dimensions used across the Ice Bar and Search panels.
    private static let iconSize = NSSize(width: 18, height: 18)

    private static let cacheLock = NSLock()
    private static var transientCache: [String: NSImage] = [:]
    private static var cacheOrder: [String] = []

    /// Resolves a crisp SF Symbol (for macOS system items) or resized application
    /// icon (for third-party items) without requiring Screen Recording permission.
    static func appOrSymbolIcon(for item: MenuBarTrayItem, monochrome: Bool) -> NSImage {
        if item.isSystemItem {
            return symbolImage(named: item.symbolName,
                               accessibilityDescription: item.displayName)
        }

        if let rawAppIcon = resolveAppIcon(pid: item.pid, bundleIdentifier: item.bundleIdentifier) {
            let resized = resizeImage(rawAppIcon, to: iconSize)
            return monochrome ? monochromeImage(from: resized) : resized
        }

        return symbolImage(named: "app.dashed", accessibilityDescription: item.displayName)
    }

    /// Synchronous fast-path icon lookup.
    ///
    /// Returns a cached on-demand live thumbnail when `liveCaptureEnabled` is true
    /// and Screen Recording access is granted; otherwise immediately returns
    /// `appOrSymbolIcon(for:monochrome:)` without blocking or invoking WindowServer.
    static func icon(for item: MenuBarTrayItem, liveCaptureEnabled: Bool, monochrome: Bool) -> NSImage {
        guard liveCaptureEnabled, CGPreflightScreenCaptureAccess() else {
            return appOrSymbolIcon(for: item, monochrome: monochrome)
        }

        if let cached = cachedImage(for: item.id) {
            return monochrome ? monochromeImage(from: cached) : cached
        }

        return appOrSymbolIcon(for: item, monochrome: monochrome)
    }

    /// Synchronous batch icon resolution that prunes stale IDs not present in
    /// `items` and enforces the `maxCacheEntries` bound (#804).
    static func captureBatch(items: [MenuBarTrayItem],
                             liveCaptureEnabled: Bool,
                             monochrome: Bool) -> [String: NSImage] {
        let activeIDs = Set(items.map(\.id))
        pruneCache(keeping: activeIDs)

        var result: [String: NSImage] = [:]
        result.reserveCapacity(items.count)
        for item in items {
            result[item.id] = icon(for: item,
                                   liveCaptureEnabled: liveCaptureEnabled,
                                   monochrome: monochrome)
        }
        return result
    }

    /// Single-shot on-demand ScreenCaptureKit thumbnail capture for visible tray items.
    ///
    /// Performs at most one `SCShareableContent` enumeration per invocation, captures
    /// only uncached items with valid window IDs, rejects fully transparent frames
    /// (#967, #1019, #1039), and stops immediately if the calling task is cancelled.
    static func captureLiveThumbnailsAsync(for items: [MenuBarTrayItem],
                                           monochrome: Bool) async -> [String: NSImage] {
        guard CGPreflightScreenCaptureAccess(), !items.isEmpty else {
            return [:]
        }

        let activeIDs = Set(items.map(\.id))
        pruneCache(keeping: activeIDs)

        var captured: [String: NSImage] = [:]
        var pending: [MenuBarTrayItem] = []

        for item in items.prefix(maxCacheEntries) {
            if let existing = cachedImage(for: item.id) {
                captured[item.id] = monochrome ? monochromeImage(from: existing) : existing
                continue
            }
            let hasWindowID = item.windowID.map { $0 != kCGNullWindowID } ?? false
            let canMatchByGeometry = item.pid > 0 && (item.frame.width > 0 || item.frame.midX > 0)
            guard hasWindowID || canMatchByGeometry else {
                continue
            }
            pending.append(item)
        }

        guard !pending.isEmpty, !Task.isCancelled else {
            return captured
        }

        guard let shareable = try? await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: false
        ) else {
            return captured
        }

        guard !Task.isCancelled else {
            return captured
        }

        let windowsByID = Dictionary(
            shareable.windows.map { ($0.windowID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var claimedWindowIDs = Set(
            items.compactMap { item -> CGWindowID? in
                guard let wid = item.windowID, wid != kCGNullWindowID else { return nil }
                return wid
            }
        )

        for item in pending {
            guard !Task.isCancelled else { break }

            let resolvedWindow: SCWindow?
            if let windowID = item.windowID, windowID != kCGNullWindowID {
                resolvedWindow = windowsByID[windowID]
            } else {
                let matching = shareable.windows
                    .filter { candidate in
                        guard candidate.owningApplication?.processID == item.pid else {
                            return false
                        }
                        guard !claimedWindowIDs.contains(candidate.windowID) else {
                            return false
                        }
                        guard candidate.frame.width > 0,
                              candidate.frame.height > 0,
                              candidate.frame.height <= 48 else {
                            return false
                        }
                        return abs(candidate.frame.midX - item.frame.midX) <= 12.0
                    }
                    .min { lhs, rhs in
                        abs(lhs.frame.midX - item.frame.midX) < abs(rhs.frame.midX - item.frame.midX)
                    }
                if let matching {
                    claimedWindowIDs.insert(matching.windowID)
                }
                resolvedWindow = matching
            }

            guard let scWindow = resolvedWindow else { continue }
            guard scWindow.frame.width > 0, scWindow.frame.height > 0 else { continue }

            let scale: CGFloat = 2.0
            let configuration = SCStreamConfiguration()
            configuration.width = min(max(1, Int((scWindow.frame.width * scale).rounded())), 96)
            configuration.height = min(max(1, Int((scWindow.frame.height * scale).rounded())), 64)
            configuration.showsCursor = false
            configuration.scalesToFit = true

            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            guard let cgImage = try? await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: configuration
            ) else {
                continue
            }

            guard !Task.isCancelled else { break }

            // Reject fully transparent captures so callers fall back to crisp app/SF icons (#967, #1019, #1039).
            guard averageColor(of: cgImage) != nil else {
                continue
            }

            let fitted = fitCapturedImage(cgImage, targetSize: iconSize)
            storeCachedImage(fitted, for: item.id)
            captured[item.id] = monochrome ? monochromeImage(from: fitted) : fitted
        }

        return captured
    }

    /// Releases all transient live capture images immediately so CGImage backing
    /// stores are freed when the Ice Bar, Search panel, or layout UI closes.
    static func clearTransientCaptures() {
        cacheLock.lock()
        transientCache.removeAll(keepingCapacity: false)
        cacheOrder.removeAll(keepingCapacity: false)
        cacheLock.unlock()
    }

    /// Computes the alpha-weighted mean sRGB color from a 16x16 downscaled RGBA8 sample.
    ///
    /// Returns `nil` when total accumulated alpha falls below the visibility threshold
    /// (fully transparent image #967), preventing black or NaN results.
    static func averageColor(of image: CGImage) -> NSColor? {
        guard image.width > 0, image.height > 0 else { return nil }

        let sampleDimension = 16
        let pixelCount = sampleDimension * sampleDimension
        let bytesPerPixel = 4
        let bytesPerRow = sampleDimension * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: pixelCount * bytesPerPixel)

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

        let rendered: Bool = buffer.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: sampleDimension,
                      height: sampleDimension,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return false
            }
            context.interpolationQuality = .low
            context.clear(CGRect(x: 0, y: 0, width: sampleDimension, height: sampleDimension))
            context.draw(image, in: CGRect(x: 0, y: 0, width: sampleDimension, height: sampleDimension))
            return true
        }

        guard rendered else { return nil }

        var totalAlpha: Double = 0
        var sumR: Double = 0
        var sumG: Double = 0
        var sumB: Double = 0

        for index in stride(from: 0, to: buffer.count, by: bytesPerPixel) {
            let alpha = Double(buffer[index + 3]) / 255.0
            if alpha <= 0 { continue }
            // Premultiplied RGB values already represent straightColor * alpha.
            sumR += Double(buffer[index]) / 255.0
            sumG += Double(buffer[index + 1]) / 255.0
            sumB += Double(buffer[index + 2]) / 255.0
            totalAlpha += alpha
        }

        // Guard against fully transparent or near-invisible captures (#967).
        let alphaThreshold = 0.05
        guard totalAlpha >= alphaThreshold else { return nil }

        let meanR = min(1.0, max(0.0, sumR / totalAlpha))
        let meanG = min(1.0, max(0.0, sumG / totalAlpha))
        let meanB = min(1.0, max(0.0, sumB / totalAlpha))
        let meanAlpha = min(1.0, max(0.0, totalAlpha / Double(pixelCount)))

        guard meanR.isFinite, meanG.isFinite, meanB.isFinite, meanAlpha.isFinite else {
            return nil
        }

        return NSColor(
            srgbRed: CGFloat(meanR),
            green: CGFloat(meanG),
            blue: CGFloat(meanB),
            alpha: CGFloat(meanAlpha)
        )
    }

    // MARK: - Cache Helpers

    private static func cachedImage(for id: String) -> NSImage? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return transientCache[id]
    }

    private static func storeCachedImage(_ image: NSImage, for id: String) {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        if transientCache[id] != nil {
            cacheOrder.removeAll { $0 == id }
        }
        transientCache[id] = image
        cacheOrder.append(id)

        while cacheOrder.count > maxCacheEntries {
            let evicted = cacheOrder.removeFirst()
            transientCache.removeValue(forKey: evicted)
        }
    }

    private static func pruneCache(keeping activeIDs: Set<String>) {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        if !transientCache.isEmpty {
            let stale = transientCache.keys.filter { !activeIDs.contains($0) }
            for key in stale {
                transientCache.removeValue(forKey: key)
            }
            cacheOrder.removeAll { !activeIDs.contains($0) }
        }

        while cacheOrder.count > maxCacheEntries {
            let evicted = cacheOrder.removeFirst()
            transientCache.removeValue(forKey: evicted)
        }
    }

    // MARK: - Image Synthesis Helpers

    private static func resolveAppIcon(pid: pid_t, bundleIdentifier: String?) -> NSImage? {
        if pid > 0, let runningIcon = NSRunningApplication(processIdentifier: pid)?.icon {
            return runningIcon
        }
        if let bundleIdentifier, !bundleIdentifier.isEmpty,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: appURL.path)
        }
        return nil
    }

    private static func symbolImage(named symbolName: String,
                                    accessibilityDescription: String) -> NSImage {
        let fallbackName = "app.dashed"
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription)
            ?? NSImage(systemSymbolName: fallbackName, accessibilityDescription: accessibilityDescription)
            ?? NSImage(size: iconSize)

        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let configured = base.withSymbolConfiguration(config) ?? base
        configured.isTemplate = true
        return configured
    }

    private static func resizeImage(_ source: NSImage, to targetSize: NSSize) -> NSImage {
        let resized = NSImage(size: targetSize, flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .high
            source.draw(in: rect,
                        from: .zero,
                        operation: .sourceOver,
                        fraction: 1.0)
            return true
        }
        resized.isTemplate = source.isTemplate
        return resized
    }

    private static func fitCapturedImage(_ cgImage: CGImage, targetSize: NSSize) -> NSImage {
        let srcWidth = CGFloat(cgImage.width)
        let srcHeight = CGFloat(cgImage.height)
        guard srcWidth > 0, srcHeight > 0 else {
            return NSImage(size: targetSize)
        }

        let aspect = srcWidth / srcHeight
        var drawWidth = targetSize.width
        var drawHeight = targetSize.height
        if aspect > 1 {
            drawHeight = targetSize.width / aspect
        } else if aspect < 1 {
            drawWidth = targetSize.height * aspect
        }

        let drawRect = NSRect(
            x: (targetSize.width - drawWidth) / 2.0,
            y: (targetSize.height - drawHeight) / 2.0,
            width: drawWidth,
            height: drawHeight
        )

        let source = NSImage(cgImage: cgImage, size: NSSize(width: srcWidth, height: srcHeight))
        return NSImage(size: targetSize, flipped: false) { _ in
            NSGraphicsContext.current?.imageInterpolation = .high
            source.draw(in: drawRect,
                        from: .zero,
                        operation: .sourceOver,
                        fraction: 1.0)
            return true
        }
    }

    /// Converts an icon to a clean grayscale monochrome bitmap while preserving
    /// alpha and internal shape contrast (avoiding opaque solid-square artifacts).
    private static func monochromeImage(from source: NSImage) -> NSImage {
        if source.isTemplate {
            return source
        }

        let scale = 2
        let pixelWidth = max(1, Int((source.size.width * CGFloat(scale)).rounded()))
        let pixelHeight = max(1, Int((source.size.height * CGFloat(scale)).rounded()))
        let bytesPerPixel = 4
        let bytesPerRow = pixelWidth * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * bytesPerPixel)

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

        guard let cgSource = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return source
        }

        let outputCG: CGImage? = pixels.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: pixelWidth,
                      height: pixelHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return nil
            }

            context.interpolationQuality = .high
            context.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
            context.draw(cgSource, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

            let bytePtr = baseAddress.assumingMemoryBound(to: UInt8.self)
            let count = pixelWidth * pixelHeight * bytesPerPixel
            for offset in stride(from: 0, to: count, by: bytesPerPixel) {
                let r = Double(bytePtr[offset])
                let g = Double(bytePtr[offset + 1])
                let b = Double(bytePtr[offset + 2])
                let lum = UInt8(min(255, max(0, (0.2126 * r + 0.7152 * g + 0.0722 * b).rounded())))
                bytePtr[offset] = lum
                bytePtr[offset + 1] = lum
                bytePtr[offset + 2] = lum
            }

            return context.makeImage()
        }

        guard let outputCG else { return source }
        return NSImage(cgImage: outputCG, size: source.size)
    }
}
