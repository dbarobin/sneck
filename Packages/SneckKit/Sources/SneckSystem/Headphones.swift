import CoreAudio
import Foundation
import IOBluetooth
import SneckCore

public struct BluetoothHeadphones: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

@MainActor
public protocol HeadphonesControlling: AnyObject {
    func paired() -> [BluetoothHeadphones]
    func isConnected(_ address: String) -> Bool
    func connect(_ address: String) async throws
    func disconnect(_ address: String) async throws
    func useAsOutput(_ address: String) async
    func observe(_ onChange: @escaping @MainActor () -> Void)
}

/// Call only after Bluetooth access is granted: the first use makes macOS ask for it.
@MainActor
public final class SystemHeadphones: NSObject, HeadphonesControlling {
    private var onChange: (@MainActor () -> Void)?
    private var pending: [String: CheckedContinuation<IOReturn, Never>] = [:]

    public func paired() -> [BluetoothHeadphones] {
        (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { $0.deviceClassMajor == kBluetoothDeviceClassMajorAudio }
            .compactMap { device in
                device.addressString.map { BluetoothHeadphones(id: $0, name: device.name ?? $0) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func isConnected(_ address: String) -> Bool { IOBluetoothDevice(addressString: address)?.isConnected() ?? false }

    public func connect(_ address: String) async throws {
        guard let device = IOBluetoothDevice(addressString: address), pending[address] == nil else {
            throw SwitchError.failed(messageKey: "error.headphones")
        }
        let status = await withCheckedContinuation { continuation in
            pending[address] = continuation
            let started = device.openConnection(self)
            if started != kIOReturnSuccess { finish(address, started) }
            Task {
                try? await Task.sleep(for: .seconds(15))
                finish(address, kIOReturnTimeout)
            }
        }
        guard status == kIOReturnSuccess || device.isConnected() else { throw SwitchError.failed(messageKey: "error.headphones") }
    }

    private func finish(_ address: String, _ status: IOReturn) {
        pending.removeValue(forKey: address)?.resume(returning: status)
    }

    @objc nonisolated func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        let address = device.addressString ?? ""
        MainActor.assumeIsolated { finish(address, status) }
    }

    public func disconnect(_ address: String) async throws {
        guard IOBluetoothDevice(addressString: address)?.closeConnection() == kIOReturnSuccess else {
            throw SwitchError.failed(messageKey: "error.headphonesDisconnect")
        }
    }

    /// The audio device appears a moment after the Bluetooth connection.
    public func useAsOutput(_ address: String) async {
        let wanted = Self.normalized(address)
        for _ in 0..<12 {
            let match = CoreAudio.devices().first { device in
                CoreAudio.hasStreams(device, kAudioDevicePropertyScopeOutput)
                    && Self.normalized(CoreAudio.uid(device) ?? "").contains(wanted)
            }
            if let match {
                _ = CoreAudio.set(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, match,
                                  kAudioObjectPropertyScopeGlobal)
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private nonisolated static func normalized(_ text: String) -> String { text.lowercased().filter(\.isHexDigit) }

    public func observe(_ onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(didConnect(_:device:)))
        paired().compactMap { IOBluetoothDevice(addressString: $0.id) }.filter { $0.isConnected() }.forEach(watch)
    }

    private func watch(_ device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(didDisconnect(_:device:)))
    }

    @objc private func didConnect(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        watch(device)
        onChange?()
    }

    @objc private func didDisconnect(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        onChange?()
    }
}
