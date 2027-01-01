import Testing

@testable import Core

struct RuntimeManagerServicesTests {
    @Test func servicesThatNeverStartAreGivenUpAfterTheirTimeout() async throws {
        let harness = try await ManagerHarness(holdServices: true, servicesHonourCancellation: true)
        let start = Task { try await harness.manager.start(ManagerHarness.projectID) }
        #expect(await Poll.until { harness.services.heldStarts == 1 })
        #expect(await harness.clock.waitForPending(RuntimeManager.servicesTimeout))

        harness.clock.advance(by: 59)
        #expect(await !Poll.until(within: .milliseconds(100)) { harness.services.heldStarts == 0 })
        harness.clock.advance(by: 1)
        let gaveUp = await Poll.until { harness.services.calls == ["starting p1", "cancelled p1"] }
        harness.services.releaseStarts()
        try await start.value

        #expect(gaveUp)
        #expect(harness.launcher.specs.count == 1)
        #expect(try await harness.history().contains("services start: context deadline exceeded"))
        try await harness.launcher.handle(0).exit()
    }

    @Test func aServiceThatFailsToStartIsLoggedAndTheRuntimeStillStarts() async throws {
        let harness = try await ManagerHarness(serviceEnvironment: ["SERVICE_URL": "unused"])
        harness.services.startFailure = .message("redis refused")

        try await harness.manager.start(ManagerHarness.projectID)

        #expect(harness.launcher.specs.count == 1)
        #expect(harness.launcher.specs.first?.environment?.value(of: "SERVICE_URL") == nil)
        #expect(try await harness.history().contains("services start: redis refused"))
        try await harness.launcher.handle(0).exit()
    }
}
