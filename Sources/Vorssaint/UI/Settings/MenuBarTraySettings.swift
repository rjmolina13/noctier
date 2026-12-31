// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Native Settings page for Menu Bar Tray: engine selection, permissions,
/// conflict warnings, 3-tier drag-and-drop layout, Floating Ice Bar,
/// triggers/auto-rehide, hotkeys, toggle icon, and system spacing (#5287).
struct MenuBarTraySettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = MenuBarTrayService.shared
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage(DefaultsKey.menuBarTrayEnabled) private var enabled = false
    @AppStorage(DefaultsKey.menuBarTrayEngineMode) private var engineModeRaw = MenuBarTrayEngineMode.auto.rawValue
    @AppStorage(DefaultsKey.menuBarTrayUseIceBar) private var useIceBar = false
    @AppStorage(DefaultsKey.menuBarTrayIceBarLocation) private var iceBarLocationRaw = MenuBarIceBarLocation.dynamic.rawValue
    @AppStorage(DefaultsKey.menuBarTrayIceBarLiveCapture) private var iceBarLiveCapture = false
    @AppStorage(DefaultsKey.menuBarTrayIceBarMonochrome) private var iceBarMonochrome = false
    @AppStorage(DefaultsKey.menuBarTrayShowOnClick) private var showOnClick = false
    @AppStorage(DefaultsKey.menuBarTrayShowOnHover) private var showOnHover = false
    @AppStorage(DefaultsKey.menuBarTrayHoverDelay) private var hoverDelay = 0.35
    @AppStorage(DefaultsKey.menuBarTrayShowOnScroll) private var showOnScroll = false
    @AppStorage(DefaultsKey.menuBarTrayShowOnDoubleClick) private var showOnDoubleClick = false
    @AppStorage(DefaultsKey.menuBarTrayAutoRehide) private var autoRehide = false
    @AppStorage(DefaultsKey.menuBarTrayAutoRehideDelay) private var autoRehideDelay = 5.0
    @AppStorage(DefaultsKey.menuBarTrayRehideOnClickOutside) private var rehideOnClickOutside = true
    @AppStorage(DefaultsKey.menuBarTrayRehideOnAppSwitch) private var rehideOnAppSwitch = false
    @AppStorage(DefaultsKey.menuBarTrayHaptics) private var haptics = true
    @AppStorage(DefaultsKey.menuBarTrayAlwaysHiddenEnabled) private var alwaysHiddenEnabled = false
    @AppStorage(DefaultsKey.menuBarTrayToggleStyle) private var toggleStyleRaw = MenuBarTrayToggleStyle.chevron.rawValue
    @AppStorage(DefaultsKey.menuBarTrayCustomSymbol) private var customSymbol = ""
    @AppStorage(DefaultsKey.menuBarTrayCustomImagePath) private var customImagePath = ""
    @AppStorage(DefaultsKey.menuBarTraySystemSpacing) private var systemSpacing = -1
    @AppStorage(DefaultsKey.menuBarTraySystemSelectionPadding) private var systemSelectionPadding = -1
    @AppStorage(DefaultsKey.menuBarTraySpacingRefreshSystemIcons) private var spacingRefreshSystemIcons = true
    @AppStorage(DefaultsKey.menuBarTraySpacingRelaunchApps) private var spacingRelaunchApps = true

    @State private var targetedSection: MenuBarTraySection?
    @State private var targetedItemID: String?
    @State private var isApplyingSpacing = false
    @State private var spacingStatusMessage: String?
    @State private var spacingStatusIsError = false
    @State private var liveThumbnails: [String: NSImage] = [:]
    @State private var thumbnailCaptureTask: Task<Void, Never>?

    private var text: MenuBarTrayStrings { FeatureStrings.menuBarTray(l10n.language) }
    private var locale: Locale { l10n.language.formattingLocale() }

    private var engineMode: MenuBarTrayEngineMode {
        MenuBarTrayEngineMode(rawValue: engineModeRaw) ?? .auto
    }

    private var toggleStyle: MenuBarTrayToggleStyle {
        MenuBarTrayToggleStyle(rawValue: toggleStyleRaw) ?? .chevron
    }

    private var organizerModeAvailable: Bool {
        service.accessibilityGranted && engineMode != .dividersOnly
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                masterEnableCard
                compatibilityCard

                if enabled {
                    layoutEditorCard
                    iceBarCard
                    triggersCard
                    hotkeysAndIconCard
                    systemSpacingCard
                    MenuBarTrayAutomationSettings()
                    MenuBarAppearanceSettings()
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .toggleStyle(.switch)
        .onAppear {
            service.refreshPermissionsAndConflicts()
            service.refreshCatalog()
            refreshLiveThumbnailsIfNeeded()
        }
        .onChange(of: service.items) { _, _ in
            refreshLiveThumbnailsIfNeeded()
        }
        .onDisappear {
            thumbnailCaptureTask?.cancel()
            thumbnailCaptureTask = nil
            liveThumbnails = [:]
            MenuBarTrayCapture.clearTransientCaptures()
        }
    }

    // MARK: - Header & Master Toggle

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(text.pageTitle)
                .font(.title2.bold())
            Text(text.pageSubtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var masterEnableCard: some View {
        SettingsCard {
            SettingsRow(
                symbol: "menubar.rectangle",
                title: text.enableToggle,
                caption: text.enableCaption
            ) {
                Toggle(text.enableToggle, isOn: $enabled)
                    .labelsHidden()
                    .onChange(of: enabled) { _, _ in
                        service.syncConfiguration()
                    }
            }
        }
    }

    // MARK: - Permissions & Compatibility Card

    private var compatibilityCard: some View {
        SettingsCard(title: text.compatibilityCardTitle) {
            SettingsRow(
                symbol: "cpu",
                title: text.activeEngineLabel
            ) {
                engineStatusBadge
            }

            SettingsChoiceRow(
                symbol: "slider.horizontal.3",
                title: text.engineModeLabel,
                selection: $engineModeRaw
            ) {
                Text(text.engineModeAuto).tag(MenuBarTrayEngineMode.auto.rawValue)
                Text(text.engineModeDividersOnly).tag(MenuBarTrayEngineMode.dividersOnly.rawValue)
                Text(text.engineModeFullOrganizer).tag(MenuBarTrayEngineMode.fullOrganizer.rawValue)
            }
            .onChange(of: engineModeRaw) { _, _ in
                service.syncConfiguration()
            }

            Text(text.engineModeCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, settingsRowTextInset)

            Divider()

            accessibilityPermissionRow

            if iceBarLiveCapture || !service.screenRecordingGranted {
                Divider()
                screenRecordingPermissionRow
            }

            if !service.conflicts.isEmpty {
                conflictBanner
            }
        }
    }

    private var engineStatusBadge: some View {
        let isOrganizer = service.effectiveEngine == .organizer27 || service.effectiveEngine == .organizerLegacy
        let tint: Color = isOrganizer
            ? (colorScheme == .dark ? Color(red: 0.45, green: 0.88, blue: 0.58) : Color(red: 0.08, green: 0.45, blue: 0.22))
            : (colorScheme == .dark ? Color(red: 0.56, green: 0.78, blue: 1.0) : Color(red: 0.08, green: 0.35, blue: 0.68))

        return HStack(spacing: 6) {
            Image(systemName: isOrganizer ? "checkmark.seal.fill" : "rectangle.split.2x1")
                .font(.system(size: 11, weight: .semibold))
            Text(engineDisplayName(service.effectiveEngine))
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
        .overlay(
            Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1)
        )
    }

    private var accessibilityPermissionRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsRow(
                symbol: "accessibility",
                title: text.accessibilityTitle,
                caption: text.accessibilityCaption
            ) {
                permissionPill(granted: service.accessibilityGranted)
            }

            if !service.accessibilityGranted {
                HStack(spacing: 8) {
                    Button(text.requestPermission) {
                        service.requestAccessibilityPermission()
                    }
                    .controlSize(.small)

                    Button(text.openSystemSettings) {
                        service.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private var screenRecordingPermissionRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsRow(
                symbol: "rectangle.dashed.badge.record",
                title: text.screenRecordingTitle,
                caption: text.screenRecordingCaption
            ) {
                permissionPill(granted: service.screenRecordingGranted, optional: !iceBarLiveCapture)
            }

            if iceBarLiveCapture && !service.screenRecordingGranted {
                HStack(spacing: 8) {
                    Button(text.requestPermission) {
                        service.requestScreenRecordingPermission()
                    }
                    .controlSize(.small)

                    Button(text.openSystemSettings) {
                        service.openScreenRecordingSettings()
                    }
                    .controlSize(.small)
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
        .opacity(iceBarLiveCapture ? 1.0 : 0.85)
    }

    private func permissionPill(granted: Bool, optional: Bool = false) -> some View {
        let fg: Color
        if granted {
            fg = colorScheme == .dark ? Color(red: 0.45, green: 0.88, blue: 0.58) : Color(red: 0.08, green: 0.45, blue: 0.22)
        } else if optional {
            fg = .secondary
        } else {
            fg = accessibleAmberForeground
        }

        return HStack(spacing: 5) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
            Text(granted ? text.permissionGranted : text.permissionNotGranted)
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(fg.opacity(colorScheme == .dark ? 0.16 : 0.12), in: Capsule())
    }

    private var conflictBanner: some View {
        let names = service.conflicts.map(\.name).joined(separator: ", ")
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(accessibleAmberForeground)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(text.conflictBannerTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accessibleAmberForeground)
                Text(text.conflictBanner(names, locale: locale))
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            accessibleAmberForeground.opacity(colorScheme == .dark ? 0.14 : 0.10),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accessibleAmberForeground.opacity(0.42), lineWidth: 1)
        )
    }

    // MARK: - 3-Tier Drag-and-Drop Layout Card

    private var layoutEditorCard: some View {
        SettingsCard {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.layoutCardTitle)
                        .font(.headline)
                    Text(text.layoutCardCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button {
                    service.refreshCatalog()
                } label: {
                    Label(text.refreshItems, systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
            }

            SettingsRow(
                symbol: "eye.slash",
                title: text.alwaysHiddenEnabledToggle,
                caption: text.alwaysHiddenEnabledCaption
            ) {
                Toggle(text.alwaysHiddenEnabledToggle, isOn: $alwaysHiddenEnabled)
                    .labelsHidden()
                    .onChange(of: alwaysHiddenEnabled) { _, _ in
                        service.syncConfiguration()
                    }
            }

            if !organizerModeAvailable {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text(text.layoutEmptyDividerMode)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if !service.accessibilityGranted {
                        Button(text.requestPermission) {
                            service.requestAccessibilityPermission()
                        }
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .background(dropZoneFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(dropZoneBorder, lineWidth: 1)
                )
            }

            VStack(alignment: .leading, spacing: 10) {
                tierDropZone(
                    section: .alwaysShown,
                    title: text.sectionAlwaysShown,
                    symbol: "eye"
                )
                tierDropZone(
                    section: .hidden,
                    title: text.sectionHidden,
                    symbol: "chevron.left.square"
                )
                if alwaysHiddenEnabled {
                    tierDropZone(
                        section: .alwaysHidden,
                        title: text.sectionAlwaysHidden,
                        symbol: "eye.slash"
                    )
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(text.systemItemsNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tierDropZone(
        section: MenuBarTraySection,
        title: String,
        symbol: String
    ) -> some View {
        let sectionItems = service.items.filter { $0.section == section }
        let isTargeted = targetedSection == section

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(verbatim: "\(sectionItems.count)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(countBadgeFill, in: Capsule())
            }

            if sectionItems.isEmpty {
                Text(text.layoutEmptySection)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
            } else {
                let movableItems = sectionItems.filter { !$0.isPinnedByMacOS }
                HorizontalMenuBarStrip(itemCount: sectionItems.count) {
                    ForEach(sectionItems) { item in
                        let movableIndex = movableItems.firstIndex(where: { $0.id == item.id })
                        itemPill(
                            item,
                            in: section,
                            movableIndex: movableIndex,
                            movableCount: movableItems.count
                        )
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isTargeted ? Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10) : dropZoneFill,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isTargeted ? Color.accentColor : dropZoneBorder,
                    style: StrokeStyle(lineWidth: isTargeted ? 1.5 : 1)
                )
        )
        .dropDestination(for: String.self) { droppedIDs, _ in
            var handled = false
            for droppedID in droppedIDs {
                if let match = service.items.first(where: { $0.id == droppedID }),
                   !match.isPinnedByMacOS {
                    if match.id.hasPrefix("vorssaint:monitor") && section != .alwaysShown {
                        continue
                    }
                    service.moveItem(match, to: section)
                    handled = true
                }
            }
            return handled
        } isTargeted: { targeted in
            if targeted {
                targetedSection = section
            } else if targetedSection == section {
                targetedSection = nil
            }
        }
    }

    @ViewBuilder
    private func itemPill(
        _ item: MenuBarTrayItem,
        in section: MenuBarTraySection,
        movableIndex: Int?,
        movableCount: Int
    ) -> some View {
        let mixerText = FeatureStrings.mixer(l10n.language)
        let isVorssaintMonitor = item.id.hasPrefix("vorssaint:monitor")
        let isDropTarget = targetedItemID == item.id
        let iconImage = (iceBarLiveCapture ? liveThumbnails[item.id] : nil)
            ?? MenuBarTrayCapture.icon(for: item, liveCaptureEnabled: iceBarLiveCapture, monochrome: false)
        let pill = HStack(spacing: 6) {
            Image(nsImage: iconImage)
                .interpolation(.high)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 15, height: 15)

            Text(item.displayName)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 132, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .help(item.displayName)

            if item.isPinnedByMacOS {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .help(text.pinnedByMacOS)
                    .accessibilityLabel(text.pinnedByMacOS)
            } else {
                Menu {
                    if let movableIndex {
                        Button(mixerText.moveLeft) {
                            service.moveItemHorizontally(item, delta: -1)
                        }
                        .disabled(movableIndex <= 0)

                        Button(mixerText.moveRight) {
                            service.moveItemHorizontally(item, delta: 1)
                        }
                        .disabled(movableIndex >= movableCount - 1)

                        Divider()
                    }

                    Button(text.moveToAlwaysShown) {
                        service.moveItem(item, to: .alwaysShown)
                    }
                    .disabled(item.section == .alwaysShown)

                    if !isVorssaintMonitor {
                        Button(text.moveToHidden) {
                            service.moveItem(item, to: .hidden)
                        }
                        .disabled(item.section == .hidden)

                        if alwaysHiddenEnabled {
                            Button(text.moveToAlwaysHidden) {
                                service.moveItem(item, to: .alwaysHidden)
                            }
                            .disabled(item.section == .alwaysHidden)
                        }
                    }

                    Divider()

                    Button(text.activateItemAction) {
                        service.activateItem(item)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 16, height: 16)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(text.itemActionsMenu)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            isVorssaintMonitor
                ? Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10)
                : itemPillFill,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isDropTarget
                        ? Color.accentColor
                        : (isVorssaintMonitor ? Color.accentColor.opacity(0.42) : itemPillBorder),
                    lineWidth: isDropTarget ? 1.5 : 1
                )
        )
        .overlay(alignment: .leading) {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(width: 3, height: 22)
                    .offset(x: -4)
            }
        }

        if item.isPinnedByMacOS {
            pill
        } else {
            pill
                .draggable(item.id)
                .dropDestination(for: String.self) { droppedIDs, _ in
                    targetedItemID = nil
                    guard let droppedID = droppedIDs.first,
                          droppedID != item.id,
                          let dragged = service.items.first(where: { $0.id == droppedID }),
                          !dragged.isPinnedByMacOS,
                          let targetIndex = movableIndex else {
                        return false
                    }
                    if dragged.id.hasPrefix("vorssaint:monitor") && section != .alwaysShown {
                        return false
                    }
                    service.reorderItem(dragged, in: section, toIndex: targetIndex)
                    return true
                } isTargeted: { targeted in
                    if targeted {
                        targetedItemID = item.id
                    } else if targetedItemID == item.id {
                        targetedItemID = nil
                    }
                }
        }
    }

    // MARK: - Floating Ice Bar Card

    private var iceBarCard: some View {
        SettingsCard(title: text.iceBarCardTitle) {
            SettingsRow(
                symbol: "dock.arrow.down.rectangle",
                title: text.iceBarEnableToggle,
                caption: text.iceBarEnableCaption
            ) {
                Toggle(text.iceBarEnableToggle, isOn: $useIceBar)
                    .labelsHidden()
                    .onChange(of: useIceBar) { _, _ in
                        service.syncConfiguration()
                    }
            }

            if useIceBar {
                SettingsMenuRow(
                    symbol: "arrow.up.and.down.and.arrow.left.and.right",
                    title: text.iceBarLocationLabel,
                    selection: $iceBarLocationRaw
                ) {
                    Text(text.iceBarLocationDynamic).tag(MenuBarIceBarLocation.dynamic.rawValue)
                    Text(text.iceBarLocationLeft).tag(MenuBarIceBarLocation.leftOfScreen.rawValue)
                    Text(text.iceBarLocationRight).tag(MenuBarIceBarLocation.rightOfScreen.rawValue)
                    Text(text.iceBarLocationMouse).tag(MenuBarIceBarLocation.mousePointer.rawValue)
                    Text(text.iceBarLocationTrayIcon).tag(MenuBarIceBarLocation.trayIcon.rawValue)
                }

                SettingsRow(
                    symbol: "circle.lefthalf.filled",
                    title: text.iceBarMonochromeToggle,
                    caption: text.iceBarMonochromeCaption
                ) {
                    Toggle(text.iceBarMonochromeToggle, isOn: $iceBarMonochrome)
                        .labelsHidden()
                }

                SettingsRow(
                    symbol: "camera.viewfinder",
                    title: text.iceBarLiveCaptureToggle,
                    caption: text.iceBarLiveCaptureCaption
                ) {
                    Toggle(text.iceBarLiveCaptureToggle, isOn: $iceBarLiveCapture)
                        .labelsHidden()
                        .onChange(of: iceBarLiveCapture) { _, isOn in
                            if !isOn {
                                thumbnailCaptureTask?.cancel()
                                thumbnailCaptureTask = nil
                                liveThumbnails = [:]
                                MenuBarTrayCapture.clearTransientCaptures()
                            } else {
                                service.refreshPermissionsAndConflicts()
                                refreshLiveThumbnailsIfNeeded()
                            }
                        }
                }
            }
        }
    }

    // MARK: - Triggers & Auto-Rehide Card

    private var triggersCard: some View {
        SettingsCard(title: text.triggersCardTitle) {
            SettingsRow(
                symbol: "cursorarrow.click",
                title: text.showOnClickToggle,
                caption: text.showOnClickCaption
            ) {
                Toggle(text.showOnClickToggle, isOn: $showOnClick)
                    .labelsHidden()
                    .onChange(of: showOnClick) { _, _ in service.syncConfiguration() }
            }

            SettingsRow(
                symbol: "cursorarrow.motionlines",
                title: text.showOnHoverToggle,
                caption: text.showOnHoverCaption
            ) {
                Toggle(text.showOnHoverToggle, isOn: $showOnHover)
                    .labelsHidden()
                    .onChange(of: showOnHover) { _, _ in service.syncConfiguration() }
            }

            if showOnHover {
                SettingsRow(
                    symbol: "timer",
                    title: text.hoverDelayLabel
                ) {
                    HStack(spacing: 8) {
                        Slider(value: $hoverDelay, in: 0.1...1.5, step: 0.1)
                            .frame(width: 140)
                        Text(text.seconds(hoverDelay, locale: locale))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }

            SettingsRow(
                symbol: "arrow.up.arrow.down",
                title: text.showOnScrollToggle,
                caption: text.showOnScrollCaption
            ) {
                Toggle(text.showOnScrollToggle, isOn: $showOnScroll)
                    .labelsHidden()
                    .onChange(of: showOnScroll) { _, _ in service.syncConfiguration() }
            }

            SettingsRow(
                symbol: "cursorarrow.click.2",
                title: text.showOnDoubleClickToggle,
                caption: text.showOnDoubleClickCaption
            ) {
                Toggle(text.showOnDoubleClickToggle, isOn: $showOnDoubleClick)
                    .labelsHidden()
                    .onChange(of: showOnDoubleClick) { _, _ in service.syncConfiguration() }
            }

            SettingsRow(
                symbol: "hand.tap",
                title: text.hapticsToggle,
                caption: text.hapticsCaption
            ) {
                Toggle(text.hapticsToggle, isOn: $haptics)
                    .labelsHidden()
            }

            Divider()

            SettingsRow(
                symbol: "clock.arrow.circlepath",
                title: text.autoRehideToggle,
                caption: text.autoRehideCaption
            ) {
                Toggle(text.autoRehideToggle, isOn: $autoRehide)
                    .labelsHidden()
                    .onChange(of: autoRehide) { _, _ in service.syncConfiguration() }
            }

            if autoRehide {
                SettingsRow(
                    symbol: "hourglass",
                    title: text.autoRehideDelayLabel
                ) {
                    HStack(spacing: 8) {
                        Slider(value: $autoRehideDelay, in: 2.0...30.0, step: 1.0)
                            .frame(width: 140)
                        Text(text.seconds(autoRehideDelay, locale: locale))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }

            SettingsRow(
                symbol: "rectangle.portrait.and.arrow.right",
                title: text.rehideOnClickOutsideToggle,
                caption: text.rehideOnClickOutsideCaption
            ) {
                Toggle(text.rehideOnClickOutsideToggle, isOn: $rehideOnClickOutside)
                    .labelsHidden()
                    .onChange(of: rehideOnClickOutside) { _, _ in service.syncConfiguration() }
            }

            SettingsRow(
                symbol: "macwindow.on.rectangle",
                title: text.rehideOnAppSwitchToggle,
                caption: text.rehideOnAppSwitchCaption
            ) {
                Toggle(text.rehideOnAppSwitchToggle, isOn: $rehideOnAppSwitch)
                    .labelsHidden()
                    .onChange(of: rehideOnAppSwitch) { _, _ in service.syncConfiguration() }
            }
        }
    }

    // MARK: - Hotkeys & Toggle Icon Card

    private var hotkeysAndIconCard: some View {
        SettingsCard(title: text.hotkeysIconCardTitle) {
            ShortcutPreferenceRow(
                role: .menuBarTrayToggle,
                isEnabled: enabled,
                label: text.toggleShortcutLabel,
                symbolName: "menubar.arrow.up.rectangle"
            ) {
                service.syncHotkeys()
            }

            ShortcutPreferenceRow(
                role: .menuBarTraySearch,
                isEnabled: enabled,
                label: text.searchShortcutLabel,
                symbolName: "magnifyingglass"
            ) {
                service.syncHotkeys()
            }

            Divider()

            SettingsMenuRow(
                symbol: "paintbrush",
                title: text.toggleStyleLabel,
                selection: $toggleStyleRaw
            ) {
                Text(text.toggleStyleChevron).tag(MenuBarTrayToggleStyle.chevron.rawValue)
                Text(text.toggleStyleDots).tag(MenuBarTrayToggleStyle.dots.rawValue)
                Text(text.toggleStyleLines).tag(MenuBarTrayToggleStyle.lines.rawValue)
                Text(text.toggleStyleGrid).tag(MenuBarTrayToggleStyle.grid.rawValue)
                Text(text.toggleStyleTray).tag(MenuBarTrayToggleStyle.tray.rawValue)
                Text(text.toggleStyleCustomSymbol).tag(MenuBarTrayToggleStyle.customSymbol.rawValue)
                Text(text.toggleStyleCustomImage).tag(MenuBarTrayToggleStyle.customImage.rawValue)
            }
            .onChange(of: toggleStyleRaw) { _, _ in
                service.syncConfiguration()
            }

            if toggleStyle == .customSymbol {
                SettingsRow(
                    symbol: "character.textbox",
                    title: text.customSymbolLabel
                ) {
                    HStack(spacing: 8) {
                        if let preview = NSImage(
                            systemSymbolName: customSymbol.trimmingCharacters(in: .whitespacesAndNewlines),
                            accessibilityDescription: nil
                        ) {
                            Image(nsImage: preview)
                                .frame(width: 18, height: 18)
                        }
                        TextField(text.customSymbolPlaceholder, text: $customSymbol)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                            .onChange(of: customSymbol) { _, _ in
                                service.syncConfiguration()
                            }
                    }
                }
            }

            if toggleStyle == .customImage {
                SettingsRow(
                    symbol: "photo",
                    title: text.customImageLabel,
                    caption: customImagePath.isEmpty ? nil : (customImagePath as NSString).lastPathComponent
                ) {
                    HStack(spacing: 8) {
                        if let preview = MenuBarTrayToggleItem.loadSanitizedTemplateImage(atPath: customImagePath) {
                            Image(nsImage: preview)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 18, height: 18)
                        }
                        Button(text.chooseImage) {
                            pickCustomImage()
                        }
                        .controlSize(.small)

                        if !customImagePath.isEmpty {
                            Button(text.clearImage) {
                                customImagePath = ""
                                service.syncConfiguration()
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    // MARK: - System Icon Spacing Card (#5287)

    private var activeSpacingPreset: SystemMenuBarSpacingService.SpacingPreset? {
        let current = SystemMenuBarSpacingService.Configuration(
            spacing: systemSpacing >= 0 ? systemSpacing : nil,
            selectionPadding: systemSelectionPadding >= 0 ? systemSelectionPadding : nil
        )
        return SystemMenuBarSpacingService.SpacingPreset.matching(current)
    }

    private var systemSpacingCard: some View {
        SettingsCard(title: text.spacingCardTitle) {
            Text(text.spacingCardCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SettingsRow(
                    symbol: "square.grid.2x2",
                    title: text.spacingPresetsLabel
                ) {
                    EmptyView()
                }

                HStack(spacing: 6) {
                    ForEach(SystemMenuBarSpacingService.SpacingPreset.allCases, id: \.self) { preset in
                        let isSelected = activeSpacingPreset == preset
                        Button {
                            systemSpacing = preset.configuration.spacing ?? -1
                            systemSelectionPadding = preset.configuration.selectionPadding ?? -1
                        } label: {
                            Text(presetLabel(preset))
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    isSelected
                                        ? Color.accentColor.opacity(colorScheme == .dark ? 0.28 : 0.16)
                                        : itemPillFill,
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? Color.accentColor : itemPillBorder,
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }

            SettingsRow(
                symbol: "arrow.left.and.right",
                title: text.iconSpacingLabel
            ) {
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(max(-1, min(24, systemSpacing))) },
                            set: { systemSpacing = Int($0.rounded()) }
                        ),
                        in: -1...24,
                        step: 1
                    )
                    .frame(width: 160)
                    Text(spacingValueLabel(systemSpacing))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 60, alignment: .trailing)
                }
            }

            SettingsRow(
                symbol: "rectangle.inset.filled",
                title: text.selectionPaddingLabel
            ) {
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(max(-1, min(24, systemSelectionPadding))) },
                            set: { systemSelectionPadding = Int($0.rounded()) }
                        ),
                        in: -1...24,
                        step: 1
                    )
                    .frame(width: 160)
                    Text(spacingValueLabel(systemSelectionPadding))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 60, alignment: .trailing)
                }
            }

            Divider()

            SettingsRow(
                symbol: "menubar.dock.rectangle",
                title: text.refreshSystemIconsToggle,
                caption: text.refreshSystemIconsCaption
            ) {
                Toggle(text.refreshSystemIconsToggle, isOn: $spacingRefreshSystemIcons)
                    .labelsHidden()
            }

            SettingsRow(
                symbol: "arrow.triangle.2.circlepath",
                title: text.relaunchAccessoryAppsToggle,
                caption: text.relaunchAccessoryAppsCaption
            ) {
                Toggle(text.relaunchAccessoryAppsToggle, isOn: $spacingRelaunchApps)
                    .labelsHidden()
            }

            HStack(spacing: 10) {
                Button(text.applySpacingButton) {
                    applySpacing()
                }
                .disabled(isApplyingSpacing)

                Button(text.resetSpacingButton) {
                    resetSpacing()
                }
                .disabled(isApplyingSpacing)

                Button(text.relaunchVorssaintButton) {
                    FeatureRuntime.shared.relaunchApp()
                }
                .disabled(isApplyingSpacing)

                if isApplyingSpacing {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text(text.spacingRegularAppsNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let spacingStatusMessage {
                Text(spacingStatusMessage)
                    .font(.caption)
                    .foregroundStyle(spacingStatusIsError ? accessibleAmberForeground : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Actions & Visual Tokens

    private func refreshLiveThumbnailsIfNeeded() {
        thumbnailCaptureTask?.cancel()
        thumbnailCaptureTask = nil

        guard iceBarLiveCapture, service.screenRecordingGranted, !service.items.isEmpty else {
            liveThumbnails = [:]
            return
        }

        let snapshot = service.items
        thumbnailCaptureTask = Task { @MainActor in
            let captured = await MenuBarTrayCapture.captureLiveThumbnailsAsync(
                for: snapshot,
                monochrome: false
            )
            guard !Task.isCancelled else { return }
            liveThumbnails = captured
        }
    }

    private func presetLabel(_ preset: SystemMenuBarSpacingService.SpacingPreset) -> String {
        switch preset {
        case .ultraCompact:
            return text.spacingPresetUltraCompact
        case .compact:
            return text.spacingPresetCompact
        case .balanced:
            return text.spacingPresetBalanced
        case .macOSDefault:
            return text.spacingPresetDefault
        }
    }

    private func pickCustomImage() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .pdf, .icns, .svg]
        if panel.runModal() == .OK, let url = panel.url {
            customImagePath = url.path
            service.syncConfiguration()
        }
    }

    private func applySpacing() {
        isApplyingSpacing = true
        spacingStatusMessage = nil
        let targetSpacing = systemSpacing >= 0 ? systemSpacing : nil
        let targetPadding = systemSelectionPadding >= 0 ? systemSelectionPadding : nil
        service.applySystemSpacing(
            spacing: targetSpacing,
            selectionPadding: targetPadding,
            refreshSystemIcons: spacingRefreshSystemIcons,
            relaunchApps: spacingRelaunchApps
        ) { report in
            isApplyingSpacing = false
            spacingStatusIsError = !report.succeeded
            spacingStatusMessage = report.succeeded
                ? text.spacingAppliedFull(
                    systemBars: report.refreshedSystemDaemons.count,
                    helperApps: report.relaunchedAppCount,
                    locale: locale
                )
                : text.spacingFailed
        }
    }

    private func resetSpacing() {
        isApplyingSpacing = true
        spacingStatusMessage = nil
        systemSpacing = -1
        systemSelectionPadding = -1
        service.resetSystemSpacing(
            refreshSystemIcons: spacingRefreshSystemIcons,
            relaunchApps: spacingRelaunchApps
        ) { report in
            isApplyingSpacing = false
            spacingStatusIsError = !report.succeeded
            if report.succeeded {
                spacingStatusMessage = report.refreshedSystemDaemons.isEmpty
                    ? text.spacingReset(report.relaunchedAppCount, locale: locale)
                    : text.spacingAppliedFull(
                        systemBars: report.refreshedSystemDaemons.count,
                        helperApps: report.relaunchedAppCount,
                        locale: locale
                    )
            } else {
                spacingStatusMessage = text.spacingFailed
            }
        }
    }

    private func spacingValueLabel(_ rawValue: Int) -> String {
        if rawValue < 0 {
            return text.spacingDefaultValue
        }
        return text.points(rawValue, locale: locale)
    }

    private func engineDisplayName(_ engine: MenuBarTrayEffectiveEngine) -> String {
        switch engine {
        case .dividersLegacy:
            return text.engineDividersLegacy
        case .dividersBounded27:
            return text.engineDividersBounded27
        case .organizer27:
            return text.engineOrganizer27
        case .organizerLegacy:
            return text.engineOrganizerLegacy
        }
    }

    // Accessible high-contrast semantic surfaces (#972, #942).
    private var accessibleAmberForeground: Color {
        colorScheme == .dark
            ? Color(red: 1.0, green: 0.80, blue: 0.35)
            : Color(red: 0.54, green: 0.29, blue: 0.0)
    }

    private var dropZoneFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.03)
    }

    private var dropZoneBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color.black.opacity(0.14)
    }

    private var itemPillFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color.white
    }

    private var itemPillBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.20)
            : Color.black.opacity(0.14)
    }

    private var countBadgeFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.12)
            : Color.black.opacity(0.08)
    }
}

// MARK: - Horizontal Scrollable Strip (Mouse Wheel, Trackpad, and Manual Buttons)

private final class HorizontalStripScrollController: ObservableObject {
    @Published var canScrollLeft = false
    @Published var canScrollRight = false

    weak var scrollView: NSScrollView?
    private var boundsObserver: NSObjectProtocol?
    private var frameObserver: NSObjectProtocol?
    private var wheelMonitor: Any?

    deinit {
        detach()
    }

    func attach(to scrollView: NSScrollView) {
        if self.scrollView === scrollView {
            updateScrollBounds()
            return
        }
        detach()
        self.scrollView = scrollView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        if let docView = scrollView.documentView {
            docView.postsFrameChangedNotifications = true
        }

        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            self?.updateScrollBounds()
        }

        frameObserver = NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            self?.updateScrollBounds()
        }

        wheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return self.handleScrollWheel(event)
        }

        DispatchQueue.main.async { [weak self] in
            self?.updateScrollBounds()
        }
    }

    func detach() {
        if let observer = boundsObserver {
            NotificationCenter.default.removeObserver(observer)
            boundsObserver = nil
        }
        if let observer = frameObserver {
            NotificationCenter.default.removeObserver(observer)
            frameObserver = nil
        }
        if let monitor = wheelMonitor {
            NSEvent.removeMonitor(monitor)
            wheelMonitor = nil
        }
        scrollView = nil
    }

    func updateScrollBounds() {
        guard let scrollView, let docView = scrollView.documentView else {
            if canScrollLeft { canScrollLeft = false }
            if canScrollRight { canScrollRight = false }
            return
        }

        let clipWidth = scrollView.contentView.bounds.width
        let docWidth = docView.frame.width
        let maxOffset = max(0, docWidth - clipWidth)
        let currentX = scrollView.contentView.bounds.origin.x

        let nextLeft = maxOffset > 2 && currentX > 1
        let nextRight = maxOffset > 2 && currentX < (maxOffset - 1)
        if canScrollLeft != nextLeft { canScrollLeft = nextLeft }
        if canScrollRight != nextRight { canScrollRight = nextRight }
    }

    func scrollBy(_ deltaX: CGFloat, animated: Bool = true) {
        guard let scrollView, let docView = scrollView.documentView else { return }
        let clipView = scrollView.contentView
        let maxOffset = max(0, docView.frame.width - clipView.bounds.width)
        guard maxOffset > 1 else { return }

        let targetX = min(max(0, clipView.bounds.origin.x + deltaX), maxOffset)
        let targetOrigin = NSPoint(x: targetX, y: clipView.bounds.origin.y)

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                clipView.animator().setBoundsOrigin(targetOrigin)
            } completionHandler: { [weak self] in
                DispatchQueue.main.async {
                    self?.scrollView?.reflectScrolledClipView(clipView)
                    self?.updateScrollBounds()
                }
            }
        } else {
            clipView.setBoundsOrigin(targetOrigin)
            scrollView.reflectScrolledClipView(clipView)
            updateScrollBounds()
        }
    }

    private func handleScrollWheel(_ event: NSEvent) -> NSEvent? {
        guard let scrollView,
              let window = scrollView.window,
              event.window === window,
              let docView = scrollView.documentView else {
            return event
        }

        let maxOffset = docView.frame.width - scrollView.contentView.bounds.width
        guard maxOffset > 2 else { return event }

        let locationInStrip = scrollView.convert(event.locationInWindow, from: nil)
        guard scrollView.bounds.contains(locationInStrip) else {
            return event
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        // Trackpad horizontal gestures scroll natively; mouse wheels and vertical drags
        // over the strip translate cleanly into horizontal scrolling.
        let horizontalDelta: CGFloat
        if abs(dx) >= abs(dy) && abs(dx) > 0.01 {
            horizontalDelta = event.hasPreciseScrollingDeltas ? -dx : -dx * 12
        } else if abs(dy) > 0.01 {
            horizontalDelta = event.hasPreciseScrollingDeltas ? -dy : -dy * 12
        } else {
            return event
        }

        let currentX = scrollView.contentView.bounds.origin.x
        let atStartGoingLeft = horizontalDelta < 0 && currentX <= 0.5
        let atEndGoingRight = horizontalDelta > 0 && currentX >= maxOffset - 0.5
        if atStartGoingLeft || atEndGoingRight {
            // Let vertical mouse wheel bubble to the outer Settings ScrollView only at edges
            // when the user is scrolling vertically; consume horizontal swipes to prevent bounce.
            return abs(dx) >= abs(dy) ? nil : event
        }

        scrollBy(horizontalDelta, animated: false)
        return nil
    }
}

private struct HorizontalScrollBridge: NSViewRepresentable {
    let controller: HorizontalStripScrollController
    let itemCount: Int

    func makeNSView(context: Context) -> BridgeView {
        let view = BridgeView()
        view.controller = controller
        return view
    }

    func updateNSView(_ nsView: BridgeView, context: Context) {
        nsView.controller = controller
        nsView.attachToEnclosingScrollView()
        DispatchQueue.main.async {
            controller.updateScrollBounds()
        }
    }

    final class BridgeView: NSView {
        weak var controller: HorizontalStripScrollController?

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            attachToEnclosingScrollView()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attachToEnclosingScrollView()
        }

        override func layout() {
            super.layout()
            controller?.updateScrollBounds()
        }

        func attachToEnclosingScrollView() {
            var cursor: NSView? = superview
            while let current = cursor {
                if let scrollView = current as? NSScrollView {
                    controller?.attach(to: scrollView)
                    return
                }
                cursor = current.superview
            }
        }
    }
}

private struct HorizontalMenuBarStrip<Content: View>: View {
    let itemCount: Int
    @ViewBuilder let content: Content

    @StateObject private var controller = HorizontalStripScrollController()
    @Environment(\.colorScheme) private var colorScheme

    private var hasOverflow: Bool {
        controller.canScrollLeft || controller.canScrollRight
    }

    var body: some View {
        HStack(spacing: 6) {
            if hasOverflow {
                scrollStepButton(
                    systemName: "chevron.left",
                    enabled: controller.canScrollLeft
                ) {
                    controller.scrollBy(-180)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    content
                }
                .padding(.vertical, 2)
                .background(
                    HorizontalScrollBridge(controller: controller, itemCount: itemCount)
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if hasOverflow {
                scrollStepButton(
                    systemName: "chevron.right",
                    enabled: controller.canScrollRight
                ) {
                    controller.scrollBy(180)
                }
            }
        }
        .onDisappear {
            controller.detach()
        }
    }

    private func scrollStepButton(
        systemName: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.45))
                .frame(width: 24, height: 28)
                .background(
                    (colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.05)),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
