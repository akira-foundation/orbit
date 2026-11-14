public struct ProcessIdentity: Sendable, Hashable {
    public let pid: Int32
    public let pgid: Int32
    public let startID: String
    public let executable: String
    public let arguments: String

    func isSameProcess(as other: ProcessIdentity) -> Bool {
        pid == other.pid && pgid == other.pgid && startID == other.startID
    }
}
