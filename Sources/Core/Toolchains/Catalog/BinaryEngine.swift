public struct BinaryEngine: Sendable, Equatable {
    public let id: String
    public let version: String
    public let family: String
    public let format: EngineFormat
    public let platforms: [String: EnginePlatform]

    public init(
        id: String,
        version: String,
        family: String,
        format: EngineFormat,
        platforms: [String: EnginePlatform]
    ) {
        self.id = id
        self.version = version
        self.family = family
        self.format = format
        self.platforms = platforms
    }
}
