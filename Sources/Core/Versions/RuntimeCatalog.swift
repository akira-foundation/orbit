public struct RuntimeCatalog: Sendable, Equatable {
    public let node: [String]
    public let php: [String]
    public let python: [String]

    public init(node: [String], php: [String], python: [String]) {
        self.node = node
        self.php = php
        self.python = python
    }

    public static let bundled = RuntimeCatalog(
        node: ToolchainCatalog.node.map(\.version),
        php: ToolchainCatalog.php.map(\.version),
        python: ToolchainCatalog.python.map(\.version)
    )
}
