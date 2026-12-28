import CoreGraphics
import Foundation
import SneckCore

public struct DisplayMode: Identifiable, Hashable, Sendable {
    public let width: Int, height: Int
    public let isHiDPI: Bool
    public init(width: Int, height: Int, isHiDPI: Bool) { self.width = width; self.height = height; self.isHiDPI = isHiDPI }

    public var id: String { "\(width)x\(height)\(isHiDPI ? "@2x" : "")" }
    public var title: String { "\(width) × \(height)\(isHiDPI ? "  HiDPI" : "")" }
}

@MainActor
public protocol DisplayControlling: AnyObject {
    var modes: [DisplayMode] { get }
    var currentMode: DisplayMode? { get }
    /// `permanently: false` lasts until logout, for changes the user has yet to confirm.
    func use(_ mode: DisplayMode, permanently: Bool) throws
    func observe(_ onChange: @escaping @MainActor () -> Void)
}

/// The main display.
@MainActor
public final class SystemDisplay: DisplayControlling {
    private var onChange: (@MainActor () -> Void)?
    public init() {}

    private func describe(_ mode: CGDisplayMode) -> DisplayMode {
        DisplayMode(width: mode.width, height: mode.height, isHiDPI: mode.pixelWidth > mode.width)
    }

    private var systemModes: [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let all = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), options) as? [CGDisplayMode] ?? []
        return all.filter { $0.isUsableForDesktopGUI() }
    }

    public var modes: [DisplayMode] {
        let all = Set(systemModes.map(describe))
        // A blurry variant is only useful where no sharp one exists.
        return all.filter { $0.isHiDPI || !all.contains(DisplayMode(width: $0.width, height: $0.height, isHiDPI: true)) }
            .filter { $0.width >= 1024 }
            .sorted { ($0.width, $0.height) > ($1.width, $1.height) }
    }

    public var currentMode: DisplayMode? { CGDisplayCopyDisplayMode(CGMainDisplayID()).map(describe) }

    public func use(_ mode: DisplayMode, permanently: Bool) throws {
        let rate = CGDisplayCopyDisplayMode(CGMainDisplayID())?.refreshRate ?? 0
        let candidates = systemModes.filter { describe($0) == mode }
        // Keep the refresh rate if the new mode offers it, or else take the fastest.
        guard let target = candidates.first(where: { $0.refreshRate == rate }) ?? candidates.max(by: { $0.refreshRate < $1.refreshRate }) else {
            throw SwitchError.failed(messageKey: "error.displayMode")
        }
        var configuration: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&configuration) == .success else { throw SwitchError.failed(messageKey: "error.displayMode") }
        guard CGConfigureDisplayWithDisplayMode(configuration, CGMainDisplayID(), target, nil) == .success else {
            CGCancelDisplayConfiguration(configuration)
            throw SwitchError.failed(messageKey: "error.displayMode")
        }
        guard CGCompleteDisplayConfiguration(configuration, permanently ? .permanently : .forSession) == .success else {
            throw SwitchError.failed(messageKey: "error.displayMode")
        }
    }

    public func observe(_ onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        NotificationCenter.default.addObserver(forName: .init("NSApplicationDidChangeScreenParametersNotification"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
    }
}
