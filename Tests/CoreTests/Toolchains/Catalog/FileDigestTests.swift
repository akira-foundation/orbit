import Foundation
import Testing

@testable import Core

@Suite struct FileDigestTests {
    @Test func digestOfKnownContent() throws {
        #expect(
            FileDigest.sha256(Data("abc".utf8))
                == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(FileDigest.sha256(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("orbit-digest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let empty = directory.appendingPathComponent("empty")
        try Data().write(to: empty)
        #expect(try FileDigest.sha256(ofFile: empty.path) == FileDigest.sha256(Data()))

        let content = Data((0..<(200 * 1024)).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        let file = directory.appendingPathComponent("payload.bin")
        try content.write(to: file)
        #expect(try FileDigest.sha256(ofFile: file.path) == FileDigest.sha256(content))
    }

    @Test func digestOfMissingFileThrows() {
        let error = #expect(throws: CocoaError.self) {
            try FileDigest.sha256(ofFile: "/nonexistent/orbit-\(UUID().uuidString)")
        }
        #expect(error?.code == .fileNoSuchFile)
    }
}
