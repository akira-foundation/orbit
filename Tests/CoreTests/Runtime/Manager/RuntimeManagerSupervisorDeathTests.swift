import Testing

@testable import Core

struct RuntimeManagerSupervisorDeathTests {
    @Test func selfHealCleansTheOldGroupBeforeItSchedulesTheRestart() async throws {
        let harness = try await ManagerHarness()
        try await harness.manager.start(ManagerHarness.projectID)
        let handle = try await harness.startRunning(0)

        handle.exit()

        #expect(await harness.clock.waitForPending(.seconds(1)))
        #expect(handle.terminations == [RuntimeManager.orphanGrace])
    }

    @Test func selfHealDoesNotRestartWhileTheOldGroupIsAlive() async throws {
        let harness = try await ManagerHarness()
        try await harness.manager.start(ManagerHarness.projectID)
        let handle = try await harness.startRunning(0)
        handle.terminationFailure = .groupNotEmpty

        handle.exit()

        #expect(await harness.reaches(.error))
        #expect(await Poll.until { await harness.manager.supervising.isEmpty })
        #expect(await harness.manager.restarts.isEmpty)
        #expect(harness.launcher.handles.count == 1)
        #expect(harness.emitted().last == .crash)
        let refusal = "self-heal not restarting, the previous process group was not cleaned up: "
        #expect(try await harness.history().contains(refusal + "\(RuntimeError.groupNotEmpty)"))
        #expect(await harness.persists(.error))
    }

    @Test func aRequestedStopAlsoCleansWhatTheSupervisorLeft() async throws {
        let harness = try await ManagerHarness()
        try await harness.manager.start(ManagerHarness.projectID)
        let handle = try await harness.startRunning(0)

        try await harness.manager.stop(ManagerHarness.projectID)

        #expect(handle.terminations == [RuntimeManager.orphanGrace])
    }
}
