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
        guard !flags.isEmpty, let separator = runnerSeparator(parts) else {
            return substituted
        }
        return substituted + separator + flags.joined(separator: " ")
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

    private static func runnerSeparator(_ parts: [String]) -> String? {
        guard parts.count >= 2, parts.dropFirst().contains("dev") else { return nil }
        switch parts[0].split(separator: "/").last.map(String.init) {
        case "bun", "npm": return parts.contains("--") ? " " : " -- "
        case "pnpm", "yarn": return " "
        default: return nil
        }
    }
}
