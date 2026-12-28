import Darwin

@MainActor
enum Memory {
    /// Returns freed heap pages to macOS. Closing a window frees thousands of small objects, but the
    /// allocator keeps their pages, and this app then sits idle for hours.
    static func trimSoon() {
        Task {
            // Views and animations are torn down over the next few run loop turns.
            try? await Task.sleep(for: .seconds(2))
            _ = await Task.detached(priority: .utility) { malloc_zone_pressure_relief(nil, 0) }.value
        }
    }
}
