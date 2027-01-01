import Testing

@testable import Core

struct OrphanedGroupCleanupTests {
    private static let pgid: Int32 = 4100

    private func orphans(_ members: [FakeProcessInspector.Process]) -> FakeProcessInspector {
        let fake = FakeProcessInspector(supervisorPID: Self.pgid)
        members.forEach(fake.add)
        return fake
    }

    private func cleanUp(
        _ fake: FakeProcessInspector, known pids: [Int32], grace: Duration = .milliseconds(10)
    ) async throws {
        try await OrphanedGroupCleanup.run(
            pgid: Self.pgid, known: pids.map(fake.identity), inspector: fake, grace: grace, killWait: .seconds(1))
    }

    @Test func anEmptyGroupNeedsNoSignal() async throws {
        let fake = orphans([])
        try await cleanUp(fake, known: [])
        #expect(fake.signals.isEmpty)
    }

    @Test func membersThatHonourTermAreNotKilled() async throws {
        let fake = orphans([.init(pid: 4101), .init(pid: 4102)])
        try await cleanUp(fake, known: [4101, 4102], grace: .seconds(60))
        #expect(Set(fake.signals.map(\.0)) == [4101, 4102])
        #expect(fake.signals.allSatisfy { $0.1 == .terminate })
        #expect(!fake.isAlive(4101) && !fake.isAlive(4102))
    }

    @Test func aMemberThatIgnoresTermIsKilled() async throws {
        let fake = orphans([.init(pid: 4101, ignoresTerm: true)])
        try await cleanUp(fake, known: [4101])
        #expect(fake.signals.map(\.1) == [.terminate, .kill])
        #expect(!fake.isAlive(4101))
    }

    @Test func aMemberForkedAfterTheSupervisorDiedIsCleanedWhileAKnownOneLives() async throws {
        let fake = orphans([.init(pid: 4101, ignoresTerm: true), .init(pid: 4102)])
        try await cleanUp(fake, known: [4101])
        #expect(!fake.isAlive(4101) && !fake.isAlive(4102))
    }

    @Test func aGroupWithoutAKnownMemberIsNeverSignalled() async {
        let fake = orphans([.init(pid: 4101)])
        let error = await #expect(throws: (any Error).self) { try await cleanUp(fake, known: []) }
        #expect(error?.contains(.identityMismatch("")) == true)
        #expect(fake.signals.isEmpty)
        #expect(fake.isAlive(4101))
    }

    @Test func aRecycledPIDIsNotTakenForTheKnownMember() async {
        let fake = orphans([.init(pid: 4101)])
        let known = fake.identity(4101)
        fake.setStartID(4101, "recycled")
        let error = await #expect(throws: (any Error).self) {
            try await OrphanedGroupCleanup.run(
                pgid: Self.pgid, known: [known], inspector: fake, grace: .milliseconds(10), killWait: .milliseconds(10))
        }
        #expect(error?.contains(.identityMismatch("")) == true)
        #expect(fake.signals.isEmpty)
    }

    @Test func aMemberCaughtMidExecIsSignalledOnceItSettles() async throws {
        let fake = orphans([.init(pid: 4101, unstableIdentityReads: 2)])
        try await cleanUp(fake, known: [4101], grace: .seconds(60))
        #expect(fake.signals.map(\.1) == [.terminate])
        #expect(!fake.isAlive(4101))
    }

    @Test func aKnownMemberThatLeavesTheGroupIsStillKilled() async throws {
        let fake = orphans([.init(pid: 4101, ignoresTerm: true, changeGroupAfterTerm: 9100)])
        try await cleanUp(fake, known: [4101])
        #expect(fake.signals.map(\.1) == [.terminate, .kill])
        #expect(!fake.isAlive(4101))
    }

    @Test func aDescendantThatLeftTheGroupIsCleanedWithItsParent() async throws {
        let fake = orphans([.init(pid: 4101), .init(pid: 4102, pgid: 4102, ppid: 4101)])
        let recorded = OrphanedMembers.recorded(in: Self.pgid, except: Self.pgid, inspector: fake)
        #expect(recorded.map(\.pid) == [4101, 4102])
        try await cleanUp(fake, known: recorded.map(\.pid), grace: .seconds(60))
        #expect(!fake.isAlive(4101) && !fake.isAlive(4102))
    }

    @Test func aDescendantDetachedDuringTheCleanupIsCleaned() async throws {
        let fake = orphans([
            .init(pid: 4101, ignoresTerm: true), .init(pid: 4102, pgid: 4102, ppid: 4101, ignoresTerm: true),
        ])
        try await cleanUp(fake, known: [4101])
        #expect(!fake.isAlive(4101) && !fake.isAlive(4102))
    }

    @Test func descendantsOfAPIDThatWasRecycledAreNotRecorded() {
        let fake = orphans([
            .init(pid: 4101, recyclesDuringDescendantListing: true), .init(pid: 4102, pgid: 4102, ppid: 4101),
        ])
        #expect(OrphanedMembers.recorded(in: Self.pgid, except: Self.pgid, inspector: fake).map(\.pid) == [4101])
    }

    @Test func aMemberCaughtMidExecWhenRecordedIsStillRecorded() {
        let fake = orphans([.init(pid: 4101, unsettledForListings: 2)])
        #expect(OrphanedMembers.recorded(in: Self.pgid, except: Self.pgid, inspector: fake).map(\.pid) == [4101])
    }

    @Test func aGroupItsKnownMemberLeftIsNotSignalledButTheMemberIs() async {
        let fake = orphans([.init(pid: 4101, pgid: 9100, ppid: 1), .init(pid: 4102)])
        let error = await #expect(throws: (any Error).self) {
            try await cleanUp(fake, known: [4101], grace: .seconds(60))
        }
        #expect(error?.contains(.identityMismatch("")) == true)
        #expect(fake.signals.map(\.0) == [4101])
        #expect(!fake.isAlive(4101) && fake.isAlive(4102))
    }

    @Test func anUnidentifiedNewcomerKeepsTheGroupFromCountingAsEmpty() throws {
        let fake = orphans([.init(pid: 4101, ignoresTerm: true), .init(pid: 4102, unsettledForListings: 1)])
        var members = OrphanedMembers(pgid: Self.pgid, known: [fake.identity(4101)])
        try members.refresh(inspector: fake)
        #expect(!members.isEmpty && !members.holdsOnlyStrangers)
        #expect(members.signallable.map(\.pid) == [4101])
        try members.refresh(inspector: fake)
        #expect(members.signallable.map(\.pid) == [4101, 4102])
    }

    @Test func aNewcomerWaitsWhileTheKnownMemberIsMidExec() async throws {
        let fake = orphans([.init(pid: 4101, unstableIdentityReads: 2), .init(pid: 4102)])
        try await cleanUp(fake, known: [4101], grace: .seconds(60))
        #expect(!fake.isAlive(4101) && !fake.isAlive(4102))
    }

    @Test func aSurvivorOfTheKillPhaseIsReportedWithTheSignalError() async {
        let fake = orphans([
            .init(pid: 4101, ignoresTerm: true, denySignalOnce: "signal denied", survivesKillForReads: .max)
        ])
        let error = await #expect(throws: (any Error).self) { try await cleanUp(fake, known: [4101]) }
        #expect(error?.contains(.groupNotEmpty) == true)
        #expect(error?.contains(.message("signal denied")) == true)
    }
}
