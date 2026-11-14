import Foundation
import Synchronization

final class RuntimeSession: Sendable {
    static let logCapacity = 2000
    static let logByteBudget = 16 * 1024 * 1024

    let projectID: String
    let sessionID: String
    private let clock: any RuntimeClock
    private let state: Mutex<SessionState>

    init(projectID: String, sessionID: String, clock: any RuntimeClock) {
        self.projectID = projectID
        self.sessionID = sessionID
        self.clock = clock
        state = Mutex(SessionState(startedAt: clock.now))
    }

    var status: ProjectStatus { state.withLock { $0.status } }
    var endpoint: Endpoint? { state.withLock { $0.endpoint } }
    var supervisor: ProcessIdentity? { state.withLock { $0.supervisor } }
    var shutdownError: (any Error)? { state.withLock { $0.shutdownError } }
    var shutdownRequested: Bool { state.withLock { $0.shutdownRequested } }
    var lastActivity: Date { state.withLock { $0.lastActivity } }
    var readyAt: Date? { state.withLock { $0.readyAt } }
    var wasRunning: Bool { state.withLock { $0.wasRunning } }
    var logTotal: Int { state.withLock { $0.logTotal } }

    func setStatus(_ status: ProjectStatus) {
        mutate { state, now in
            state.status = status
            if status == .running {
                state.readyAt = state.readyAt ?? now
                state.wasRunning = true
            }
        }
    }

    func setError(_ message: String) {
        mutate { state, _ in
            state.errorMessage = message
            state.status = .error
        }
    }

    func setShutdownError(_ error: any Error) {
        mutate { state, _ in
            state.shutdownError = error
            state.errorMessage = String(describing: error)
            state.status = .error
        }
    }

    func markStopped() {
        mutate { state, _ in state.status = .stopped }
    }

    func setSupervisor(_ identity: ProcessIdentity) {
        state.withLock { $0.supervisor = identity }
    }

    func assign(_ endpoint: Endpoint) {
        mutate { state, _ in state.endpoint = endpoint }
    }

    func addLog(_ line: LogLine) {
        mutate { state, _ in state.append(line, capacity: Self.logCapacity, byteBudget: Self.logByteBudget) }
    }

    func logs() -> [LogLine] {
        state.withLock { $0.orderedLogs }
    }

    func installStopCallback(_ callback: @escaping @Sendable () -> Void) {
        state.withLock { state in
            state.stopCallback = callback
            state.invokeStopCallback()
        }
    }

    func requestShutdown() {
        state.withLock { state in
            state.shutdownRequested = true
            state.invokeStopCallback()
        }
    }

    func requestStop() {
        let waiters = state.withLock { state in
            state.shutdownRequested = true
            state.invokeStopCallback()
            return state.releaseStop()
        }
        waiters.forEach { $0.resume() }
    }

    func stopSignal() async {
        let id = state.withLock { state in
            defer { state.nextWaiterID += 1 }
            return state.nextWaiterID
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let released = state.withLock { state in
                    guard !state.stopReleased, !Task.isCancelled else { return true }
                    state.stopWaiters[id] = continuation
                    return false
                }
                if released { continuation.resume() }
            }
        } onCancel: {
            state.withLock { $0.stopWaiters.removeValue(forKey: id) }?.resume()
        }
    }

    func snapshot(conns: Int, attempts: Int? = nil) -> SessionSnapshot {
        let now = clock.now
        return state.withLock { state in
            let live = state.status.isLive
            return SessionSnapshot(
                projectID: projectID,
                status: state.status,
                pid: state.supervisor?.pid ?? 0,
                port: state.endpoint?.port ?? 0,
                startedAt: state.startedAt,
                readyAt: state.readyAt,
                uptimeMs: live ? Self.milliseconds(from: state.startedAt, to: now) : 0,
                startupMs: state.readyAt.map { Self.milliseconds(from: state.startedAt, to: $0) },
                attempts: attempts,
                conns: conns,
                lastActivity: state.lastActivity,
                error: state.errorMessage)
        }
    }

    private func mutate(_ change: (inout SessionState, Date) -> Void) {
        let now = clock.now
        state.withLock { state in
            change(&state, now)
            state.lastActivity = now
        }
    }

    private static func milliseconds(from start: Date, to end: Date) -> Int64 {
        Int64((end.timeIntervalSince(start) * 1000).rounded(.towardZero))
    }
}
