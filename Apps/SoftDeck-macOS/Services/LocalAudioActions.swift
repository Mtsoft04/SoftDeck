import CoreAudio
import SoftDeckActions
import SoftDeckModels

enum LocalAudioAction: String, CaseIterable, Identifiable, Sendable {
    case raise = "Raise volume"
    case down = "Lower volume"
    case set = "Set volume"
    case mute = "Mute output"
    case unmute = "Unmute output"
    case toggle = "Toggle mute"

    var id: Self {
        self
    }

    var typeID: ActionTypeID? {
        let name = switch self {
        case .raise: "up"
        case .down: "down"
        case .set: "set"
        case .mute: "mute"
        case .unmute: "unmute"
        case .toggle: "toggle-mute"
        }
        return ActionTypeID(rawValue: "softdeck.audio.\(name)")
    }
}

enum LocalAudioObservation {
    case volume(Int)
    case mute(Bool)
}

@MainActor
struct LocalAudioExecutor {
    func execute(_ action: LocalAudioAction, percentage: Int) throws -> LocalAudioObservation? {
        try Task.checkCancellation()
        guard (0 ... 100).contains(percentage) else { throw LocalActionFailure.rejected }
        var device = AudioObjectID(kAudioObjectUnknown)
        var selection = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        try read(AudioObjectID(kAudioObjectSystemObject), address: &selection, value: &device)
        guard device != kAudioObjectUnknown else { throw LocalActionFailure.unavailable }
        return switch action {
        case .raise, .down, .set: try volume(action, device: device, percentage: percentage)
        case .mute, .unmute, .toggle: try mute(action, device: device)
        }
    }

    private func volume(
        _ action: LocalAudioAction, device: AudioObjectID, percentage: Int
    ) throws -> LocalAudioObservation? {
        var address = output(kAudioDevicePropertyVolumeScalar)
        var value: Float32 = 0
        try read(device, address: &address, value: &value)
        guard value.isFinite, (0 ... 1).contains(value) else { throw LocalActionFailure.unavailable }
        let next: Float32 = switch action {
        case .raise: min(1, value + 0.05)
        case .down: max(0, value - 0.05)
        default: Float32(percentage) / 100
        }
        try write(device, address: &address, value: next)
        guard (try? read(device, address: &address, value: &value)) != nil,
              value.isFinite, (0 ... 1).contains(value) else { return nil }
        return .volume(Int((value * 100).rounded()))
    }

    private func mute(_ action: LocalAudioAction, device: AudioObjectID) throws -> LocalAudioObservation? {
        var address = output(kAudioDevicePropertyMute)
        var value: UInt32 = 0
        try read(device, address: &address, value: &value)
        let next: UInt32 = switch action {
        case .mute: 1
        case .unmute: 0
        default: value == 0 ? 1 : 0
        }
        try write(device, address: &address, value: next)
        guard (try? read(device, address: &address, value: &value)) != nil else { return nil }
        return .mute(value != 0)
    }

    private func output(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private func read<Value: BitwiseCopyable>(
        _ device: AudioObjectID, address: inout AudioObjectPropertyAddress, value: inout Value
    ) throws {
        var size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr,
              size == MemoryLayout<Value>.size else { throw LocalActionFailure.unavailable }
    }

    private func write<Value: BitwiseCopyable>(
        _ device: AudioObjectID, address: inout AudioObjectPropertyAddress, value: Value
    ) throws {
        var writable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &writable) == noErr, writable.boolValue else {
            throw LocalActionFailure.unavailable
        }
        try Task.checkCancellation()
        var requested = value
        let size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectSetPropertyData(device, &address, 0, nil, size, &requested) == noErr else {
            throw LocalActionFailure.rejected
        }
        // The HAL may apply the change asynchronously. The UI reports acceptance of the write.
    }
}
