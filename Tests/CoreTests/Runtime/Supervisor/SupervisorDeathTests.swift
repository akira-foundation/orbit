import Darwin
import Testing

@testable import Core

struct SupervisorDeathTests {
    @Test func membersLeftByAKilledSupervisorAreTerminated() async throws {
        let runtime = try await SupervisedRuntime.start(SupervisedRuntime.holds, grace: .milliseconds(20))
        defer { runtime.cleanUp() }
        #expect(runtime.grandchild != nil)

        try DarwinProcessInspector().signal(runtime.handle.identity, .kill)
        await #expect(throws: (any Error).self) { try await runtime.handle.wait() }
        try await runtime.handle.terminateRemainingMembers(grace: .milliseconds(20))

        #expect(await SupervisedRuntime.groupIsEmpty(runtime.handle.identity.pgid, within: .seconds(5)))
        #expect(await runtime.grandchildGone())
    }
}
