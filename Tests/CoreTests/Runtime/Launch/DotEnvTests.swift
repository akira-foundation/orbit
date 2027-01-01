import Foundation
import Testing

@testable import Core

struct DotEnvTests {
    @Test func parseHandlesExportCommentsAndQuoteRuns() {
        let pairs = DotEnv.parse("# c\n\nexport A=1\nB = \"two\"\nC='\"x\"'\n=skip\nD=a=b\n")
        #expect(pairs.map(\.key) == ["A", "B", "C", "D"])
        #expect(pairs.map(\.value) == ["1", "two", "\"x\"", "a=b"])
    }

    @Test(arguments: [
        ("APP_URL=\"${APP_NAME}.test\"", "APP_URL", "variable expansion"),
        ("A=\"one\" # note", "A", "unbalanced quotes"),
        ("B=plain # note", "B", "inline comment"),
        ("KEY=\"-----BEGIN KEY-----", "KEY", "multi-line value"),
        ("1BAD=x", "line 2", "invalid key"),
        ("C='a'b'", "C", "unbalanced quotes"),
        ("D=\"open", "D", "multi-line value"),
        ("E=plain\t# note", "E", "inline comment"),
        ("=x", "line 2", "invalid key"),
        ("F= # note", "F", "inline comment"),
        ("G=#note", "G", "inline comment"),
        ("H='${X}'", "H", "variable expansion"),
        ("MY-KEY=x", "line 2", "invalid key"),
        (".A=x", "line 2", "invalid key"),
        ("A B=x", "line 2", "invalid key"),
        ("KEY=\"${X}", "KEY", "multi-line value"),
        ("1BAD=\"open", "line 2", "invalid key"),
        ("1BAD=${X}", "line 2", "invalid key"),
        ("Q=\"${X}\" # note", "Q", "variable expansion"),
        ("U=${X} # note", "U", "variable expansion"),
        ("N=abc\0def", "N", "null byte"),
        ("N=\"abc\0\"", "N", "null byte"),
        ("N=${X}\0", "N", "null byte"),
        ("N=\"open\0", "N", "multi-line value"),
    ])
    func inspectSkipsWhatItDoesNotUnderstand(line: String, key: String, reason: String) throws {
        let directory = try TemporaryDirectory()
        try directory.write("KEEP=1\n\(line)\n", to: ".env")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["KEEP": "1"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: key, reason: reason)])
    }

    @Test func quotedValuesLoseOnlyTheirOuterPair() {
        let pairs = DotEnv.parse("A=\"a \\\"b\\\" c\"\nB='it''s'x\nC=\"\"\nD=a\"b\nE=x#y\nF=dots.ok\nG.H_1=v\n")
        #expect(pairs.map(\.key) == ["A", "C", "D", "E", "F", "G.H_1"])
        #expect(pairs.map(\.value) == ["a \\\"b\\\" c", "", "a\"b", "x#y", "dots.ok", "v"])
    }

    @Test func multiLineValueSkipsUntilTheClosingQuote() throws {
        let directory = try TemporaryDirectory()
        try directory.write("KEY=\"-----BEGIN\nMIIB==\nabc=\n-----END\"\nNEXT=1\n", to: ".env")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["NEXT": "1"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "KEY", reason: "multi-line value")])
    }

    @Test func quotedValuesKeepEscapedBackslashesAndHashes() {
        let pairs = DotEnv.parse("_I=\"C:\\\\\"\nJ=\"a # b\"\n")
        #expect(pairs.map(\.key) == ["_I", "J"])
        #expect(pairs.map(\.value) == ["C:\\\\", "a # b"])
    }

    @Test func multiLineValueClosesOnlyOnTheSameQuote() {
        #expect(DotEnv.parse("K=\"a\nX='\nY=b\"\nNEXT=1\n").map(\.key) == ["NEXT"])
    }

    @Test func repeatedSkipsAreAllReported() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=${X}\n", to: ".env")
        try directory.write("A=x # c\n", to: ".env.local")
        #expect(
            DotEnv.inspect(directory: directory.path).skipped == [
                DotEnvSkip(file: ".env", key: "A", reason: "variable expansion"),
                DotEnvSkip(file: ".env.local", key: "A", reason: "inline comment"),
            ])
    }

    @Test func readDropsWhatItSkips() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=1\nA=${X}\nB=2\n", to: ".env")
        #expect(ProjectEnvFile.read(directory: directory.path) == ["B": "2"])
    }

    @Test func multiLineValueIgnoresEscapedQuotesWhileSkipping() {
        let pairs = DotEnv.parse("K='a\nX=\\'\nY=b'\nNEXT=1\n")
        #expect(pairs.map(\.key) == ["NEXT"])
    }

    @Test func unclosedMultiLineValueSkipsToTheEnd() {
        #expect(DotEnv.parse("A=1\nK=\"open\nB=2\n").map(\.key) == ["A"])
    }

    @Test func byteOrderMarkIsIgnored() throws {
        let directory = try TemporaryDirectory()
        try directory.write("\u{FEFF}A=1\n", to: ".env")
        #expect(DotEnv.inspect(directory: directory.path) == DotEnvLoad(values: ["A": "1"], skipped: []))
    }

    @Test func laterSkipRemovesAnEarlierValue() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=1\nB=1\n", to: ".env")
        try directory.write("A=${X}\n", to: ".env.local")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["B": "1"])
        #expect(load.skipped == [DotEnvSkip(file: ".env.local", key: "A", reason: "variable expansion")])
    }

    @Test func laterDefinitionRestoresASkippedKey() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=${X}\nB=x # c\n", to: ".env")
        try directory.write("A=2\n", to: ".env.development")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["A": "2"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "B", reason: "inline comment")])
    }

    @Test func loadIsTheValuesOfInspect() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=1\nB=${A}\nC=\"c\"\n", to: ".env")
        try directory.write("D=4 # x\nE='e'\n", to: ".env.local")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(DotEnv.load(directory: directory.path) == load.values)
        #expect(load.values == ["A": "1", "C": "c", "E": "e"])
    }

    @Test func parseKeepsALineOf65535Bytes() {
        let line = "BIG=" + String(repeating: "x", count: 65_535 - 4)
        let pairs = DotEnv.parse("A=1\n\(line)\nB=2\n")
        #expect(pairs.map(\.key) == ["A", "BIG", "B"])
    }

    @Test func parseSkipsALineOf65536BytesAndReadsOn() {
        let line = "BIG=" + String(repeating: "x", count: 65_536 - 4)
        let pairs = DotEnv.parse("A=1\n\(line)\nB=2\n")
        #expect(pairs.map(\.key) == ["A", "B"])
    }

    @Test func inspectReportsAnOversizedLineAndReadsOn() throws {
        let directory = try TemporaryDirectory()
        let line = "BIG=" + String(repeating: "x", count: 1024 * 1024)
        try directory.write("A=1\nBIG=small\n\(line)\nB=1\n", to: ".env")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["A": "1", "B": "1"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "BIG", reason: "line too long")])
    }

    @Test func oversizedLinesKeepTrackOfMultiLineValues() {
        let filler = String(repeating: "x", count: 65_536)
        #expect(DotEnv.parse("K=\"\(filler)\nIN=1\nend\"\nNEXT=1\n").map(\.key) == ["NEXT"])
        #expect(DotEnv.parse("K=\"open\nIN=1\n\(filler)\"\nNEXT=1\n").map(\.key) == ["NEXT"])
    }

    @Test func invalidKeyThatOpensAQuoteStillSkipsItsContinuation() {
        #expect(DotEnv.parse("1BAD=\"open\nIN=1\nend\"\nNEXT=1\n").map(\.key) == ["NEXT"])
    }

    @Test func parseAcceptsAnyBlankAfterExport() {
        let pairs = DotEnv.parse("export EMPTY=\nexport\tA=1\nexport \t B=2\nexported=3\n")
        #expect(pairs.map(\.key) == ["EMPTY", "A", "B", "exported"])
        #expect(pairs.map(\.value) == ["", "1", "2", "3"])
    }

    @Test func parseReadsCRLFInsideQuotesAndMultiLineValues() {
        let pairs = DotEnv.parse("A=\"x y\"\r\nK=\"open\r\nIN=1\r\nend\"\r\nB='z'\r\n")
        #expect(pairs.map(\.key) == ["A", "B"])
        #expect(pairs.map(\.value) == ["x y", "z"])
    }

    @Test func inspectSkipsLinesThatAreNotUTF8() throws {
        let directory = try TemporaryDirectory()
        let bytes =
            Data("A=1\nNAME=caf".utf8) + Data([0xE9]) + Data("\n# ".utf8) + Data([0xE9]) + Data("\nB=café\n".utf8)
        try bytes.write(to: URL(filePath: directory.path + "/.env"))
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["A": "1", "B": "café"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "NAME", reason: "invalid encoding")])
    }

    @Test func invalidKeysNeverCarryTheTextOfTheLine() throws {
        let directory = try TemporaryDirectory()
        let pem = "KEY=-----BEGIN KEY-----\nMIIB+abc/def==\nq/Zz9=\n-----END KEY-----\n"
        try directory.write(pem + "CONFIG={\n  \"token\": \"abc=def\"\n}\n", to: ".env")
        #expect(
            DotEnv.inspect(directory: directory.path).skipped == [
                DotEnvSkip(file: ".env", key: "line 2", reason: "invalid key"),
                DotEnvSkip(file: ".env", key: "line 3", reason: "invalid key"),
                DotEnvSkip(file: ".env", key: "line 6", reason: "invalid key"),
            ])
    }

    @Test func lineNumbersCountBlankCommentAndContinuationLines() throws {
        let directory = try TemporaryDirectory()
        try directory.write("\n# c\nK=\"open\nend\"\nMY-KEY=x\n", to: ".env")
        #expect(
            DotEnv.inspect(directory: directory.path).skipped == [
                DotEnvSkip(file: ".env", key: "K", reason: "multi-line value"),
                DotEnvSkip(file: ".env", key: "line 5", reason: "invalid key"),
            ])
    }

    @Test func otherReasonsNameTheLineWhenTheKeyIsInvalid() throws {
        let directory = try TemporaryDirectory()
        let oversized = "a/b=" + String(repeating: "x", count: 65_536)
        try (Data("\(oversized)\nc/d=".utf8) + Data([0xE9]) + Data("\n".utf8))
            .write(to: URL(filePath: directory.path + "/.env"))
        #expect(
            DotEnv.inspect(directory: directory.path).skipped == [
                DotEnvSkip(file: ".env", key: "line 1", reason: "line too long"),
                DotEnvSkip(file: ".env", key: "line 2", reason: "invalid encoding"),
            ])
    }

    @Test func oversizedLineWithoutAnAssignmentIsReported() throws {
        let directory = try TemporaryDirectory()
        let filler = String(repeating: "x", count: 65_536)
        try directory.write("A=1\nshort\n\(filler)\n# \(filler)\nB=2\n", to: ".env")
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["A": "1", "B": "2"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "line 3", reason: "line too long")])
    }

    @Test func invalidEncodingInAMultiLineValueStillSkipsItsContinuation() throws {
        let directory = try TemporaryDirectory()
        let invalid = Data([0xE9])
        let bytes = Data("K=\"".utf8) + invalid + Data("\nIN=1\nX=".utf8) + invalid + Data("\nend\"\nNEXT=1\n".utf8)
        try bytes.write(to: URL(filePath: directory.path + "/.env"))
        let load = DotEnv.inspect(directory: directory.path)
        #expect(load.values == ["NEXT": "1"])
        #expect(load.skipped == [DotEnvSkip(file: ".env", key: "K", reason: "invalid encoding")])
    }

    @Test func parseReadsCRLFLines() {
        let pairs = DotEnv.parse("A=1\r\nB=2\r\n")
        #expect(pairs.map(\.key) == ["A", "B"])
        #expect(pairs.map(\.value) == ["1", "2"])
    }

    @Test func loadMergesFilesInOrderLaterWins() throws {
        let directory = try TemporaryDirectory()
        try directory.write("A=1\nB=1\n", to: ".env")
        try directory.write("B=2\n", to: ".env.local")
        try directory.write("B=4\n", to: ".env.development.local")
        #expect(DotEnv.load(directory: directory.path) == ["A": "1", "B": "4"])
    }

    @Test func loadOrdersDevelopmentBeforeDevelopmentLocal() throws {
        let directory = try TemporaryDirectory()
        try directory.write("K=local\n", to: ".env.development.local")
        try directory.write("K=development\n", to: ".env.development")
        try directory.write("K=env\n", to: ".env.local")
        #expect(DotEnv.load(directory: directory.path) == ["K": "local"])
        try FileManager.default.removeItem(atPath: directory.path + "/.env.development.local")
        #expect(DotEnv.load(directory: directory.path) == ["K": "development"])
    }

    @Test func loadIgnoresMissingFiles() throws {
        let directory = try TemporaryDirectory()
        #expect(DotEnv.load(directory: directory.path).isEmpty)
    }

    @Test func readProjectEnvReadsTheEnvFile() throws {
        let directory = try TemporaryDirectory()
        try directory.write("APP_NAME=orbit\nDB_PORT=5433\n", to: ".env")
        #expect(ProjectEnvFile.read(directory: directory.path) == ["APP_NAME": "orbit", "DB_PORT": "5433"])
    }

    @Test func readProjectEnvMissingFileIsEmpty() throws {
        let directory = try TemporaryDirectory()
        #expect(ProjectEnvFile.read(directory: directory.path).isEmpty)
    }
}
