enum OrphanedGroupCleanup {
    static func run(
        pgid: Int32, known: [ProcessIdentity], inspector: any ProcessInspector, grace: Duration,
        killWait: Duration = OwnedMemberCleanup.killWait
    ) async throws {
        var members = OrphanedMembers(pgid: pgid, known: known)
        var errors: [(any Error)?] = []
        for (signal, limit) in [(ProcessSignal.terminate, grace), (.kill, killWait)] {
            guard try await !drain(&members, with: signal, within: limit, inspector: inspector, errors: &errors)
            else { return }
        }
        throw RuntimeErrors.join([RuntimeError.groupNotEmpty] + errors) ?? RuntimeError.groupNotEmpty
    }

    private static func drain(
        _ members: inout OrphanedMembers, with signal: ProcessSignal, within limit: Duration,
        inspector: any ProcessInspector, errors: inout [(any Error)?]
    ) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: limit)
        var signalled: Set<Int32> = []
        var expired = false
        while true {
            try members.refresh(inspector: inspector)
            guard !members.isEmpty else { return true }
            guard !members.holdsOnlyStrangers else {
                let pids = members.strangers.sorted().map(String.init).joined(separator: ", ")
                throw RuntimeError.identityMismatch("group holds processes of unknown origin: \(pids)")
            }
            guard !expired else { return false }
            for member in members.signallable where !signalled.contains(member.pid) {
                do {
                    try inspector.signal(member, signal)
                    signalled.insert(member.pid)
                } catch let error where error.contains(.processGone) || error.contains(.identityMismatch("")) {
                    continue
                } catch {
                    signalled.insert(member.pid)
                    errors.append(error)
                }
            }
            expired = clock.now >= deadline
            try await clock.sleep(for: OwnedMemberCleanup.pollInterval)
        }
    }
}
