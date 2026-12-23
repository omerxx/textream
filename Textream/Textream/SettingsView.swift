//
//  SettingsView.swift
//  Textream
//
//  Created by Fatih Kadir Akın on 8.02.2026.
//

import SwiftUI
import AppKit
import Speech
import Combine
import CoreImage.CIFilterBuiltins

// MARK: - Settings Tabs

enum SettingsTab: String, CaseIterable, Identifiable {
    case typography, appearance, guidance, reading, teleprompter, external, browser, director

    var id: String { rawValue }

    var label: String {
        switch self {
        case .typography: return "Typography & Layout"
        case .appearance: return "Appearance"
        case .guidance:   return "Guidance"
        case .reading:    return "Reading"
        case .teleprompter: return "Teleprompter"
        case .external:   return "External"
        case .browser:    return "Remote"
        case .director:   return "Director"
        }
    }

    var icon: String {
        switch self {
        case .typography: return "textformat.size"
        case .appearance: return "paintpalette"
        case .guidance:   return "waveform"
        case .reading:    return "book"
        case .teleprompter: return "macwindow"
        case .external:   return "rectangle.on.rectangle"
        case .browser:    return "antenna.radiowaves.left.and.right"
        case .director:   return "megaphone"
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Bindable var settings: NotchSettings
    @Binding var selectedTab: SettingsTab
    let running: Bool
    @State private var showResetConfirmation = false
    @State private var guidanceTestEngine: SpeechEngine?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Settings", selection: $selectedTab) {
                    ForEach(SettingsTab.allCases) { tab in
                        Label(tab.label, systemImage: tab.icon).tag(tab)
                    }
                }
                .labelsHidden()
                Button("Reset All") { showResetConfirmation = true }
                    .disabled(running || TakeRecorder.shared.busy)
            }
            .padding(12)
            Divider()
            Group {
                switch selectedTab {
                case .typography:
                    TypographySettingsView(running: running)
                case .appearance:
                    appearanceTab
                case .guidance:
                    guidanceTab.disabled(running)
                case .reading:
                    readingTab
                case .teleprompter:
                    teleprompterTab.disabled(running || TakeRecorder.shared.busy)
                case .external:
                    externalTab.disabled(running || TakeRecorder.shared.busy)
                case .browser:
                    browserTab
                case .director:
                    directorTab.disabled(running)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 472)
        .background(.ultraThinMaterial)
        .sheet(item: $guidanceTestEngine) { engine in
            GuidanceTestSheet(engine: engine)
        }
        .alert("Reset All Settings?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Reset", role: .destructive) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    resetAllSettings()
                }
            }
        } message: {
            Text("This will restore all settings to their defaults.")
        }

    }

    // MARK: - Appearance Tab

    private var appearanceTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button("Edit script typography and colors…") { selectedTab = .typography }
                // Cue Color
                Text("Cue Color")
                    .font(.system(size: 13, weight: .medium))

                HStack(spacing: 8) {
                    ForEach(FontColorPreset.allCases) { preset in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.cueColorPreset = preset
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                                    )
                                    .overlay(
                                        settings.cueColorPreset == preset
                                            ? Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(preset == .white ? .black : .white)
                                            : nil
                                    )
                                Text(preset.label)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(settings.cueColorPreset == preset ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(settings.cueColorPreset == preset ? preset.color.opacity(0.1) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(settings.cueColorPreset == preset ? preset.color.opacity(0.4) : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Cue Brightness
                Text("Cue Brightness")
                    .font(.system(size: 13, weight: .medium))

                Picker("", selection: $settings.cueBrightness) {
                    ForEach(CueBrightness.allCases) { brightness in
                        Text(brightness.label).tag(brightness)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Divider()

                // Dimensions
                Text("Dimensions")
                    .font(.system(size: 13, weight: .medium))

                VStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Width")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(settings.notchWidth))px")
                                .font(.system(size: 11, weight: .regular, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        Slider(
                            value: $settings.notchWidth,
                            in: NotchSettings.minWidth...NotchSettings.maxWidth,
                            step: 10
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Height")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(settings.textAreaHeight))px")
                                .font(.system(size: 11, weight: .regular, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        Slider(
                            value: $settings.textAreaHeight,
                            in: NotchSettings.minHeight...NotchSettings.maxHeight,
                            step: 10
                        )
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Guidance Tab

    private var guidanceTab: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                Picker("", selection: $settings.listeningMode) {
                    ForEach(ListeningMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(settings.listeningMode.description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if settings.listeningMode == .wordTracking {
                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Engine")
                            .font(.system(size: 13, weight: .medium))
                        Picker("", selection: $settings.speechEngine) {
                            ForEach(SpeechEngine.allCases) { engine in
                                Text(engine.label).tag(engine)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        Text(settings.speechEngine.description)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    if settings.speechEngine == .local {
                        LocalModelSettingsSection(settings: settings)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Speech Language")
                            .font(.system(size: 13, weight: .medium))
                        Picker("", selection: $settings.speechLocale) {
                            ForEach(SFSpeechRecognizer.supportedLocales().sorted(by: { $0.identifier < $1.identifier }), id: \.identifier) { locale in
                                Text(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                                    .tag(locale.identifier)
                            }
                        }
                        .labelsHidden()
                        if settings.speechEngine == .local {
                            Text("Guidance uses the selected language when supported. Some models detect the spoken language in Test Guidance.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Spacer()
                        Button {
                            guidanceTestEngine = settings.speechEngine
                        } label: {
                            Label("Test Guidance", systemImage: "waveform")
                        }
                        .buttonStyle(.bordered)
                        .disabled(isPrompterActive)
                        .help(isPrompterActive
                              ? "Stop the active teleprompter before testing guidance."
                              : "Listen with the selected engine and show its transcription.")
                    }
                }


                if settings.listeningMode != .wordTracking {
                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Scroll Speed")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text(String(format: "%.1f words/s", settings.scrollSpeed))
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: $settings.scrollSpeed,
                            in: 0.5...8,
                            step: 0.5
                        )
                        HStack {
                            Text("Slower")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Text("Faster")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isPrompterActive: Bool {
        let service = TextreamService.shared
        let recognizer = service.overlayController.speechRecognizer
        return service.overlayController.isShowing
            || service.directorIsReading
            || recognizer.isListening
            || recognizer.isStarting
    }

    // MARK: - Reading Tab

    private var readingTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button("Edit reading position…") { selectedTab = .typography }
                Toggle(isOn: $settings.showParagraphDividers) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show Paragraph Dividers")
                            .font(.system(size: 13, weight: .medium))
                        Text("Separate source line breaks with extra space and three centered dots.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $settings.showLastSpokenWords) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show Last Spoken Words")
                            .font(.system(size: 13, weight: .medium))
                        Text("Display recently recognized words while using Word Tracking.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $settings.keepScreenAwake) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep Screen Awake")
                            .font(.system(size: 13, weight: .medium))
                        Text("Prevent display and system sleep while the teleprompter is active.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)
            }
            .padding(16)
        }
    }

    // MARK: - Teleprompter Tab

    @State private var overlayScreens: [NSScreen] = []

    private var teleprompterTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Overlay mode picker
                Picker("", selection: $settings.overlayMode) {
                    ForEach(OverlayMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(settings.overlayMode.description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if settings.overlayMode == .pinned {
                    Divider()

                    Text("Display")
                        .font(.system(size: 13, weight: .medium))

                    Picker("", selection: $settings.notchDisplayMode) {
                        ForEach(NotchDisplayMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Text(settings.notchDisplayMode.description)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if settings.notchDisplayMode == .fixedDisplay {
                        displayPicker(
                            screens: overlayScreens,
                            selectedID: $settings.pinnedScreenID,
                            onRefresh: { refreshOverlayScreens() }
                        )
                    }

                    Divider()

                    Toggle(isOn: $settings.overlayTransparency) {
                        Text("Transparency")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    Text("Makes the overlay see-through so desktop content shows through.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if settings.overlayTransparency {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Amount")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Int(settings.overlayTransparencyOpacity * 100))%")
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            Slider(
                                value: $settings.overlayTransparencyOpacity,
                                in: 0.2...0.95,
                                step: 0.05
                            )
                            HStack {
                                Text("More transparent")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                                Spacer()
                                Text("Less transparent")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                if settings.overlayMode == .floating {
                    Divider()

                    Toggle(isOn: $settings.followCursorWhenUndocked) {
                        Text("Follow Cursor")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    Text("The window follows your cursor and sticks to its bottom-right.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Divider()

                    Toggle(isOn: $settings.floatingGlassEffect) {
                        Text("Glass Effect")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    if settings.floatingGlassEffect {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Opacity")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Int(settings.glassOpacity * 100))%")
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            Slider(
                                value: $settings.glassOpacity,
                                in: 0.0...0.6,
                                step: 0.05
                            )
                        }
                    }
                }

                if settings.overlayMode == .fullscreen {
                    Divider()

                    Text("Display")
                        .font(.system(size: 13, weight: .medium))

                    displayPicker(
                        screens: overlayScreens,
                        selectedID: $settings.fullscreenScreenID,
                        onRefresh: { refreshOverlayScreens() }
                    )

                    HStack(spacing: 6) {
                        Image(systemName: "escape")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("Press Esc to stop the teleprompter.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.primary.opacity(0.04))
                    )
                }

                Divider()

                // Options
                Toggle(isOn: $settings.showElapsedTime) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Elapsed Time")
                            .font(.system(size: 13, weight: .medium))
                        Text("Display a running timer while the teleprompter is active.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)

                Toggle(isOn: $settings.hideFromScreenShare) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hide from Screen Sharing")
                            .font(.system(size: 13, weight: .medium))
                        Text("Hide the overlay from screen recordings and video calls.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)

                Divider()

                // Pagination
                Text("Pagination")
                    .font(.system(size: 13, weight: .semibold))

                Toggle(isOn: $settings.autoNextPage) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto Next Page")
                            .font(.system(size: 13, weight: .medium))
                        Text("Automatically advance to the next page after a countdown.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)

                if settings.autoNextPage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Countdown")
                            .font(.system(size: 13))
                        Picker("Countdown", selection: $settings.autoNextPageDelay) {
                            Text("Instant").tag(0)
                            Text("1 second").tag(1)
                            Text("3 seconds").tag(3)
                            Text("5 seconds").tag(5)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            .padding(16)
        }
        .onAppear { refreshOverlayScreens() }
    }

    // MARK: - External Tab

    @State private var availableScreens: [NSScreen] = []

    private var externalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Show the teleprompter on an external display or Sidecar iPad.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Picker("", selection: $settings.externalDisplayMode) {
                ForEach(ExternalDisplayMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(settings.externalDisplayMode.description)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if settings.externalDisplayMode == .mirror {
                Divider()

                Text("Mirror Axis")
                    .font(.system(size: 13, weight: .medium))

                Picker("", selection: $settings.mirrorAxis) {
                    ForEach(MirrorAxis.allCases) { axis in
                        Text(axis.label).tag(axis)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(settings.mirrorAxis.description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if settings.externalDisplayMode != .off {
                Divider()

                Text("Target Display")
                    .font(.system(size: 13, weight: .medium))

                displayPicker(
                    screens: availableScreens,
                    selectedID: $settings.externalScreenID,
                    onRefresh: { refreshScreens() },
                    emptyMessage: "No external displays detected. Connect a display or enable Sidecar."
                )
            }
            Spacer()
        }
        .padding(16)
        .onAppear { refreshScreens() }
    }

    // MARK: - Remote Tab

    @State private var localIP: String = BrowserServer.localIPAddress() ?? "localhost"
    @State private var showAdvanced: Bool = false

    private var browserTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
        VStack(alignment: .leading, spacing: 14) {
            Text("Scan the QR code or open the URL with your iPhone, Android or TV browser on the same Wi-Fi network.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Toggle(isOn: $settings.browserServerEnabled) {
                Text("Enable Remote Connection")
                    .font(.system(size: 13, weight: .medium))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if settings.browserServerEnabled {
                Divider()

                let url = "http://\(localIP):\(settings.browserServerPort)"

                if let qrImage = generateQRCode(from: url) {
                    HStack {
                        Spacer()
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Spacer()
                    }
                }

                HStack(spacing: 10) {
                    Text(url)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                        .textSelection(.enabled)

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .center)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor.opacity(0.08))
                )

                DisclosureGroup("Advanced", isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Port")
                                .font(.system(size: 13, weight: .medium))
                            HStack(spacing: 8) {
                                TextField("Port", text: Binding(
                                    get: { String(settings.browserServerPort) },
                                    set: { str in
                                        if let val = UInt16(str), val >= 1024, val < UInt16.max {
                                            settings.browserServerPort = val
                                        }
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)

                                Text("Restart required after change")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)

                                Spacer()

                                Button("Restart") {
                                    TextreamService.shared.browserServer.stop()
                                    TextreamService.shared.browserServer.start()
                                    localIP = BrowserServer.localIPAddress() ?? "localhost"
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                            }
                        }

                        HStack(spacing: 6) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Text("Uses ports \(String(settings.browserServerPort)) (HTTP) and \(String(settings.browserServerPort + 1)) (WebSocket).")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            }

        }
        .padding(16)
        }
        .onAppear { localIP = BrowserServer.localIPAddress() ?? "localhost" }
    }

    // MARK: - Director Tab

    @State private var directorLocalIP: String = BrowserServer.localIPAddress() ?? "localhost"
    @State private var showDirectorAdvanced: Bool = false

    private var directorTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
        VStack(alignment: .leading, spacing: 14) {
            Text("Director Mode lets a remote person control your teleprompter script in real-time via a web browser. The editor will be disabled while active.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Toggle(isOn: $settings.directorModeEnabled) {
                Text("Enable Director Mode")
                    .font(.system(size: 13, weight: .medium))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if settings.directorModeEnabled {
                Divider()

                let url = "http://\(directorLocalIP):\(settings.directorServerPort)"

                if let qrImage = generateQRCode(from: url) {
                    HStack {
                        Spacer()
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Spacer()
                    }
                }

                HStack(spacing: 10) {
                    Text(url)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                        .textSelection(.enabled)

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .center)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor.opacity(0.08))
                )

                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("Word tracking is forced when the director starts reading.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                DisclosureGroup("Advanced", isExpanded: $showDirectorAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Port")
                                .font(.system(size: 13, weight: .medium))
                            HStack(spacing: 8) {
                                TextField("Port", text: Binding(
                                    get: { String(settings.directorServerPort) },
                                    set: { str in
                                        if let val = UInt16(str), val >= 1024, val < UInt16.max {
                                            settings.directorServerPort = val
                                        }
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)

                                Text("Restart required after change")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)

                                Spacer()

                                Button("Restart") {
                                    TextreamService.shared.directorServer.stop()
                                    TextreamService.shared.directorServer.start()
                                    directorLocalIP = BrowserServer.localIPAddress() ?? "localhost"
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                            }
                        }

                        HStack(spacing: 6) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Text("Uses ports \(String(settings.directorServerPort)) (HTTP) and \(String(settings.directorServerPort + 1)) (WebSocket).")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            }

        }
        .padding(16)
        }
        .onAppear { directorLocalIP = BrowserServer.localIPAddress() ?? "localhost" }
    }

    // MARK: - Shared Components

    private func displayPicker(
        screens: [NSScreen],
        selectedID: Binding<UInt32>,
        onRefresh: @escaping () -> Void,
        emptyMessage: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if screens.isEmpty, let emptyMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text(emptyMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.orange.opacity(0.08))
                )
            } else {
                ForEach(screens, id: \.displayID) { screen in
                    Button {
                        selectedID.wrappedValue = screen.displayID
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "display")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(selectedID.wrappedValue == screen.displayID ? Color.accentColor : .secondary)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(screen.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(selectedID.wrappedValue == screen.displayID ? Color.accentColor : .primary)
                                Text("\(Int(screen.frame.width))×\(Int(screen.frame.height))")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedID.wrappedValue == screen.displayID {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(selectedID.wrappedValue == screen.displayID ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.04))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Button(action: onRefresh) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Refresh")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - QR Code

    private func generateQRCode(from string: String) -> NSImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let ciImage = filter.outputImage else { return nil }
        let scale = 10.0
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }

    // MARK: - Helpers

    private func resetAllSettings() {
        settings.notchWidth = NotchSettings.defaultWidth
        settings.textAreaHeight = NotchSettings.defaultHeight
        settings.speechLocale = NotchSettings.defaultLocale
        PresentationSettings.shared.resetProfiles()
        settings.fontSizePreset = .lg
        settings.fontFamilyPreset = .sans
        settings.fontColorPreset = .white
        settings.cueColorPreset = .white
        settings.cueBrightness = .dim
        settings.overlayMode = .fullscreen
        settings.notchDisplayMode = .followMouse
        settings.pinnedScreenID = 0
        settings.floatingGlassEffect = false
        settings.glassOpacity = 0.15
        settings.overlayTransparency = false
        settings.overlayTransparencyOpacity = 0.85
        settings.followCursorWhenUndocked = false
        settings.fullscreenScreenID = 0
        settings.externalDisplayMode = .off
        settings.externalScreenID = 0
        settings.mirrorAxis = .horizontal
        settings.listeningMode = .wordTracking
        settings.scrollSpeed = 3
        settings.showElapsedTime = true
        settings.hideFromScreenShare = true
        settings.keepScreenAwake = false
        settings.readingPosition = .centered
        settings.showParagraphDividers = false
        settings.showLastSpokenWords = true
        settings.selectedMicUID = ""
        settings.autoNextPage = false
        settings.autoNextPageDelay = 3
        settings.browserServerEnabled = false
        settings.browserServerPort = 7373
        settings.directorModeEnabled = false
        settings.directorServerPort = 7575
    }

    private func refreshScreens() {
        availableScreens = NSScreen.screens.filter { $0 != NSScreen.screens.first }
        if settings.externalScreenID == 0, let first = availableScreens.first {
            settings.externalScreenID = first.displayID
        }
    }

    private func refreshOverlayScreens() {
        overlayScreens = NSScreen.screens
        if settings.pinnedScreenID == 0, let main = NSScreen.main {
            settings.pinnedScreenID = main.displayID
        }
        if settings.fullscreenScreenID == 0, let main = NSScreen.main {
            settings.fullscreenScreenID = main.displayID
        }
    }
}
