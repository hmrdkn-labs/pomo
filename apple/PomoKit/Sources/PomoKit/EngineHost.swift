/// Opens the Core once per process. The app's screens and the Lock Screen button are two ways into the same process,
/// and two Cores on one store would not see each other's events.
public actor EngineHost {
    private let open: @Sendable () async throws -> PomoEngine
    private var opening: Task<PomoEngine, Error>?

    public init(open: @escaping @Sendable () async throws -> PomoEngine) { self.open = open }

    /// The one engine. Callers during the opening wait for it; after a failure the next call opens again.
    public func engine() async throws -> PomoEngine {
        if let opening { return try await opening.value }
        let task = Task {
            do { return try await open() } catch {
                // Before anyone hears of the failure, so whoever tries again does not get this one.
                opening = nil
                throw error
            }
        }
        opening = task
        return try await task.value
    }
}
