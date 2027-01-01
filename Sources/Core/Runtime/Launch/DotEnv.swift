import Foundation

enum DotEnv {
    static let files = [".env", ".env.local", ".env.development", ".env.development.local"]

    private static let maximumLineLength = 64 * 1024
    private static let newline: UInt8 = 10
    private static let carriageReturn: UInt8 = 13
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    static func parse(_ text: String) -> [(key: String, value: String)] {
        entries(Data(text.utf8))
            .filter { $0.reason == nil }
            .map { (key: $0.key, value: $0.value) }
    }

    static func inspect(directory: String) -> DotEnvLoad {
        var load = DotEnvLoad(values: [:], skipped: [])
        for file in files {
            merge(file: file, at: (directory as NSString).appendingPathComponent(file), into: &load)
        }
        return load
    }

    static func load(directory: String) -> [String: String] {
        inspect(directory: directory).values
    }

    static func read(file path: String) -> [String: String] {
        var load = DotEnvLoad(values: [:], skipped: [])
        merge(file: (path as NSString).lastPathComponent, at: path, into: &load)
        return load.values
    }

    private static func merge(file: String, at path: String, into load: inout DotEnvLoad) {
        guard let data = FileManager.default.contents(atPath: path) else {
            return
        }
        for entry in entries(data) {
            if let reason = entry.reason {
                load.values[entry.key] = nil
                load.skipped.append(DotEnvSkip(file: file, key: entry.key, reason: reason))
            } else {
                load.values[entry.key] = entry.value
                load.skipped.removeAll { $0.key == entry.key }
            }
        }
    }

    private static func entries(_ content: Data) -> [(key: String, value: String, reason: String?)] {
        var bytes = content
        if bytes.starts(with: byteOrderMark) {
            bytes = bytes.dropFirst(byteOrderMark.count)
        }
        var entries: [(key: String, value: String, reason: String?)] = []
        var openQuote: Character?
        for (index, lineBytes) in bytes.split(separator: newline, omittingEmptySubsequences: false).enumerated() {
            let lineContent = lineBytes.last == carriageReturn ? lineBytes.dropLast() : lineBytes
            let line = String(decoding: lineContent, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if let quote = openQuote {
                if firstUnescaped(quote, in: line[...]) != nil {
                    openQuote = nil
                }
                continue
            }
            if line.isEmpty || line.hasPrefix("#") {
                continue
            }
            let lineLabel = "line \(index + 1)"
            let isTooLong = lineBytes.count >= maximumLineLength
            guard let assignment = assignment(from: line) else {
                if isTooLong {
                    entries.append((key: lineLabel, value: "", reason: "line too long"))
                }
                continue
            }
            openQuote = unclosedQuote(in: assignment.value)
            let label = isValidKey(assignment.key) ? assignment.key : lineLabel
            if isTooLong {
                entries.append((key: label, value: assignment.value, reason: "line too long"))
                continue
            }
            if String(validating: lineContent, as: UTF8.self) == nil {
                entries.append((key: label, value: assignment.value, reason: "invalid encoding"))
                continue
            }
            entries.append(entry(key: label, value: assignment.value))
        }
        return entries
    }

    private static func assignment(from trimmedLine: String) -> (key: String, value: String)? {
        var line = trimmedLine
        if line.hasPrefix("export ") || line.hasPrefix("export\t") {
            line = String(line.dropFirst("export ".count))
        }
        guard let separator = line.firstIndex(of: "=") else {
            return nil
        }
        let key = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines)
        let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return (key: key, value: value)
    }

    private static func entry(key: String, value: String) -> (key: String, value: String, reason: String?) {
        if !isValidKey(key) {
            return (key: key, value: value, reason: "invalid key")
        }
        if unclosedQuote(in: value) != nil {
            return (key: key, value: value, reason: "multi-line value")
        }
        if value.contains("\0") {
            return (key: key, value: value, reason: "null byte")
        }
        if value.contains("${") {
            return (key: key, value: value, reason: "variable expansion")
        }
        if let quote = value.first, quote == "\"" || quote == "'" {
            let inner = value.dropFirst()
            guard let closing = firstUnescaped(quote, in: inner), inner.index(after: closing) == inner.endIndex else {
                return (key: key, value: value, reason: "unbalanced quotes")
            }
            return (key: key, value: String(inner[..<closing]), reason: nil)
        }
        if value.hasPrefix("#") || value.contains(" #") || value.contains("\t#") {
            return (key: key, value: value, reason: "inline comment")
        }
        return (key: key, value: value, reason: nil)
    }

    private static func unclosedQuote(in value: String) -> Character? {
        guard let quote = value.first, quote == "\"" || quote == "'" else {
            return nil
        }
        return firstUnescaped(quote, in: value.dropFirst()) == nil ? quote : nil
    }

    private static func firstUnescaped(_ quote: Character, in text: Substring) -> String.Index? {
        var escaped = false
        for index in text.indices {
            if escaped {
                escaped = false
                continue
            }
            if text[index] == quote {
                return index
            }
            escaped = text[index] == "\\"
        }
        return nil
    }

    private static func isValidKey(_ key: String) -> Bool {
        guard let first = key.unicodeScalars.first, first == "_" || isLetter(first) else {
            return false
        }
        return key.unicodeScalars.allSatisfy { $0 == "_" || $0 == "." || isLetter($0) || ("0"..."9").contains($0) }
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
    }
}
