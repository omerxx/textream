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
    var failure: String?

    nonisolated static let source = """
    property takeDoc : missing value
    on beginTake(deviceUID)
        tell application id "com.apple.QuickTimePlayerX"
            set takeDoc to new audio recording
            try
                set chosen to first audio recording device whose id is deviceUID
                set current microphone of takeDoc to chosen
                if (id of current microphone of takeDoc) is not deviceUID then error "QuickTime could not select the requested microphone."
            on error messageText number n
                close takeDoc saving no
                set takeDoc to missing value
                error messageText number n
            end try
            start takeDoc
        end tell
    end beginTake
    on endTake()
        if takeDoc is missing value then return
        tell application id "com.apple.QuickTimePlayerX"
            if exists takeDoc then stop takeDoc
        end tell
        set takeDoc to missing value
    end endTake
    """

    private func call(_ handler: String, script: NSAppleScript, uid: String? = nil) -> Bool {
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
            failure = (error[NSAppleScript.errorMessage] as? String ?? "QuickTime automation failed.") +
                " Check QuickTime Player and Privacy & Security → Automation."
            return false
        }
        return true
    }

    func start(mic: AudioInputDevice) -> Bool {
        guard script == nil, let take = NSAppleScript(source: Self.source) else { return false }
        guard call("begintake", script: take, uid: mic.uid) else { return false }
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
