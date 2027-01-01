import Foundation

enum EndpointEnforcer {
    static let viteFrameworks: Set<String> = ["vite", "react", "vue", "svelte", "solid", "sveltekit"]

    static func enforce(
        _ command: String, framework: String?, localDomain: String, endpoint: Endpoint
    ) throws -> String {
        let substituted = PortSubstitution.apply(command, port: endpoint.port)
        let parts = CommandLineSplitter.split(substituted)
        guard !parts.isEmpty else {
            throw RuntimeError.message("runtime: empty dev command")
        }
        let flags = flags(framework: framework, localDomain: localDomain, endpoint: endpoint)
        guard !flags.isEmpty, parts.dropFirst().contains("dev") else {
            return substituted
        }
        return place(flags.joined(separator: " "), in: substituted, parts: parts)
    }

    private static func flags(framework: String?, localDomain: String, endpoint: Endpoint) -> [String] {
        let address = "--host \(endpoint.host) --port \(endpoint.port)"
        let name = (framework ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if viteFrameworks.contains(name) {
            return [address, "--strictPort"]
        }
        guard name == "astro" else { return [] }
        return localDomain.isEmpty ? [address] : [address, "--allowed-hosts \(localDomain)"]
    }

    private static func place(_ flags: String, in command: String, parts: [String]) -> String {
        switch parts[0].split(separator: "/").last.map(String.init) {
        case "npm": return command + (parts.contains("--") ? " " : " -- ") + flags
        case "bun": return command + (parts.dropFirst().firstIndex(of: "dev") == parts.count - 1 ? " -- " : " ") + flags
        case "pnpm", "yarn": return placeBeforeSeparator(flags, in: command)
        default: return command
        }
    }

    private static func placeBeforeSeparator(_ flags: String, in command: String) -> String {
        let separator = command.range(of: " --(?= |$)", options: .regularExpression)
        let position = separator?.lowerBound ?? command.endIndex
        return command[..<position] + " " + flags + command[position...]
    }
}
