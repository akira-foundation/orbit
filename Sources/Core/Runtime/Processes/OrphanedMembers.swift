struct OrphanedMembers: Sendable {
    private let pgid: Int32
    private var known: [Int32: ProcessIdentity]
    private var unsettled: Set<Int32> = []

    init(pgid: Int32, known: [ProcessIdentity]) {
        self.pgid = pgid
        self.known = Dictionary(known.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
    }

    var isEmpty: Bool { known.isEmpty && unsettled.isEmpty }

    var signallable: [ProcessIdentity] {
        known.values.filter { !unsettled.contains($0.pid) }.sorted { $0.pid < $1.pid }
    }

    mutating func refresh(inspector: any ProcessInspector) throws {
        let listing = try inspector.groupListing(pgid)
        let previous = known
        let groupIsOurs = try confirmKnown(inspector)
        let joined = listing.identities.filter { previous[$0.pid]?.isSameProcess(as: $0) != true }
        let unidentified = listing.unsettled.filter { previous[$0] == nil }
        let newcomers = joined.map(\.pid) + unidentified
        guard !newcomers.isEmpty else { return }
        guard groupIsOurs else {
            guard !unsettled.isEmpty else {
                let pids = newcomers.sorted().map(String.init).joined(separator: ", ")
                throw RuntimeError.identityMismatch("group \(pgid) holds processes of unknown origin: \(pids)")
            }
            return
        }
        joined.forEach { known[$0.pid] = $0 }
        unsettled.formUnion(unidentified)
    }

    private mutating func confirmKnown(_ inspector: any ProcessInspector) throws -> Bool {
        unsettled = []
        var groupIsOurs = false
        for member in known.values {
            do {
                let current = try inspector.identity(of: member.pid)
                known[member.pid] = current.isSameProcess(as: member) ? current : nil
                groupIsOurs = groupIsOurs || (known[member.pid] != nil && current.pgid == pgid)
            } catch let error where error.contains(.processGone) {
                known[member.pid] = nil
            } catch let error where error.contains(.identityMismatch("")) {
                unsettled.insert(member.pid)
            }
        }
        return groupIsOurs
    }
}
