import Foundation

public enum ToolchainCatalog {
    public static let platform = "darwin/arm64"

    private static let pythonRelease = "20260623"

    public static let node: [BinaryEngine] = [
        nodeEngine("24.18.0", sha256: "e1a97e14c99c803e96c7339403282ea05a499c32f8d83defe9ef5ec66f979ed1"),
        nodeEngine("22.23.1", sha256: "ef28d8fab2c0e4314522d4bb1b7173270aa3937e93b92cb7de79c112ac1fa953"),
        nodeEngine("20.20.2", sha256: "466e05f3477c20dfb723054dfebffe55bc74660ee77f612166fca121dacb65b6"),
    ]

    public static let php: [BinaryEngine] = ["8.5.8", "8.4.23", "8.3.32"].map { version in
        BinaryEngine(
            id: "php-\(majorMinor(version))", version: version, family: "php", format: .tree, platforms: [:])
    }

    public static let python: [BinaryEngine] = [
        pythonEngine("3.13.14", sha256: "804c86c8665b18eb0df5070a79d828229018d145baea38a71a5c74c03f9b11d4"),
        pythonEngine("3.12.13", sha256: "3724aa4dafb5f7b6c2cf98e89914e4248dc6bd2fe40407df4a2d73de99615f16"),
        pythonEngine("3.11.15", sha256: "d2324bfd1a7b9fc44ccd884c3a2505bcab6691dbfd4f8270e10c50aaa4e19506"),
    ]

    public static let composer = BinaryEngine(
        id: "composer",
        version: "2.10.2",
        family: "composer",
        format: .rawBinary,
        platforms: [
            platform: EnginePlatform(
                url: url("https://getcomposer.org/download/2.10.2/composer.phar"),
                sha256: "5ee7125f8a30a34d246cefdc0bc85b8a783b28f2aec968994118512350d28027",
                binaryPath: "composer.phar"
            )
        ]
    )

    public static func node(version: String) -> BinaryEngine? {
        node.first { $0.version == version }
    }

    public static func php(version: String) -> BinaryEngine? {
        php.first { $0.version == version }
    }

    public static func python(version: String) -> BinaryEngine? {
        python.first { $0.version == version }
    }

    private static func nodeEngine(_ version: String, sha256: String) -> BinaryEngine {
        let archive = "node-v\(version)-darwin-arm64"
        return BinaryEngine(
            id: "node-\(version.split(separator: ".")[0])",
            version: version,
            family: "node",
            format: .tree,
            platforms: [
                platform: EnginePlatform(
                    url: url("https://nodejs.org/dist/v\(version)/\(archive).tar.gz"),
                    sha256: sha256,
                    binaryPath: "\(archive)/bin/node"
                )
            ]
        )
    }

    private static func pythonEngine(_ version: String, sha256: String) -> BinaryEngine {
        let base = "https://github.com/astral-sh/python-build-standalone/releases/download/\(pythonRelease)"
        let archive = "cpython-\(version)+\(pythonRelease)-aarch64-apple-darwin-install_only.tar.gz"
        return BinaryEngine(
            id: "python-\(majorMinor(version))",
            version: version,
            family: "python",
            format: .tree,
            platforms: [
                platform: EnginePlatform(
                    url: url("\(base)/\(archive)"), sha256: sha256, binaryPath: "python/bin/python3")
            ]
        )
    }

    private static func majorMinor(_ version: String) -> String {
        version.split(separator: ".").prefix(2).joined(separator: ".")
    }

    private static func url(_ string: String) -> URL {
        guard let url = URL(string: string) else { preconditionFailure("invalid catalog URL: \(string)") }
        return url
    }
}
