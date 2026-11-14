import Darwin

public enum ProcessSignal: Sendable, Hashable {
    case terminate
    case kill

    var rawValue: Int32 {
        switch self {
        case .terminate: SIGTERM
        case .kill: SIGKILL
        }
    }
}
