@MainActor
public struct SwitchRegistry {
    public struct Entry {
        public let descriptor: SwitchDescriptor
        let make: @MainActor () -> any SwitchItem
    }

    public private(set) var entries: [Entry] = []
    public init() {}

    /// Nothing is created until the switch is first needed.
    public mutating func register(_ descriptor: SwitchDescriptor,
                                  _ make: @escaping @MainActor (SwitchDescriptor) -> any SwitchItem) {
        precondition(self[descriptor.id] == nil, "Duplicate switch: \(descriptor.id.rawValue)")
        entries.append(Entry(descriptor: descriptor, make: { make(descriptor) }))
    }

    public subscript(id: SwitchID) -> Entry? { entries.first { $0.descriptor.id == id } }
    public var descriptors: [SwitchDescriptor] { entries.map(\.descriptor) }
}
