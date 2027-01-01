struct OrphanedMembers: Sendable {
    private static let recordingAttempts = 10

    private let pgid: Int32
    private var known: [Int32: ProcessIdentity]
    private var unsettled: Set<Int32> = []
    private(set) var strangers: Set<Int32> = []

    init(pgid: Int32, known: [ProcessIdentity]) {
        self.pgid = pgid
        self.known = Dictionary(known.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
    }

    static func recorded(
        in pgid: Int32, except supervisorPID: Int32, inspector: any ProcessInspector
    ) -> [ProcessIdentity] {
        var members: [Int32: ProcessIdentity] = [:]
        for _ in 0..<recordingAttempts {
            guard let group = try? inspector.groupListing(pgid) else { continue }
            let owned = group.identities.filter { $0.pid != supervisorPID }
            let descendants = owned.compactMap { confirmedDescendants(of: $0, inspector: inspector) }
            for identity in owned + descendants.flatMap(\.identities) {
                members[identity.pid] = identity
            }
            guard !(group.unsettled + descendants.flatMap(\.unsettled)).isEmpty else { break }
        }
        return members.values.sorted { $0.pid < $1.pid }
    }

    private static func confirmedDescendants(
        of member: ProcessIdentity, inspector: any ProcessInspector
    ) -> ProcessListing? {
        guard let listing = try? inspector.descendantListing(of: member.pid),
            let current = try? inspector.identity(of: member.pid), current.isSameProcess(as: member)
        else { return nil }
        return listing
    }

    var isEmpty: Bool { known.isEmpty && unsettled.isEmpty && strangers.isEmpty }

    var holdsOnlyStrangers: Bool { known.isEmpty && unsettled.isEmpty && !strangers.isEmpty }

    var signallable: [ProcessIdentity] {
        known.values.filter { !unsettled.contains($0.pid) }.sorted { $0.pid < $1.pid }
    }

    mutating func refresh(inspector: any ProcessInspector) throws {
        let previous = known
        let group = try inspector.groupListing(pgid)
        let descendants = try previous.keys.map { ($0, try inspector.descendantListing(of: $0)) }
        try confirmKnown(inspector)
        let confirmed = signallable
        strangers = []
        if confirmed.contains(where: { $0.pgid == pgid }) {
            adopt(group, notIn: previous)
        } else {
            strangers = Self.newcomers(in: group, notIn: previous)
        }
        for (parent, listing) in descendants where confirmed.contains(where: { $0.pid == parent }) {
            adopt(listing, notIn: previous)
        }
        strangers.subtract(known.keys)
        strangers.subtract(unsettled)
    }

    private mutating func adopt(_ listing: ProcessListing, notIn previous: [Int32: ProcessIdentity]) {
        for identity in listing.identities where previous[identity.pid]?.isSameProcess(as: identity) != true {
            known[identity.pid] = identity
        }
        unsettled.formUnion(listing.unsettled.filter { previous[$0] == nil })
    }

    private static func newcomers(
        in listing: ProcessListing, notIn previous: [Int32: ProcessIdentity]
    ) -> Set<Int32> {
        let joined = listing.identities.filter { previous[$0.pid]?.isSameProcess(as: $0) != true }
        return Set(joined.map(\.pid) + listing.unsettled.filter { previous[$0] == nil })
    }

    private mutating func confirmKnown(_ inspector: any ProcessInspector) throws {
        unsettled = []
        for member in known.values {
            do {
                let current = try inspector.identity(of: member.pid)
                known[member.pid] = current.isSameProcess(as: member) ? current : nil
            } catch let error where error.contains(.processGone) {
                known[member.pid] = nil
            } catch let error where error.contains(.identityMismatch("")) {
                unsettled.insert(member.pid)
            }
        }
    }
}
