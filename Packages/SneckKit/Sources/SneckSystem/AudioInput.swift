import CoreAudio
import Foundation
import SneckCore

@MainActor
public protocol MicrophoneControlling: AnyObject {
    /// `nil` when there is no input device.
    var isMuted: Bool? { get }
    func setMuted(_ muted: Bool) throws
    func observe(_ onChange: @escaping @MainActor () -> Void)
}

/// Mutes every input device, so an app that does not use the default one is covered too.
@MainActor
public final class SystemMicrophone: MicrophoneControlling {
    private let defaults: UserDefaults
    private var observed = Set<AudioObjectID>()
    private var onChange: (@MainActor () -> Void)?
    /// Volumes to restore on devices without a mute control, by device UID.
    private var savedVolumes: [String: Float] {
        get { defaults.dictionary(forKey: "microphone.volumes") as? [String: Float] ?? [:] }
        set { defaults.set(newValue, forKey: "microphone.volumes") }
    }

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var isMuted: Bool? {
        guard let device = CoreAudio.defaultDevice(input: true) else { return nil }
        return isMuted(device)
    }

    private func isMuted(_ device: AudioObjectID) -> Bool {
        if CoreAudio.isSettable(device, kAudioDevicePropertyMute),
           let mute: UInt32 = CoreAudio.get(device, kAudioDevicePropertyMute) { return mute != 0 }
        return CoreAudio.get(device, kAudioDevicePropertyVolumeScalar).map { (volume: Float) in volume == 0 } ?? false
    }

    public func setMuted(_ muted: Bool) throws {
        guard let current = CoreAudio.defaultDevice(input: true) else { throw SwitchError.failed(messageKey: "error.noMicrophone") }
        for device in CoreAudio.inputDevices() where !set(device, muted) && device == current {
            throw SwitchError.failed(messageKey: "error.microphone")
        }
    }

    private func set(_ device: AudioObjectID, _ muted: Bool) -> Bool {
        if CoreAudio.isSettable(device, kAudioDevicePropertyMute) {
            return CoreAudio.set(device, kAudioDevicePropertyMute, UInt32(muted ? 1 : 0))
        }
        guard CoreAudio.isSettable(device, kAudioDevicePropertyVolumeScalar),
              let volume: Float = CoreAudio.get(device, kAudioDevicePropertyVolumeScalar) else { return false }
        let uid = CoreAudio.uid(device) ?? String(device)
        if muted {
            if volume > 0 { savedVolumes[uid] = volume }
            return CoreAudio.set(device, kAudioDevicePropertyVolumeScalar, Float(0))
        }
        guard volume == 0 else { return true }
        return CoreAudio.set(device, kAudioDevicePropertyVolumeScalar, savedVolumes.removeValue(forKey: uid) ?? 0.75)
    }

    public func observe(_ onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        CoreAudio.listen(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal) { [weak self] in
            self?.observeDefaultDevice()
            self?.onChange?()
        }
        observeDefaultDevice()
    }

    private func observeDefaultDevice() {
        guard let device = CoreAudio.defaultDevice(input: true), observed.insert(device).inserted else { return }
        for selector in [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar] {
            CoreAudio.listen(device, selector, kAudioDevicePropertyScopeInput) { [weak self] in self?.onChange?() }
        }
    }
}

/// A thin layer over the HAL's C interface.
enum CoreAudio {
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeInput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func get<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                        _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeInput) -> T? {
        var address = address(selector, scope)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buffer in
            guard AudioObjectHasProperty(object, &address),
                  AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!) == noErr else { return nil }
            return buffer[0]
        }
    }

    static func set<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: T,
                                        _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeInput) -> Bool {
        var address = address(selector, scope), value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    static func isSettable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var address = address(selector), settable: DarwinBoolean = false
        return AudioObjectHasProperty(object, &address)
            && AudioObjectIsPropertySettable(object, &address, &settable) == noErr && settable.boolValue
    }

    static func defaultDevice(input: Bool) -> AudioObjectID? {
        let selector = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        let device: AudioObjectID? = get(AudioObjectID(kAudioObjectSystemObject), selector, kAudioObjectPropertyScopeGlobal)
        return device == kAudioObjectUnknown ? nil : device
    }

    static func devices() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func hasStreams(_ device: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    static func inputDevices() -> [AudioObjectID] { devices().filter { hasStreams($0, kAudioDevicePropertyScopeInput) } }

    static func uid(_ device: AudioObjectID) -> String? {
        let value: Unmanaged<CFString>? = get(device, kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal) ?? nil
        return value?.takeRetainedValue() as String?
    }

    static func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope,
                       _ handler: @escaping @MainActor () -> Void) {
        var address = address(selector, scope)
        AudioObjectAddPropertyListenerBlock(object, &address, .main) { _, _ in MainActor.assumeIsolated(handler) }
    }
}
