// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Noctier Contributors

import AppKit
import SwiftUI

/// Renders crisp Retina documentation screenshots of live Noctier SwiftUI views
/// via the macOS WindowServer compositor when invoked with `--capture-docs <output-dir>`.
enum DocCaptureProbe {
    static func runIfRequestedAndExit() {
        guard let idx = CommandLine.arguments.firstIndex(of: "--capture-docs"),
              idx + 1 < CommandLine.arguments.count else { return }
        let outDir = URL(fileURLWithPath: CommandLine.arguments[idx + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.appearance = NSAppearance(named: .darkAqua)

        func snapshot<V: View>(_ view: V, size: CGSize, to filename: String) {
            let root = view
                .preferredColorScheme(.dark)
                .environment(\.colorScheme, .dark)
                .frame(width: size.width, height: size.height)
            let hosting = NSHostingView(rootView: root)
            hosting.frame = NSRect(origin: .zero, size: size)

            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.appearance = NSAppearance(named: .darkAqua)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = NSColor(calibratedRed: 0.11, green: 0.115, blue: 0.13, alpha: 1)
            window.contentView = hosting
            window.center()
            app.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)

            for _ in 0..<12 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.06))
                hosting.layoutSubtreeIfNeeded()
            }

            let target = outDir.appendingPathComponent(filename)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", target.path]
            try? p.run()
            p.waitUntilExit()
            print("CAPTURED \(target.path) (status=\(p.terminationStatus))")
            window.orderOut(nil)
        }

        let picker = MenuPanelFilePicker { nil }

        SettingsRouter.shared.page = .about
        snapshot(SettingsView(mediaFilePicker: picker), size: CGSize(width: 840, height: 600), to: "about-noctier.png")

        SettingsRouter.shared.page = .features
        snapshot(SettingsView(mediaFilePicker: picker), size: CGSize(width: 880, height: 640), to: "features-hub.png")

        SettingsRouter.shared.page = .menuBarTray
        snapshot(SettingsView(mediaFilePicker: picker), size: CGSize(width: 880, height: 640), to: "menubar-tray.png")

        SettingsRouter.shared.page = .notch
        snapshot(SettingsView(mediaFilePicker: picker), size: CGSize(width: 880, height: 640), to: "dynamic-island.png")

        snapshot(
            Form { PermissionsPortalSections(hub: FeatureStrings.hub(L10n.shared.language)) }
                .formStyle(.grouped)
                .padding(8),
            size: CGSize(width: 720, height: 580),
            to: "permissions.png"
        )

        snapshot(
            FeedbackView(initialKind: .bug, onClose: {}),
            size: CGSize(width: 620, height: 680),
            to: "feedback-github-issue.png"
        )

        exit(0)
    }
}
