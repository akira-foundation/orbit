import Foundation

public struct EnginePlatform: Sendable, Equatable {
    public let url: URL
    public let sha256: String
    public let binaryPath: String

    public init(url: URL, sha256: String, binaryPath: String) {
        self.url = url
        self.sha256 = sha256
        self.binaryPath = binaryPath
    }
}
