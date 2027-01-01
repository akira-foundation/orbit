enum ReadyLineHint: Sendable, Equatable {
    case assignedPort
    case otherPort(Int)
    case readyPhrase
    case none

    static func classify(_ line: String, endpoint: Endpoint) -> ReadyLineHint {
        if let reported = PortDetector.httpEndpoint(in: line)?.port ?? PortDetector.port(in: line)?.port {
            return reported == endpoint.port ? .assignedPort : .otherPort(reported)
        }
        return ReadinessDetector.looksReady(line) ? .readyPhrase : .none
    }
}
