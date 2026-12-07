public struct DotEnvLoad: Sendable, Equatable {
    public var values: [String: String]
    public var skipped: [DotEnvSkip]
}
