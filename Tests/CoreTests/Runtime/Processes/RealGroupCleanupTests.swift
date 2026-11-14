import Darwin
import Testing

@testable import Core

struct RealGroupCleanupTests {
    private static let script = "(trap '' TERM; exec /bin/sleep 600) & exec /bin/sleep 601"

    @Test func realGroupCleanupLeavesOnlyTheLeader() async throws {
        let leader = try PosixSpawner.spawn(
            SpawnRequest(executable: "/bin/sh", arguments: ["-c", Self.script], environment: EnvironmentList([])))
        let fixture = SpawnedTestProcess(adopting: leader)
        defer { fixture.terminate() }
        let inspector = DarwinProcessInspector()
        try await waitForResistantMember(leader: leader.pid, inspector: inspector)

        try await OwnedMemberCleanup.run(
            supervisor: inspector.identity(of: leader.pid), inspector: inspector, grace: .milliseconds(20))
        #expect(try inspector.groupMembers(leader.pid).map(\.pid) == [leader.pid])

        kill(leader.pid, SIGTERM)
        #expect(try await leader.exitStatus() == .signaled(SIGTERM))
        #expect(try inspector.groupMembers(leader.pid).isEmpty)
    }

    private func waitForResistantMember(leader: Int32, inspector: DarwinProcessInspector) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while try !Set(inspector.groupMembers(leader).map(\.arguments)).isSuperset(of: [
            "/bin/sleep 600", "/bin/sleep 601",
        ]) {
            guard clock.now < deadline else { throw RuntimeError.message("group \(leader) never settled") }
            try await clock.sleep(for: .milliseconds(5))
        }
    }
}
