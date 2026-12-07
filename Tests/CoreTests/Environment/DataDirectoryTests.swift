import Foundation
import Testing

@testable import Core

@Suite struct DataDirectoryTests {
    private static let applicationSupport = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]

    @Test(arguments: [
        (OrbitEnvironment.production, "Orbit"),
        (OrbitEnvironment.development, "Orbit (Dev)"),
    ])
    func standardDataDirectoryPerEnvironment(environment: OrbitEnvironment, directoryName: String) {
        let directory = DataDirectory.standard(environment)
        #expect(directory.root.lastPathComponent == directoryName)
        #expect(
            directory.root.deletingLastPathComponent().standardizedFileURL
                == Self.applicationSupport.standardizedFileURL)
        #expect(directory.services == directory.root.appendingPathComponent("services", isDirectory: true))
    }

    @Test func environmentsGetDistinctRoots() {
        #expect(DataDirectory.standard(.production) != DataDirectory.standard(.development))
    }

    @Test func childPathsHangOffTheRoot() {
        let directory = DataDirectory.within(URL(fileURLWithPath: "/tmp/orbit data (x)"), environment: .development)
        #expect(directory.root.path == "/tmp/orbit data (x)/Orbit (Dev)")
        #expect(directory.services.path == "/tmp/orbit data (x)/Orbit (Dev)/services")
        #expect(directory.phpRun.path == "/tmp/orbit data (x)/Orbit (Dev)/php-run")
        #expect(directory.runtimesConfig.path == "/tmp/orbit data (x)/Orbit (Dev)/runtimes.json")
        #expect(directory.database.path == "/tmp/orbit data (x)/Orbit (Dev)/orbit.sqlite")
        #expect(directory.runtimesConfig.hasDirectoryPath == false)
        #expect(directory.database.hasDirectoryPath == false)
    }

    @Test(arguments: OrbitEnvironment.allCases)
    func storeDatabaseLivesInTheDataDirectory(environment: OrbitEnvironment) throws {
        let base = URL(fileURLWithPath: "/tmp/support")
        #expect(
            Store.databaseURL(in: base, environment: environment)
                == DataDirectory.within(base, environment: environment).database)
    }
}
