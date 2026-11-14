import Testing

@testable import Core

@Suite struct ToolchainCatalogTests {
    private static func isHexDigest(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    @Test func nodeCatalogEntries() throws {
        #expect(ToolchainCatalog.node.map(\.id) == ["node-24", "node-22", "node-20"])
        for engine in ToolchainCatalog.node {
            #expect(engine.family == "node")
            #expect(engine.format == .tree)
            #expect(Array(engine.platforms.keys) == [ToolchainCatalog.platform])
            let platform = try #require(engine.platforms["darwin/arm64"])
            #expect(Self.isHexDigest(platform.sha256))
            #expect(platform.binaryPath.hasSuffix("/bin/node"))
            #expect(platform.binaryPath == "node-v\(engine.version)-darwin-arm64/bin/node")
            #expect(
                platform.url.absoluteString
                    == "https://nodejs.org/dist/v\(engine.version)/node-v\(engine.version)-darwin-arm64.tar.gz")
        }
        let node22 = try #require(ToolchainCatalog.node(version: "22.23.1")?.platforms["darwin/arm64"])
        #expect(node22.sha256 == "ef28d8fab2c0e4314522d4bb1b7173270aa3937e93b92cb7de79c112ac1fa953")
    }

    @Test func nodeVersionsNewestFirst() {
        #expect(ToolchainCatalog.node.map(\.version) == ["24.18.0", "22.23.1", "20.20.2"])
    }

    @Test func toolchainCatalogHoldsOnlyRuntimeFamilies() {
        let engines =
            ToolchainCatalog.node + ToolchainCatalog.php + ToolchainCatalog.python + [ToolchainCatalog.composer]
        let families = Set(engines.map(\.family))
        #expect(families.isSubset(of: ["node", "php", "python", "composer"]))
        #expect(ToolchainCatalog.platform == "darwin/arm64")
    }

    @Test func nodeEngineForVersion() {
        #expect(ToolchainCatalog.node(version: "22.23.1")?.id == "node-22")
        #expect(ToolchainCatalog.node(version: "1.0.0") == nil)
    }

    @Test func phpVersionsAndEngineForVersion() {
        #expect(ToolchainCatalog.php.map(\.version) == ["8.5.8", "8.4.23", "8.3.32"])
        #expect(ToolchainCatalog.php.map(\.id) == ["php-8.5", "php-8.4", "php-8.3"])
        #expect(ToolchainCatalog.php(version: "8.4.23")?.id == "php-8.4")
        #expect(ToolchainCatalog.php(version: "7.4.0") == nil)
        for engine in ToolchainCatalog.php {
            #expect(engine.family == "php")
            #expect(engine.format == .tree)
            #expect(engine.platforms.isEmpty)
        }
    }

    @Test func composerEngineHasPinnedChecksum() throws {
        let composer = ToolchainCatalog.composer
        #expect(composer.id == "composer")
        #expect(composer.version == "2.10.2")
        #expect(composer.family == "composer")
        #expect(composer.format == .rawBinary)
        let platform = try #require(composer.platforms["darwin/arm64"])
        #expect(platform.sha256 == "5ee7125f8a30a34d246cefdc0bc85b8a783b28f2aec968994118512350d28027")
        #expect(Self.isHexDigest(platform.sha256))
        #expect(platform.url.absoluteString == "https://getcomposer.org/download/2.10.2/composer.phar")
        #expect(platform.binaryPath == "composer.phar")
    }

    @Test func pythonVersionsPinned() throws {
        #expect(ToolchainCatalog.python.map(\.version) == ["3.13.14", "3.12.13", "3.11.15"])
        #expect(ToolchainCatalog.python.map(\.id) == ["python-3.13", "python-3.12", "python-3.11"])
        for engine in ToolchainCatalog.python {
            #expect(engine.family == "python")
            #expect(engine.format == .tree)
            #expect(Array(engine.platforms.keys) == ["darwin/arm64"])
            let platform = try #require(engine.platforms["darwin/arm64"])
            #expect(Self.isHexDigest(platform.sha256))
            #expect(platform.binaryPath == "python/bin/python3")
            #expect(platform.url.absoluteString.hasSuffix("install_only.tar.gz"))
            #expect(
                platform.url.absoluteString
                    == "https://github.com/astral-sh/python-build-standalone/releases/download/20260623/"
                    + "cpython-\(engine.version)+20260623-aarch64-apple-darwin-install_only.tar.gz")
        }
        let python311 = try #require(ToolchainCatalog.python(version: "3.11.15")?.platforms["darwin/arm64"])
        #expect(python311.sha256 == "d2324bfd1a7b9fc44ccd884c3a2505bcab6691dbfd4f8270e10c50aaa4e19506")
    }

    @Test func pythonEngineUnknownVersion() {
        #expect(ToolchainCatalog.python(version: "2.7.18") == nil)
        #expect(ToolchainCatalog.python(version: "3.12.13")?.id == "python-3.12")
    }

    @Test func bundledCatalogMatchesTheToolchainCatalog() {
        #expect(RuntimeCatalog.bundled.node == ToolchainCatalog.node.map(\.version))
        #expect(RuntimeCatalog.bundled.php == ToolchainCatalog.php.map(\.version))
        #expect(RuntimeCatalog.bundled.python == ToolchainCatalog.python.map(\.version))
    }
}
