import AppKit
import CoreAudio
@preconcurrency import AVFoundation
import UniformTypeIdentifiers

extension AudioInputDevice {
    static func selected(_ uid: String, devices: [AudioInputDevice]) -> AudioInputDevice? {
        if !uid.isEmpty { return devices.first { $0.uid == uid } }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                        0, nil, &size, &device) == noErr else { return nil }
        return devices.first { $0.id == device }
    }
}

/// Keep the original until a playable copy exists at the user's destination.
enum TakeFile {
    nonisolated static func verify(_ url: URL) throws {
        let file = try AVAudioFile(forReading: url)
        guard file.length > 0 else { throw CocoaError(.fileReadCorruptFile) }
    }

    nonisolated static func save(_ source: URL, to destination: URL) throws {
        try verify(source)
        guard source.standardizedFileURL != destination.standardizedFileURL else { return }
        let files = FileManager.default
        let temp = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                 appropriateFor: destination, create: true)
        defer { try? files.removeItem(at: temp) }
        let copy = temp.appendingPathComponent(source.lastPathComponent)
        try files.copyItem(at: source, to: copy)
        try verify(copy)
        if files.fileExists(atPath: destination.path) {
            _ = try files.replaceItemAt(destination, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: destination)
        }
        try files.removeItem(at: source)
    }
}

/// Independent of recognition: seeking, retakes and pausing never cut the audio.
@MainActor @Observable final class TakeRecorder: NSObject, AVCaptureFileOutputRecordingDelegate {
    static let shared = TakeRecorder()
    private var session: AVCaptureSession?
    private var output: AVCaptureAudioFileOutput?
    private var take: URL?
    private(set) var preparing = false
    private(set) var finishing = false
    var isRecording: Bool { take != nil && !finishing }
    var busy: Bool { preparing || finishing || isRecording }
    var failure: String?
    private var quitting = false

    func start(mic: AudioInputDevice) async -> Bool {
        guard !busy else { return false }
        failure = nil
        preparing = true
        defer { preparing = false }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            failure = "Allow microphone access in System Settings → Privacy & Security."
            return false
        }
        guard let device = AVCaptureDevice(uniqueID: mic.uid), device.hasMediaType(.audio) else {
            failure = "Cannot record from \(mic.name). Check the selected microphone."
            return false
        }
        do {
            let files = FileManager.default
            let directory = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                          appropriateFor: nil, create: true)
                .appendingPathComponent("Textream Custom/Unsaved Takes", isDirectory: true)
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(UUID().uuidString + ".m4a")
            let session = AVCaptureSession()
            let input = try AVCaptureDeviceInput(device: device)
            let output = AVCaptureAudioFileOutput()
            guard session.canAddInput(input) else { throw CaptureError.unavailable }
            session.addInput(input)
            guard session.canAddOutput(output) else { throw CaptureError.unavailable }
            session.addOutput(output)
            output.audioSettings = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVEncoderBitRateKey: 192000]
            await Task.detached { session.startRunning() }.value
            guard session.isRunning else { throw CaptureError.unavailable }
            self.output = output
            self.session = session
            take = url
            output.startRecording(to: url, outputFileType: .m4a, recordingDelegate: self)
            return true
        } catch {
            failure = "Could not record from \(mic.name): \(error.localizedDescription)"
            return false
        }
    }

    private enum CaptureError: LocalizedError {
        case unavailable
        var errorDescription: String? { "The audio capture session could not start." }
    }

    func stop() {
        guard isRecording else { return }
        finishing = true
        output?.stopRecording()
    }

    func finishBeforeQuit() -> NSApplication.TerminateReply {
        if preparing { return .terminateCancel }
        guard busy else { return .terminateNow }
        quitting = true
        stop()
        return .terminateLater
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL,
                                from connections: [AVCaptureConnection], error: Error?) {
        Task { @MainActor in
            await self.finish(url, error: error)
        }
    }

    private func finish(_ url: URL, error: Error?) async {
        guard url == take else { return }
        finishing = true
        let session = self.session
        self.session = nil
        output = nil
        await Task.detached { session?.stopRunning() }.value
        defer {
            take = nil
            finishing = false
            if quitting {
                quitting = false
                NSApp.reply(toApplicationShouldTerminate: failure == nil)
            }
        }
        do {
            try TakeFile.verify(url)
            if let error {
                failure = "Audio ended early: \(error.localizedDescription). Save the partial take."
            }
            let panel = NSSavePanel()
            panel.title = "Save audio take"
            panel.allowedContentTypes = [.mpeg4Audio]
            panel.canCreateDirectories = true
            let date = DateFormatter()
            date.dateFormat = "yyyy-MM-dd HH.mm.ss"
            panel.nameFieldStringValue = "Textream \(date.string(from: Date())).m4a"
            NSApp.activate(ignoringOtherApps: true)
            guard await panel.begin() == .OK, let destination = panel.url else {
                NSWorkspace.shared.activateFileViewerSelecting([url])
                return
            }
            try await Task.detached { try TakeFile.save(url, to: destination) }.value
        } catch {
            let reason = error.localizedDescription
            failure = "Could not save audio: \(reason)\nRecovery location: \(url.path)"
            if FileManager.default.fileExists(atPath: url.path) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
    }
}
