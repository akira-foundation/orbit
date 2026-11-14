struct PipeLineBatch: Sendable, Equatable {
    let lines: [String]
    let overflowedLines: Int
}
