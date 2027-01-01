import Foundation
import Testing

@testable import Core

struct StoreReplacementTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private let store: Store
    private let owner: Project

    init() async throws {
        store = try Store.inMemory()
        owner = Self.project("owner")
        try await store.upsert(owner)
    }

    private static func project(_ name: String) -> Project {
        let analysis = ProjectAnalysis(name: name, path: "/tmp/\(name)", runtimeKind: .phpFPM, phpVersion: "8.3")
        var project = Project(analysis: analysis, slug: name, localDomain: "\(name).orbit.test")
        project.scripts = [ProjectScript(name: "dev", command: "vite")]
        project.processes = [ProcessSpec(role: .frontend, kind: .phpFPM, command: "vite")]
        return project
    }

    private func record(_ count: Int, for projectID: String) async throws {
        let timestamp = Int64(Self.now.timeIntervalSince1970) * 1_000_000_000
        try await store.appendEvents(
            (0..<count).map { EventRecord(timestamp: timestamp, projectID: projectID, stream: .stdout, text: "\($0)") })
    }

    private func expectNoBrokenReferences() async throws {
        #expect(try store.db.query("PRAGMA foreign_key_check;").isEmpty)
        #expect(try store.db.query("PRAGMA foreign_keys;").first?.int("foreign_keys") == 1)
    }

    @Test func aRefusedReplacementKeepsTheHistory() async throws {
        let third = Self.project("third")
        try await store.upsert(third)
        try await record(3, for: owner.id)
        var replacement = Self.project("replacement")
        replacement.path = third.path

        await #expect(throws: StoreError.duplicate(column: "path")) {
            try await store.upsert(replacement, replacing: owner.id)
        }

        #expect(try await store.eventCount(projectID: owner.id) == 3)
        try await expectNoBrokenReferences()
    }

    @Test func aConfirmedReplacementRemovesEverythingTheOldProjectOwned() async throws {
        let group = try await store.createGroup(named: "stack")
        try await store.addProject(owner.id, toGroup: group.id)
        try await record(3, for: owner.id)

        try await store.upsert(Self.project("replacement"), replacing: owner.id)

        #expect(try await store.eventCount(projectID: owner.id) == 0)
        #expect(try await store.groups().first?.projectIDs == [])
        try await expectNoBrokenReferences()
    }

    @Test func aReplacementInterruptedAfterItWasConfirmedIsFinishedByThePrune() async throws {
        try await record(EventRetention.batchRows * 2, for: owner.id)
        let replacement = Self.project("replacement")
        let store = store
        let ownerID = owner.id

        let replacing = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.upsert(replacement, replacing: ownerID)
        }
        #expect(try await replacing.value == replacement)
        #expect(try await store.project(id: ownerID) == nil)
        #expect(try await store.project(id: replacement.id)?.slug == "replacement")

        try await store.pruneEvents(now: Self.now)

        #expect(try await store.eventCount(projectID: ownerID) == 0)
        try await expectNoBrokenReferences()
    }

    @Test func pruneRemovesEveryOrphanBesideLiveProjects() async throws {
        for id in ["a", "b", "c", "d"] {
            var project = Self.project(id)
            project.id = id
            try await store.upsert(project)
            try await record(2, for: id)
        }
        try store.db.withoutForeignKeys {
            _ = try store.db.run("DELETE FROM projects WHERE id IN ('b', 'd');")
        }

        try await store.pruneEvents(now: Self.now)

        let owners = try store.db.query("SELECT DISTINCT project_id FROM events ORDER BY project_id;")
        #expect(owners.compactMap { $0.string("project_id") } == ["a", "c"])
    }

    @Test func pruneKeepsTheEventsThatBelongToNoProject() async throws {
        let timestamp = Int64(Self.now.timeIntervalSince1970) * 1_000_000_000
        try await store.appendEvents([EventRecord(timestamp: timestamp, text: "global")])
        try await record(2, for: owner.id)

        try await store.pruneEvents(now: Self.now)

        #expect(try store.db.query("SELECT id FROM events;").count == 3)
    }
}
