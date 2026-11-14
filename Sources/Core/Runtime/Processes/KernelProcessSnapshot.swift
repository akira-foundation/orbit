struct KernelProcessSnapshot: Sendable, Equatable {
    let pid: Int32
    let pgid: Int32
    let ppid: Int32
    let startID: String
    let command: String

    func isSameProcess(as other: KernelProcessSnapshot) -> Bool {
        pid == other.pid && pgid == other.pgid && startID == other.startID
    }
}
