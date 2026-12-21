import AppKit
import CoreAudio
import Carbon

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

/// Own only the document created for this take. Never target QuickTime's
/// front document: the user may open other files while the prompter runs.
@MainActor @Observable final class QuickTimeRecorder {
    static let shared = QuickTimeRecorder()
    private var script: NSAppleScript?
    private(set) var captureUID: String?
    var isRecording: Bool { script != nil }
    private(set) var preparing = false
    var failure: String?

    nonisolated static let source = """
    property takeDoc : missing value
    on prepareTake()
        tell application id "com.apple.QuickTimePlayerX"
            set takeDoc to new audio recording
        end tell
    end prepareTake
    on selectInput(deviceUID)
        tell application id "com.apple.QuickTimePlayerX"
            set current microphone of takeDoc to (first audio recording device whose id is deviceUID)
        end tell
    end selectInput
    on cancelPreview()
        tell application id "com.apple.QuickTimePlayerX"
            if exists takeDoc then close takeDoc saving no
        end tell
        set takeDoc to missing value
    end cancelPreview
    on beginTake()
        tell application id "com.apple.QuickTimePlayerX" to start takeDoc
    end beginTake
    on endTake()
        if takeDoc is missing value then return
        tell application id "com.apple.QuickTimePlayerX"
            if exists takeDoc then stop takeDoc
        end tell
        set takeDoc to missing value
    end endTake
    """

    private func call(_ handler: String, script: NSAppleScript, uid: String? = nil, report: Bool = true) -> Bool {
        // Pass the UID as data, never interpolated AppleScript source.
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kASAppleScriptSuite),
            eventID: AEEventID(kASSubroutineEvent), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: handler), forKeyword: AEKeyword(keyASSubroutineName))
        let args = NSAppleEventDescriptor.list()
        if let uid { args.insert(NSAppleEventDescriptor(string: uid), at: 1) }
        event.setParam(args, forKeyword: AEKeyword(keyDirectObject))
        var error: NSDictionary?
        script.executeAppleEvent(event, error: &error)
        if let error {
            if report {
                let code = (error[NSAppleScript.errorNumber] as? NSNumber)?.intValue
                failure = code == -1743
                    ? "Allow Textream Custom to control QuickTime Player in Privacy & Security → Automation."
                    : error[NSAppleScript.errorMessage] as? String ?? "QuickTime automation failed."
            }
            return false
        }
        return true
    }

    // QuickTime on Tahoe can return missing values for every AppleScript device
    // ID. Check the actual preview input, never infer it from the system default.
    nonisolated static func inputIDs() throws -> Set<AudioDeviceID> {
        var inputs = Set<AudioDeviceID>()
        for process in try AudioHardwareSystem.shared.processes
            where (try? process.bundleID) == "com.apple.QuickTimePlayerX" {
            guard try process.isRunningInput else { continue }
            var address = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyDevices,
                mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(process.id, &address, 0, nil, &bytes) == noErr,
                  bytes > 0 else { throw CocoaError(.fileReadUnknown) }
            var ids = [AudioDeviceID](repeating: 0, count: Int(bytes) / MemoryLayout<AudioDeviceID>.size)
            guard AudioObjectGetPropertyData(process.id, &address, 0, nil, &bytes, &ids) == noErr else {
                throw CocoaError(.fileReadUnknown)
            }
            inputs.formUnion(ids.prefix(Int(bytes) / MemoryLayout<AudioDeviceID>.size))
        }
        return inputs
    }

    nonisolated static func matches(_ mic: AudioInputDevice, inputs: Set<AudioDeviceID>?) -> Bool {
        inputs == [mic.id]
    }

    private func waitForInput(_ mic: AudioInputDevice) async -> Bool {
        for _ in 0..<25 {
            if Self.matches(mic, inputs: try? Self.inputIDs()) { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    func start(mic: AudioInputDevice) async -> Bool {
        guard script == nil, !preparing, let take = NSAppleScript(source: Self.source) else { return false }
        preparing = true
        defer { preparing = false }
        guard (try? Self.inputIDs().isEmpty) == true else {
            failure = "Close any existing QuickTime recording preview or finish the current take first."
            return false
        }
        guard call("preparetake", script: take) else { return false }
        if !(await waitForInput(mic)) {
            // Older QuickTime versions can still select a non-default input by UID.
            _ = call("selectinput", script: take, uid: mic.uid, report: false)
            while !(await waitForInput(mic)) {
                let alert = NSAlert()
                alert.messageText = "Select \(mic.name) in QuickTime"
                alert.informativeText = "In the Audio Recording window, open the menu next to Record and choose \(mic.name). Then click Check Again. Recording has not started."
                alert.addButton(withTitle: "Check Again")
                alert.addButton(withTitle: "Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else {
                    _ = call("cancelpreview", script: take)
                    return false
                }
            }
        }
        guard call("begintake", script: take) else { return false }
        script = take
        captureUID = mic.uid
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    func stop() {
        guard let take = script else { return }
        if call("endtake", script: take) {
            script = nil
            captureUID = nil
        } else {
            failure = "Check QuickTime now and stop the recording manually if necessary. " + (failure ?? "")
        }
    }
}
