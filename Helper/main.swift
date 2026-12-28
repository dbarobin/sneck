// The root helper. launchd starts it when Sneck connects, and it exits when idle.
//   <tool> <code requirement of the client> <user id of the client>
import Foundation
import SneckHelperProtocol

@discardableResult
func pmset(_ arguments: [String]) -> (succeeded: Bool, output: String) {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: Pmset.path)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return (false, "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
}

/// All state lives on one serial queue.
final class Helper: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: HelperConstants.label)
    private let userID: uid_t
    private var connections = Set<ObjectIdentifier>()
    private var sleepHolders = Set<ObjectIdentifier>()

    init(userID: uid_t) { self.userID = userID }

    func start() {
        queue.sync {
            // Nobody can be connected yet, so a marker means the last session did not end cleanly.
            if FileManager.default.fileExists(atPath: HelperConstants.sleepMarkerPath) { allowSleep() }
        }
        scheduleIdleExit()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == userID else { return false }
        let id = ObjectIdentifier(connection)
        connection.exportedInterface = NSXPCInterface(with: HelperXPC.self)
        connection.exportedObject = Session(helper: self, id: id)
        let close: @Sendable () -> Void = { [weak self] in self?.close(id) }
        connection.invalidationHandler = close
        connection.interruptionHandler = close
        queue.sync { _ = connections.insert(id) }
        connection.resume()
        return true
    }

    private func close(_ id: ObjectIdentifier) {
        queue.sync {
            connections.remove(id)
            release(id)
        }
        scheduleIdleExit()
    }

    private func scheduleIdleExit() {
        queue.asyncAfter(deadline: .now() + 10) { [self] in
            if connections.isEmpty, sleepHolders.isEmpty { exit(0) }
        }
    }

    // MARK: Requests

    func setPowerMode(_ rawValue: Int) -> Bool {
        queue.sync {
            guard let mode = PowerMode(rawValue: rawValue),
                  let arguments = Pmset.arguments(for: mode, customOutput: pmset(["-g", "custom"]).output) else { return false }
            return pmset(arguments).succeeded
        }
    }

    func setSleepDisabled(_ disabled: Bool, for id: ObjectIdentifier) -> Bool {
        queue.sync {
            guard disabled else {
                release(id)
                return true
            }
            if sleepHolders.isEmpty {
                // Someone else's setting is not ours to undo later, so leave no marker.
                if !Pmset.isSleepDisabled(liveOutput: pmset(["-g"]).output) {
                    guard FileManager.default.createFile(atPath: HelperConstants.sleepMarkerPath, contents: nil) else { return false }
                    guard pmset(Pmset.arguments(sleepDisabled: true)).succeeded else {
                        allowSleep()
                        return false
                    }
                }
            }
            sleepHolders.insert(id)
            return true
        }
    }

    private func release(_ id: ObjectIdentifier) {
        guard sleepHolders.remove(id) != nil, sleepHolders.isEmpty,
              FileManager.default.fileExists(atPath: HelperConstants.sleepMarkerPath) else { return }
        allowSleep()
    }

    private func allowSleep() {
        if pmset(Pmset.arguments(sleepDisabled: false)).succeeded {
            try? FileManager.default.removeItem(atPath: HelperConstants.sleepMarkerPath)
        }
    }

    func uninstall() -> Bool {
        queue.sync {
            if FileManager.default.fileExists(atPath: HelperConstants.sleepMarkerPath) { allowSleep() }
            let files = [HelperConstants.plistPath, HelperConstants.toolPath]
            let removed = files.allSatisfy { (try? FileManager.default.removeItem(atPath: $0)) != nil }
            // Leave time for the reply: this ends the process.
            queue.asyncAfter(deadline: .now() + 0.5) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
                process.arguments = ["bootout", "system/\(HelperConstants.label)"]
                try? process.run()
            }
            return removed
        }
    }
}

final class Session: NSObject, HelperXPC, Sendable {
    private let helper: Helper
    private let id: ObjectIdentifier
    init(helper: Helper, id: ObjectIdentifier) { self.helper = helper; self.id = id }

    func version(reply: @escaping @Sendable (Int) -> Void) { reply(HelperConstants.version) }
    func setPowerMode(_ mode: Int, reply: @escaping @Sendable (Bool) -> Void) { reply(helper.setPowerMode(mode)) }
    func setSleepDisabled(_ disabled: Bool, reply: @escaping @Sendable (Bool) -> Void) { reply(helper.setSleepDisabled(disabled, for: id)) }
    func uninstall(reply: @escaping @Sendable (Bool) -> Void) { reply(helper.uninstall()) }
}

let arguments = CommandLine.arguments
guard getuid() == 0, arguments.count == 3, let userID = uid_t(arguments[2]) else {
    FileHandle.standardError.write(Data("This tool is started by launchd for Sneck.\n".utf8))
    exit(64)
}
let helper = Helper(userID: userID)
helper.start()
let listener = NSXPCListener(machServiceName: HelperConstants.label)
listener.setConnectionCodeSigningRequirement(arguments[1])
listener.delegate = helper
listener.resume()
dispatchMain()
