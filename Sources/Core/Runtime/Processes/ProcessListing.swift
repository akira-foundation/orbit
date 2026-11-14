public struct ProcessListing: Sendable, Equatable {
    public let identities: [ProcessIdentity]
    public let unsettled: [Int32]

    func settled() throws -> [ProcessIdentity] {
        guard let pid = unsettled.first else { return identities }
        throw RuntimeError.identityMismatch("PID \(pid) did not settle")
    }
}
