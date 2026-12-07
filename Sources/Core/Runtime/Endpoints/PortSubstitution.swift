enum PortSubstitution {
    private static let bare = Array("$PORT".unicodeScalars)
    private static let braced = Array("${PORT".unicodeScalars)

    static func apply(_ command: String, port: Int) -> String {
        let scalars = Array(command.unicodeScalars)
        let value = String(port).unicodeScalars
        var result = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            if let end = referenceEnd(in: scalars, from: index) {
                result.append(contentsOf: value)
                index = end
            } else {
                result.append(scalars[index])
                index += 1
            }
        }
        return String(result)
    }

    private static func referenceEnd(in scalars: [Unicode.Scalar], from start: Int) -> Int? {
        if hasPrefix(braced, in: scalars, at: start) {
            return bracedEnd(in: scalars, after: start + braced.count)
        }
        guard hasPrefix(bare, in: scalars, at: start) else { return nil }
        let after = start + bare.count
        guard after == scalars.count || !isWordCharacter(scalars[after]) else { return nil }
        return after
    }

    private static func bracedEnd(in scalars: [Unicode.Scalar], after name: Int) -> Int? {
        guard name < scalars.count else { return nil }
        let defaultStart: Int
        switch scalars[name] {
        case "}": return name + 1
        case "-": defaultStart = name + 1
        case ":" where name + 1 < scalars.count && scalars[name + 1] == "-": defaultStart = name + 2
        default: return nil
        }
        return closingBrace(in: scalars, from: defaultStart).map { $0 + 1 }
    }

    private static func closingBrace(in scalars: [Unicode.Scalar], from start: Int) -> Int? {
        var depth = 1
        for index in start..<scalars.count {
            depth += scalars[index] == "{" ? 1 : scalars[index] == "}" ? -1 : 0
            if depth == 0 {
                return index
            }
        }
        return nil
    }

    private static func hasPrefix(_ prefix: [Unicode.Scalar], in scalars: [Unicode.Scalar], at start: Int) -> Bool {
        scalars.count - start >= prefix.count && scalars[start..<start + prefix.count].elementsEqual(prefix)
    }

    private static func isWordCharacter(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "_" || ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar)
    }
}
