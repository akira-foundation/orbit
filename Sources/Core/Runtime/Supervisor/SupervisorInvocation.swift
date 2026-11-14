struct SupervisorInvocation: Sendable, Equatable {
    let sessionID: String
    let token: String
    let controlDescriptor: Int32
    let directory: String
    let command: [String]
}
