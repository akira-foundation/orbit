import Foundation

public final class SpawnedProcess: Sendable {
    public let pid: Int32
    let stdout: FileHandle?
    let stderr: FileHandle?
    let reaper: ProcessReaper

    init(pid: Int32, stdout: FileHandle?, stderr: FileHandle?) {
        self.pid = pid
        self.stdout = stdout
        self.stderr = stderr
        reaper = ProcessReaper(pid: pid)
    }

    public func exitStatus() async throws -> ExitStatus {
        try await reaper.exitStatus()
    }

    func waitForExit() -> ExitStatus {
        reaper.waitForExit()
    }
}
