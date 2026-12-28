import Foundation
import SneckCore

/// A switch made of closures, for those that need no state of their own.
@MainActor
final class BasicSwitch: SwitchItem {
    typealias Observer = @MainActor (@escaping @MainActor () -> Void) -> Void

    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration?
    private let read: @MainActor () async -> SwitchSnapshot
    private let write: @MainActor (Bool) async throws -> Void
    private let observe: Observer?

    init(_ descriptor: SwitchDescriptor, poll: Duration? = .seconds(3), observe: Observer? = nil,
         read: @escaping @MainActor () async -> SwitchSnapshot,
         write: @escaping @MainActor (Bool) async throws -> Void) {
        self.descriptor = descriptor
        self.visiblePollInterval = poll
        self.observe = observe
        self.read = read
        self.write = write
    }

    /// A button without a state.
    convenience init(action descriptor: SwitchDescriptor, _ run: @escaping @MainActor () async throws -> Void) {
        self.init(descriptor, poll: nil, read: { SwitchSnapshot() }, write: { _ in try await run() })
    }

    func snapshot() async -> SwitchSnapshot { await read() }
    func startObserving(_ onChange: @escaping @MainActor () -> Void) { observe?(onChange) }

    func perform(_ intent: SwitchIntent) async throws {
        switch intent {
        case .set(let on): try await write(on)
        case .trigger: try await write(true)
        case .select: break
        }
    }
}

enum Observe {
    /// Notifications other processes post.
    @MainActor
    static func distributed(_ names: String...) -> BasicSwitch.Observer {
        { onChange in
            for name in names {
                DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated(onChange)
                }
            }
        }
    }
}
