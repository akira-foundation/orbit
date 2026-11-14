import Foundation

public struct DataDirectory: Sendable, Equatable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static func standard(_ environment: OrbitEnvironment) -> DataDirectory {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DataDirectory(root: base.appendingPathComponent(environment.dataDirectoryName, isDirectory: true))
    }

    public var services: URL {
        root.appendingPathComponent("services", isDirectory: true)
    }

    public var phpRun: URL {
        root.appendingPathComponent("php-run", isDirectory: true)
    }

    public var runtimesConfig: URL {
        root.appendingPathComponent("runtimes.json", isDirectory: false)
    }
}
