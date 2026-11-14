struct RuntimeErrors: Error, CustomStringConvertible {
    let errors: [any Error]

    static func join(_ errors: [(any Error)?]) -> (any Error)? {
        let flattened = errors.compactMap { $0 }.flatMap { error -> [any Error] in
            (error as? RuntimeErrors)?.errors ?? [error]
        }
        switch flattened.count {
        case 0: return nil
        case 1: return flattened[0]
        default: return RuntimeErrors(errors: flattened)
        }
    }

    func contains(_ error: RuntimeError) -> Bool {
        errors.contains { $0.contains(error) }
    }

    var description: String {
        errors.map { "\($0)" }.joined(separator: "\n")
    }
}
