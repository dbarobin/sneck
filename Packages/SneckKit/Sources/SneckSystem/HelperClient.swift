import Foundation
import Security
import SneckCore
import SneckHelperProtocol

@MainActor
public protocol PowerHelping: AnyObject {
    func setPowerMode(_ mode: PowerMode) async throws
    func setSleepDisabled(_ disabled: Bool) async throws
}

/// Installs and talks to the root helper.
///
/// `SMAppService` daemons need an Apple-issued signature, which this app does not have yet. So the
/// helper is a classic launch daemon, installed after asking for the password once.
@MainActor
public final class HelperClient: PowerHelping {
    public enum Status: Sendable { case notInstalled, outdated, ready }

    private let runner: any ProcessRunning
    private var sleepConnection: NSXPCConnection?

    public init(runner: any ProcessRunning) { self.runner = runner }

    // MARK: Calls

    private func connect() -> NSXPCConnection {
        let connection = NSXPCConnection(machServiceName: HelperConstants.label, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: HelperXPC.self)
        connection.resume()
        return connection
    }

    private func call<T: Sendable>(_ connection: NSXPCConnection, timeout: Duration = .seconds(8),
                                   _ body: (any HelperXPC, @escaping @Sendable (T) -> Void) -> Void) async -> T? {
        await withCheckedContinuation { continuation in
            let once = Once(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in once.resume(nil) }
            guard let helper = proxy as? any HelperXPC else { return once.resume(nil) }
            body(helper) { once.resume($0) }
            Task {
                try? await Task.sleep(for: timeout)
                once.resume(nil)
            }
        }
    }

    public func status() async -> Status {
        guard FileManager.default.fileExists(atPath: HelperConstants.plistPath) else { return .notInstalled }
        let connection = connect()
        defer { connection.invalidate() }
        // No answer also means outdated: an ad-hoc signed app has a new identity after each
        // update, and the installed helper only trusts the one that installed it.
        let version: Int? = await call(connection) { $0.version(reply: $1) }
        return version == HelperConstants.version ? .ready : .outdated
    }

    private func requireHelper() async throws {
        guard await status() == .ready else { throw SwitchError.permissionRequired(.helper) }
    }

    public func setPowerMode(_ mode: PowerMode) async throws {
        try await requireHelper()
        let connection = connect()
        defer { connection.invalidate() }
        let done: Bool? = await call(connection) { $0.setPowerMode(mode.rawValue, reply: $1) }
        guard done == true else { throw SwitchError.failed(messageKey: "error.helper") }
    }

    /// The connection stays open while sleep is disabled. If Sneck quits or crashes it closes, and
    /// the helper lets the Mac sleep again.
    public func setSleepDisabled(_ disabled: Bool) async throws {
        guard disabled else {
            guard let connection = sleepConnection else { return }
            sleepConnection = nil
            let _: Bool? = await call(connection) { $0.setSleepDisabled(false, reply: $1) }
            connection.invalidate()
            return
        }
        guard sleepConnection == nil else { return }
        try await requireHelper()
        let connection = connect()
        let done: Bool? = await call(connection) { $0.setSleepDisabled(true, reply: $1) }
        guard done == true else {
            connection.invalidate()
            throw SwitchError.failed(messageKey: "error.helper")
        }
        sleepConnection = connection
    }

    // MARK: Installation

    public func install() async throws {
        let tool = Bundle.main.bundleURL.appending(path: "Contents/Library/HelperTools/\(HelperConstants.label)")
        guard let requirement = Self.ownRequirement(), let data = try? Data(contentsOf: tool) else {
            throw SwitchError.failed(messageKey: "error.helperMissing")
        }
        let script = try HelperInstallation.script(tool: tool.path, sha256: HelperInstallation.sha256(data),
                                                   requirement: requirement, userID: getuid())
        try await runAsAdministrator(script)
        // launchd may need a moment before the service answers.
        for _ in 0..<10 {
            if await status() == .ready { return }
            try? await Task.sleep(for: .milliseconds(300))
        }
        throw SwitchError.failed(messageKey: "error.helper")
    }

    public func uninstall() async throws {
        try await setSleepDisabled(false)
        if await status() == .ready {
            let connection = connect()
            defer { connection.invalidate() }
            let done: Bool? = await call(connection) { $0.uninstall(reply: $1) }
            if done == true { return }
        }
        try await runAsAdministrator(HelperInstallation.uninstallScript)
    }

    private func runAsAdministrator(_ script: String) async throws {
        let source = "do shell script \(HelperInstallation.appleScriptQuoted(script)) with prompt "
            + "\(HelperInstallation.appleScriptQuoted(tr("helper.prompt"))) with administrator privileges"
        let result = try await runner.run("/usr/bin/osascript", ["-e", source])
        if result.status == 0 { return }
        if result.error.contains("(-128)") { throw SwitchError.cancelled }
        throw SwitchError.failed(messageKey: "error.helperInstall", detail: result.error.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The running app's designated requirement: its code hash when signed ad hoc, or its
    /// identifier and team with a Developer ID.
    static func ownRequirement() -> String? {
        var code: SecCode?, staticCode: SecStaticCode?, requirement: SecRequirement?, text: CFString?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopyDesignatedRequirement(staticCode, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess else { return nil }
        return text as String?
    }
}

private final class Once<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?
    init(_ continuation: CheckedContinuation<T?, Never>) { self.continuation = continuation }

    func resume(_ value: T?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
