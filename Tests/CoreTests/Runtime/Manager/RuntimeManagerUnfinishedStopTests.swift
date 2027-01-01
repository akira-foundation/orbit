import Testing

@testable import Core

struct RuntimeManagerUnfinishedStopTests {
    private func runningPastItsStop() async throws -> (ManagerHarness, ScriptedHandle) {
        let harness = try await ManagerHarness(stopIgnoredAt: [0], instantStopPolls: true)
        try await harness.manager.start(ManagerHarness.projectID)
        return (harness, try await harness.startRunning(0))
    }

    @Test func aStopThatRunsOutOfTimeFailsAndKeepsTheServicesUp() async throws {
        let (harness, handle) = try await runningPastItsStop()

        await #expect(throws: RuntimeError.groupNotEmpty) {
            try await harness.manager.stop(ManagerHarness.projectID)
        }

        #expect(harness.services.stopped.isEmpty)
        #expect(await harness.manager.isRunning(ManagerHarness.projectID))
        handle.exit()
        #expect(await Poll.until { harness.services.stopped == [ManagerHarness.projectID] })
        #expect(await harness.persists(.stopped))
    }

    @Test func stopWaitsLongerThanTheSlowestSupervisorShutdown() async throws {
        let (harness, handle) = try await runningPastItsStop()

        try? await harness.manager.stop(ManagerHarness.projectID)

        let slowest = RuntimeManager.stopGrace + RuntimeManager.orphanGrace + OwnedMemberCleanup.killWait * 3
        #expect(harness.clock.instantSlept > slowest)
        handle.exit()
    }

    @Test func restartDoesNotLaunchWhenTheStopFailed() async throws {
        let (harness, handle) = try await runningPastItsStop()

        await #expect(throws: RuntimeError.groupNotEmpty) {
            try await harness.manager.restart(ManagerHarness.projectID)
        }

        #expect(harness.launcher.specs.count == 1)
        handle.exit()
    }

    @Test func stopAfterTheReadinessWatchdogWaitsForTheSupervisor() async throws {
        let harness = try await ManagerHarness(stopIgnoredAt: [0], instantStopPolls: true)
        try await harness.manager.start(ManagerHarness.projectID)
        let handle = try await harness.launcher.handle(0)
        #expect(await harness.clock.waitForPending(RuntimeManager.readinessTimeout))
        harness.clock.advance(by: 60)
        #expect(await harness.reaches(.error))

        await #expect(throws: RuntimeError.groupNotEmpty) {
            try await harness.manager.stop(ManagerHarness.projectID)
        }

        #expect(harness.services.stopped.isEmpty)
        handle.exit()
        #expect(await Poll.until { harness.services.stopped == [ManagerHarness.projectID] })
    }
    @Test func theOldSessionDoesNotStopTheServicesOfItsSuccessor() async throws {
        let harness = try await ManagerHarness(stopIgnoredAt: [0], instantStopPolls: true)
        try await harness.manager.start(ManagerHarness.projectID)
        let old = try await harness.launcher.handle(0)
        let oldSession = harness.launcher.specs[0].sessionID
        #expect(await harness.clock.waitForPending(RuntimeManager.readinessTimeout))
        harness.clock.advance(by: 60)
        #expect(await harness.reaches(.error))
        try? await harness.manager.stop(ManagerHarness.projectID)
        harness.clock.advance(by: 11)
        try await harness.manager.start(ManagerHarness.projectID)
        let current = try await harness.startRunning(1)

        old.exit()

        #expect(await Poll.until { await harness.manager.supervising[oldSession] == nil })
        #expect(await Poll.until { await harness.manager.unfinishedStops.isEmpty })
        #expect(harness.services.stopped.isEmpty)
        current.exit()
    }

    @Test func theServicesOfAnUnfinishedStopAreStoppedOnce() async throws {
        let (harness, handle) = try await runningPastItsStop()
        try? await harness.manager.stop(ManagerHarness.projectID)

        handle.exit()
        #expect(await Poll.until { await harness.manager.supervising.isEmpty })
        #expect(harness.services.stopped == [ManagerHarness.projectID])
        #expect(await harness.manager.unfinishedStops.isEmpty)
    }

    @Test func closeStopsTheServicesOfARuntimeThatOutlivesIt() async throws {
        let harness = try await ManagerHarness(stopIgnoredAt: [0])
        try await harness.manager.start(ManagerHarness.projectID)
        let handle = try await harness.startRunning(0)

        let close = Task { await harness.manager.close() }
        #expect(await harness.clock.waitForPending(RuntimeManager.stopAllTimeout))
        harness.clock.advance(by: 3)
        await close.value

        #expect(harness.services.stopped == [ManagerHarness.projectID])
        handle.exit()
        #expect(await Poll.until { await harness.manager.supervising.isEmpty })
        #expect(harness.services.stopped == [ManagerHarness.projectID])
    }

    @Test func aLaunchThatOutlivesItsStopKeepsTheServicesUntilItsGroupIsGone() async throws {
        let harness = try await ManagerHarness(
            initialStatus: .error, stopIgnoredAt: [0], instantStopPolls: true)
        harness.launcher.holdLaunches()
        let start = Task { try await harness.manager.start(ManagerHarness.projectID) }
        #expect(await Poll.until { harness.launcher.heldLaunches == 1 })
        try await harness.manager.stop(ManagerHarness.projectID)
        harness.launcher.releaseLaunches()
        try await start.value

        #expect(harness.services.stopped.isEmpty)
        try await harness.launcher.handle(0).exit()
        #expect(await Poll.until { harness.services.stopped == [ManagerHarness.projectID] })
    }
}
