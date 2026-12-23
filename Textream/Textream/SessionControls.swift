import SwiftUI
import AppKit

struct SessionControls: View {
    let running: Bool
    let dictating: Bool
    @Binding var armed: Bool
    @State private var devices = AudioInputDevice.allInputDevices()
    @State private var screens = NSScreen.screens
    @Bindable private var settings = NotchSettings.shared
    private let recorder = TakeRecorder.shared

    private var defaultLabel: String {
        let pinned = running && settings.selectedMicUID.isEmpty
            ? TextreamService.shared.overlayController.speechRecognizer.sessionInputUID : nil
        let mic = AudioInputDevice.selected(pinned ?? "", devices: devices)
        return "System Default — " + (mic?.name ?? "Unavailable")
    }

    private func refreshScreens() {
        screens = NSScreen.screens
        if settings.fullscreenScreenID == 0 {
            let preferred = screens.first { $0.displayName.localizedCaseInsensitiveContains("Elgato") }
            settings.fullscreenScreenID = (preferred ?? NSScreen.main)?.displayID ?? 0
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "display")
                Picker("Prompter", selection: $settings.workspaceOutput) {
                    ForEach([Presentation.fullscreen, .floating, .pinned, .external], id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .labelsHidden()
                .help("Prompter output")
                .fixedSize()
                if settings.workspaceOutput == .fullscreen || settings.workspaceOutput == .external {
                    let external = settings.workspaceOutput == .external
                    let targets = external ? Array(screens.dropFirst()) : screens
                    let target = external ? $settings.externalScreenID : $settings.fullscreenScreenID
                    Picker("Target display", selection: target) {
                        ForEach(targets, id: \.displayID) { screen in
                            Text(screen.displayName).tag(screen.displayID)
                        }
                        if !targets.contains(where: { $0.displayID == target.wrappedValue }) {
                            Text("Select display…").tag(target.wrappedValue)
                        }
                    }
                    .labelsHidden()
                    .help("Target display")
                }
            }
            .disabled(running || dictating || recorder.busy)
            .onAppear { refreshScreens() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                refreshScreens()
            }
            HStack {
                Image(systemName: "mic.fill")
                Picker("Voice input", selection: $settings.selectedMicUID) {
                    Text(defaultLabel).tag("")
                    ForEach(devices) { mic in Text(mic.name).tag(mic.uid) }
                    if !settings.selectedMicUID.isEmpty && !devices.contains(where: { $0.uid == settings.selectedMicUID }) {
                        Text("Disconnected").tag(settings.selectedMicUID)
                    }
                }
                .labelsHidden()
                .disabled(dictating || recorder.busy)
                Button { devices = AudioInputDevice.allInputDevices() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh microphones")
            }
            HStack {
                if recorder.preparing {
                    ProgressView().controlSize(.small)
                    Text("Waiting for audio…")
                } else if recorder.finishing {
                    Text("Saving audio…")
                } else if recorder.isRecording {
                    Label("Recording .m4a", systemImage: "record.circle.fill")
                        .fixedSize().foregroundStyle(.red)
                    Button("Stop audio") { recorder.stop() }
                } else if running && armed {
                    Label("Not recording", systemImage: "mic.slash").foregroundStyle(.orange)
                } else {
                    Toggle("Record audio (.m4a)", isOn: $armed)
                        .help("Save a QuickTime-compatible audio file when you stop")
                        .disabled(running || dictating)
                }
                Spacer()
                if running {
                    Text("Scroll live text to seek").font(.caption).foregroundStyle(.secondary)
                }
            }
            if running, let error = TextreamService.shared.overlayController.speechRecognizer.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(12)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            devices = AudioInputDevice.allInputDevices()
        }
        .onChange(of: settings.selectedMicUID) {
            let voice = TextreamService.shared.overlayController.speechRecognizer
            guard running, settings.listeningMode != .classic, !recorder.isRecording,
                  voice.isListening || voice.isStarting || voice.error != nil else { return }
            voice.sessionInputUID = AudioInputDevice.selected(settings.selectedMicUID, devices: devices)?.uid
            voice.stop()
            voice.resume()
        }
    }
}

/// A second control surface, not another playback clock. The editable script
/// remains available below it and normal editor scrolling does not seek.
struct LiveMonitor: View {
    let controller: NotchOverlayController
    private var voice: SpeechRecognizer { controller.speechRecognizer }
    private var mode: ListeningMode { NotchSettings.shared.listeningMode }
    private var paused: Bool {
        mode == .classic ? voice.playback.isPaused : !(voice.isListening || voice.isStarting)
    }

    var body: some View {
        let content = controller.overlayContent
        VStack(spacing: 6) {
            SpeechScrollView(
                words: content.words, highlightedCharCount: voice.recognizedCharCount,
                style: ReadingStyle(size: 22, active: Ink(1, 0.82, 0.2)),
                voice: voice,
                onWordTap: { offset in
                    if mode == .wordTracking { voice.jumpTo(charOffset: offset) }
                    var start = 0
                    for (index, word) in content.words.enumerated() {
                        if start == offset { voice.playback.seek(to: Double(index)); break }
                        start += word.count + 1
                    }
                },
                onManualScroll: { scrolling, progress in
                    voice.playback.isUserScrolling = scrolling
                    if !scrolling { voice.playback.seek(to: progress) }
                },
                smoothScroll: mode != .wordTracking,
                smoothWordProgress: voice.playback.wordProgress,
                isListening: !paused,
                navigationRevision: voice.playback.positionRevision,
                paragraphBreakBeforeWordIndices: content.paragraphBreakBeforeWordIndices
            )
            .id(content.currentPageIndex)
            HStack {
                Button {
                    if mode == .classic { voice.playback.isPaused.toggle() }
                    else if paused { voice.resume() }
                    else { voice.stop() }
                } label: {
                    Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                }
                PrompterNavigationControls()
                Spacer()
                ElapsedTimeView(fontSize: 12)
            }
            .padding(.horizontal, 10)
        }
        .padding(.vertical, 8)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }
}
