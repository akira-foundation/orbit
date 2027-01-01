import Darwin
import Synchronization
import Testing

@testable import Core

struct ProcessReaperTests {
    @Test func exitStatusServesWaitersRegisteredBeforeExitAndCallersAfterIt() async throws {
        let process = try PosixSpawner.spawn(
            SpawnRequest(executable: "/bin/sleep", arguments: ["30"], environment: EnvironmentList([])))
        let fixture = SpawnedTestProcess(adopting: process)
        defer { fixture.terminate() }
        async let first = process.exitStatus()
        async let second = process.exitStatus()
        try await waitForWaiters(2, on: process)
        kill(process.pid, SIGTERM)
        #expect(try await [first, second] == [.signaled(SIGTERM), .signaled(SIGTERM)])
        #expect(try await process.exitStatus() == .signaled(SIGTERM))
    }

    @Test func blockingWaitReturnsTheReapedStatusToEveryCaller() throws {
        let process = try PosixSpawner.spawn(
            SpawnRequest(executable: "/bin/sh", arguments: ["-c", "exit 5"], environment: EnvironmentList([])))
        #expect(process.waitForExit() == .exited(5))
        #expect(process.waitForExit() == .exited(5))
    }

    @Test func cancelledWaiterReturnsAndTheProcessIsStillReaped() async throws {
        let process = try PosixSpawner.spawn(
            SpawnRequest(executable: "/bin/sleep", arguments: ["30"], environment: EnvironmentList([])))
        let fixture = SpawnedTestProcess(adopting: process)
        defer { fixture.terminate() }
        let waiter = Task { try await process.exitStatus() }
        try await waitForWaiters(1, on: process)
        waiter.cancel()
        await #expect(throws: RuntimeError.cancelled) { try await waiter.value }
        #expect(process.reaper.waiterCount == 0)
        kill(process.pid, SIGKILL)
        #expect(try await process.exitStatus() == .signaled(SIGKILL))
    }

    @Test func alreadyCancelledWaiterReturnsWithoutWaiting() async throws {
        let process = try PosixSpawner.spawn(
            SpawnRequest(executable: "/bin/sleep", arguments: ["30"], environment: EnvironmentList([])))
        let fixture = SpawnedTestProcess(adopting: process)
        defer { fixture.terminate() }
        let waiter = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await process.exitStatus()
        }
        await #expect(throws: RuntimeError.cancelled) { try await waiter.value }
        #expect(process.reaper.waiterCount == 0)
    }

    @Test func waitpidFailureIsUnknownRatherThanAnExit() async throws {
        let reaper = ProcessReaper(pid: 1)
        #expect(try await reaper.exitStatus() == .unknown(ECHILD))
    }

    @Test func inspectionBeforeReapingSeesTheExitedProcessStillHoldingItsPID() async throws {
        let gate = try PosixSpawner.makePipe()
        defer { close(gate.read) }
        let process = try PosixSpawner.spawn(
            SpawnRequest(
                executable: "/bin/sh", arguments: ["-c", "read _ <&3; exit 7"], environment: EnvironmentList([]),
                controlDescriptor: gate.read))
        let signalled = Mutex<Int32?>(nil)
        let pid = process.pid
        process.reaper.beforeReaping { signalled.withLock { $0 = kill(pid, 0) } }

        close(gate.write)

        #expect(try await process.exitStatus() == .exited(7))
        #expect(signalled.withLock { $0 } == 0)
        #expect(kill(pid, 0) == -1)
    }

    private func waitForWaiters(_ count: Int, on process: SpawnedProcess) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while process.reaper.waiterCount < count {
            guard clock.now < deadline else { throw RuntimeError.message("waiters never registered") }
            try await clock.sleep(for: .milliseconds(2))
        }
    }
}
