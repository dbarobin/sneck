import Foundation
import SneckCore

public struct ProcessResult: Sendable {
    public let status: Int32
    public let output: String
    public let error: String
    public init(status: Int32, output: String, error: String = "") {
        self.status = status
        self.output = output
        self.error = error
    }
}

public protocol ProcessRunning: Sendable {
    func run(_ path: String, _ arguments: [String]) async throws -> ProcessResult
}

extension ProcessRunning {
    /// Returns the output, and throws when the command reports a failure.
    @discardableResult
    public func check(_ path: String, _ arguments: [String]) async throws -> String {
        let result = try await run(path, arguments)
        guard result.status == 0 else {
            throw SwitchError.failed(messageKey: "error.command", detail: result.error.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.output
    }
}

public struct SystemProcessRunner: ProcessRunning {
    public init() {}

    public func run(_ path: String, _ arguments: [String]) async throws -> ProcessResult {
        try await offMain {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            let output = Pipe(), error = Pipe()
            process.standardOutput = output
            process.standardError = error
            try process.run()
            // Drain both pipes at once, or a full one would block the child.
            let errorBox = Box(Data())
            let group = DispatchGroup()
            DispatchQueue.global().async(group: group) {
                errorBox.value = error.fileHandleForReading.readDataToEndOfFile()
            }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            process.waitUntilExit()
            return ProcessResult(status: process.terminationStatus,
                                 output: String(decoding: data, as: UTF8.self),
                                 error: String(decoding: errorBox.value, as: UTF8.self))
        }
    }
}

final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

/// Runs blocking work on a dispatch queue, away from both the main thread and Swift's own pool.
public func offMain<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async { continuation.resume(with: Result { try work() }) }
    }
}

public func offMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
    }
}
