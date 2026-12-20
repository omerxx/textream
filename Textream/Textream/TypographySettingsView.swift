import SwiftUI
import AppKit

struct TypographySettingsView: View {
    let running: Bool
    @State private var mode = Presentation.external
    @State private var name = ""
    private let profiles = PresentationSettings.shared
    private static let families = NSFontManager.shared.availableFontFamilies.sorted {
        $0.localizedStandardCompare($1) == .orderedAscending
    }

    private var style: ReadingStyle {
        get { profiles[mode] }
        nonmutating set { profiles[mode] = newValue }
    }

    private func field<T>(_ path: WritableKeyPath<ReadingStyle, T>) -> Binding<T> {
        let target = mode
        return Binding(get: { profiles[target][keyPath: path] },
                       set: { profiles[target][keyPath: path] = $0 })
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Output", selection: $mode) {
                ForEach(Presentation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: mode) { name = "" }

            number("Font size", \.size, 12...250, "pt", extend: true)
            if style.independent {
                number("Left margin", \.left, 0...45, "%")
                number("Right margin", \.right, 0...45, "%")
            } else {
                number("Side margins", \.horizontal, 0...45, "%")
            }
            preview
            presets
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    fontControls
                    Divider()
                    layoutControls
                    Divider()
                    appearanceControls
                }
                .padding(.horizontal, 4)
                .padding(.bottom)
            }
            .id(mode)
        }
        .padding(14)
        .onChange(of: running, initial: true) { _, active in
            guard active else { return }
            if TextreamService.shared.externalDisplayController.isShowing {
                mode = .external
            } else {
                switch NotchSettings.shared.overlayMode {
                case .pinned: mode = .pinned
                case .floating: mode = .floating
                case .fullscreen: mode = .fullscreen
                }
            }
        }
    }

    private var previewSize: CGSize {
        let settings = NotchSettings.shared
        switch mode {
        case .external, .fullscreen:
            let id = mode == .external ? settings.externalScreenID : settings.fullscreenScreenID
            return NSScreen.screens.first { $0.displayID == id }?.frame.size
                ?? CGSize(width: 1024, height: 600)
        case .floating, .pinned:
            return CGSize(width: settings.notchWidth, height: settings.textAreaHeight)
        }
    }

    private var preview: some View {
        let size = previewSize
        let sample = "Take a breath and look into the camera. Now let's see how this reads.\nHere's the next paragraph of your script."
        return GeometryReader { geo in
            SpeechScrollView(words: splitTextIntoWords(sample), highlightedCharCount: 18,
                             style: style, paragraphBreakBeforeWordIndices: paragraphBreakWordIndices(in: sample))
                .frame(width: size.width, height: size.height)
                .background(style.background.color)
                .scaleEffect(min(geo.size.width / size.width, geo.size.height / size.height))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .frame(height: 120)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityLabel("Live preview for \(mode.rawValue)")
    }

    private var presets: some View {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let exists = profiles.presets[key] != nil
        return HStack {
            Menu("Presets") {
                Button(PresentationSettings.factoryName) { style = .elgato; name = "" }
                Divider()
                ForEach(profiles.presets.keys.sorted(), id: \.self) { preset in
                    Button(preset) {
                        if let saved = profiles.presets[preset] { style = saved; name = preset }
                    }
                }
            }
            .fixedSize()
            TextField("Preset name", text: $name)
            Button(exists ? "Update" : "Save") { profiles.save(style, named: key) }
                .disabled(key.isEmpty || key == PresentationSettings.factoryName)
            if exists {
                Button(role: .destructive) { profiles.save(nil, named: key); name = "" } label: {
                    Image(systemName: "trash")
                }
                .help("Delete saved preset")
            }
            Button("Reset") { style = mode.defaults; name = "" }
                .help("Reset only \(mode.rawValue)")
        }
    }

    private var fontControls: some View {
        Group {
            Text("Font").font(.headline)
            HStack {
                Picker("Family", selection: field(\.family)) {
                    Text("System").tag("")
                    ForEach(Self.families, id: \.self) { Text($0).tag($0) }
                }
                Picker("Weight", selection: field(\.weight)) {
                    ForEach(ScriptWeight.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
            }
            number("Letter spacing", \.letters, -5...30, "pt")
            number("Word spacing", \.words, -5...100, "pt")
            number("Line spacing", \.line, 0.5...3, "×")
            number("Paragraph gap", \.paragraph, 0...200, "pt")
        }
    }

    @ViewBuilder private var layoutControls: some View {
        Text("Layout").font(.headline)
        Picker("Alignment", selection: field(\.alignment)) {
            ForEach(ReadingStyle.Alignment.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
        }
        .pickerStyle(.segmented)
        Toggle("Set each margin separately", isOn: Binding(get: { style.independent }, set: { enabled in
            var value = style
            if enabled {
                value.left = value.horizontal
                value.right = value.horizontal
                value.top = value.vertical
                value.bottom = value.vertical
            }
            value.independent = enabled
            style = value
        }))
        if style.independent {
            number("Top", \.top, 0...45, "%")
            number("Bottom", \.bottom, 0...45, "%")
        } else {
            number("Vertical", \.vertical, 0...45, "%")
        }
        number("Reading position", \.position, 0...100, "%")
        number("Maximum width", \.maxWidth, 0...3000, "pt", extend: true)
        Text("Position is measured from the top. Set width to 0 to use the entire column.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private var appearanceControls: some View {
        Group {
            Text("Appearance").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                GridRow {
                    ink("Unread", \.unread)
                    ink("Spoken", \.spoken)
                }
                GridRow {
                    ink("Active", \.active)
                    ink("Background", \.background)
                }
            }
            number("Spoken opacity", \.opacity, 0...100, "%")
        }
    }

    private func ink(_ title: String, _ key: WritableKeyPath<ReadingStyle, Ink>) -> some View {
        let binding = field(key)
        return ColorPicker(title, selection: Binding(get: { binding.wrappedValue.color },
                                                     set: { binding.wrappedValue = Ink($0) }),
                           supportsOpacity: false)
    }

    private func number(_ title: String, _ key: WritableKeyPath<ReadingStyle, Double>,
                        _ range: ClosedRange<Double>, _ unit: String, extend: Bool = false) -> some View {
        let value = field(key)
        let input = Binding(get: { value.wrappedValue }, set: { (n: Double) in
            guard n.isFinite else { return }
            value.wrappedValue = max(range.lowerBound, extend ? n : min(n, range.upperBound))
        })
        return HStack(spacing: 8) {
            Text(title).frame(width: 118, alignment: .leading)
            Slider(value: Binding(get: { min(range.upperBound, value.wrappedValue) },
                                  set: { value.wrappedValue = $0 }), in: range)
                .accessibilityLabel(title)
            TextField(title, value: input, format: .number.precision(.fractionLength(0...2)))
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 68)
            Text(unit).foregroundStyle(.secondary).frame(width: 18)
        }
    }
}
