struct RestartPolicy: Sendable {
    static let maximumAttempts = 5
    static let maximumDelay: Duration = .seconds(16)
    static let stabilityWindow: Duration = .seconds(60)

    static func delay(forAttempt attempt: Int) -> Duration? {
        guard (1...maximumAttempts).contains(attempt) else { return nil }
        return min(.seconds(1 << (attempt - 1)), maximumDelay)
    }
}
