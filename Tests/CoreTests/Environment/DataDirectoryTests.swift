import Foundation
import Testing

@testable import Core

@Suite struct DataDirectoryTests {
    @Test func standardDataDirectoryPerEnvironment() {
        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        let development = DataDirectory.standard(.development)
        #expect(development.root.lastPathComponent == "Orbit (Dev)")
        #expect(
            development.root.deletingLastPathComponent().standardizedFileURL == applicationSupport.standardizedFileURL)
        #expect(development.services == development.root.appendingPathComponent("services", isDirectory: true))

        let production = DataDirectory.standard(.production)
        #expect(production.root.lastPathComponent == "Orbit")
        #expect(production != development)
    }

    @Test func childPathsHangOffTheRoot() {
        let directory = DataDirectory(root: URL(fileURLWithPath: "/tmp/orbit data (x)", isDirectory: true))
        #expect(directory.services.path == "/tmp/orbit data (x)/services")
        #expect(directory.phpRun.path == "/tmp/orbit data (x)/php-run")
        #expect(directory.runtimesConfig.path == "/tmp/orbit data (x)/runtimes.json")
        #expect(directory.runtimesConfig.hasDirectoryPath == false)
    }

    @Test func storeDatabaseLivesInTheStandardDataDirectory() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let database = Store.databaseURL(in: base, environment: .development)
        #expect(database.deletingLastPathComponent().path == DataDirectory.standard(.development).root.path)
    }
}
