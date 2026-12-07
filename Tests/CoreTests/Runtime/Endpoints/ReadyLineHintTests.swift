import Testing

@testable import Core

struct ReadyLineHintTests {
    private let endpoint = Endpoint(host: "127.0.0.1", port: 5173)

    @Test func otherPortIsReported() {
        #expect(ReadyLineHint.classify("Local: http://localhost:5174/", endpoint: endpoint) == .otherPort(5174))
    }

    @Test(arguments: [
        "Local: http://0.0.0.0:5173/",
        "Local: http://localhost:5173/",
        "Local: https://127.0.0.1:5173/",
        "  \u{1B}[32m➜\u{1B}[39m  Local:   \u{1B}[36mhttp://[::1]:5173/\u{1B}[39m",
    ])
    func assignedPortOnAnyHostIsAHint(line: String) {
        #expect(ReadyLineHint.classify(line, endpoint: endpoint) == .assignedPort)
    }

    @Test func urlOnAnyHostIsReadForItsPort() {
        #expect(ReadyLineHint.classify("Network: http://192.168.1.10:5174/", endpoint: endpoint) == .otherPort(5174))
        #expect(
            ReadyLineHint.classify("Server running at http://app.orbit.test:5173", endpoint: endpoint) == .assignedPort)
    }

    @Test func portWithoutURLIsClassifiedByItsValue() {
        #expect(ReadyLineHint.classify("Server listening at port: 5174", endpoint: endpoint) == .otherPort(5174))
        #expect(ReadyLineHint.classify("Server listening at port: 5173", endpoint: endpoint) == .assignedPort)
    }

    @Test func genericReadinessIsOnlyAPhrase() {
        #expect(ReadyLineHint.classify("compiled successfully", endpoint: endpoint) == .readyPhrase)
        #expect(ReadyLineHint.classify("compiling...", endpoint: endpoint) == ReadyLineHint.none)
    }

    @Test func conflictLinesAreNotAPort() {
        let line = "Port 5173 is in use, trying another one..."
        #expect(ReadyLineHint.classify(line, endpoint: endpoint) == ReadyLineHint.none)
    }
}
