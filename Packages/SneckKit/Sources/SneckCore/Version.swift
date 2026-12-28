import Foundation

/// A release version such as 0.1.0. Pre-releases sort before the release itself.
public struct Version: Comparable, Sendable {
    let numbers: [Int]
    let prerelease: String?

    public init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let parts = trimmed.split(separator: "-", maxSplits: 1).map(String.init)
        guard let core = parts.first else { return nil }
        let numbers = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, !numbers.contains(nil) else { return nil }
        self.numbers = numbers.compactMap { $0 }
        prerelease = parts.count > 1 ? parts[1] : nil
    }

    private func number(_ index: Int) -> Int { index < numbers.count ? numbers[index] : 0 }

    private static func order(_ a: Version, _ b: Version) -> ComparisonResult {
        for index in 0..<max(a.numbers.count, b.numbers.count) where a.number(index) != b.number(index) {
            return a.number(index) < b.number(index) ? .orderedAscending : .orderedDescending
        }
        switch (a.prerelease, b.prerelease) {
        case (nil, nil): return .orderedSame
        case (_?, nil): return .orderedAscending
        case (nil, _?): return .orderedDescending
        case (let x?, let y?): return x.compare(y, options: .numeric)
        }
    }

    public static func < (a: Version, b: Version) -> Bool { order(a, b) == .orderedAscending }
    public static func == (a: Version, b: Version) -> Bool { order(a, b) == .orderedSame }
}
