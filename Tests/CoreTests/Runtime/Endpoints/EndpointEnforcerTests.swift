import Testing

@testable import Core

struct EndpointEnforcerTests {
    private let endpoint = Endpoint(host: "127.0.0.1", port: 43127)
    private let viteFlags = ["--host", "127.0.0.1", "--port", "43127", "--strictPort"]

    @Test(arguments: [("bun run dev", true), ("npm run dev", true), ("pnpm dev", false), ("yarn dev", false)])
    func enforceEndpointForViteRunners(command: String, separated: Bool) throws {
        let enforced = try EndpointEnforcer.enforce(command, framework: "vite", localDomain: "", endpoint: endpoint)
        let expected = CommandLineSplitter.split(command) + (separated ? ["--"] : []) + viteFlags
        #expect(CommandLineSplitter.split(enforced) == expected)
    }

    @Test func sveltekitGetsTheViteFlags() throws {
        let enforced = try EndpointEnforcer.enforce(
            "npm run dev", framework: " SvelteKit ", localDomain: "app.orbit.test", endpoint: endpoint)
        #expect(enforced == "npm run dev -- --host 127.0.0.1 --port 43127 --strictPort")
        #expect(EndpointEnforcer.viteFrameworks == ["vite", "react", "vue", "svelte", "solid", "sveltekit"])
    }

    @Test func nonVitePreservesPortSubstitution() throws {
        let enforced = try EndpointEnforcer.enforce(
            "custom-server --port $PORT", framework: "custom", localDomain: "", endpoint: endpoint)
        #expect(enforced == "custom-server --port 43127")
    }

    @Test func missingFrameworkOnlySubstitutes() throws {
        let enforced = try EndpointEnforcer.enforce(
            "bun run dev --port ${PORT}", framework: nil, localDomain: "", endpoint: endpoint)
        #expect(enforced == "bun run dev --port 43127")
    }

    @Test func astroGetsAllowedHosts() throws {
        let enforced = try EndpointEnforcer.enforce(
            "bun run dev", framework: "astro", localDomain: "ui.orbit.test", endpoint: endpoint)
        #expect(enforced == "bun run dev -- --host 127.0.0.1 --port 43127 --allowed-hosts ui.orbit.test")
    }

    @Test func astroOmitsAllowedHostsWithoutDomain() throws {
        let enforced = try EndpointEnforcer.enforce(
            "bun run dev", framework: "astro", localDomain: "", endpoint: endpoint)
        #expect(enforced == "bun run dev -- --host 127.0.0.1 --port 43127")
        #expect(!enforced.contains("--allowed-hosts"))
    }

    @Test func astroNeverGetsStrictPort() throws {
        let enforced = try EndpointEnforcer.enforce(
            "pnpm dev", framework: "astro", localDomain: "ui.orbit.test", endpoint: endpoint)
        #expect(!enforced.contains("--strictPort"))
    }

    @Test(arguments: ["node server.js", "npx vite", "npm run start", "bun"])
    func unsupportedRunnerKeepsTheCommand(command: String) throws {
        let enforced = try EndpointEnforcer.enforce(
            command + " --port $PORT", framework: "vite", localDomain: "", endpoint: endpoint)
        #expect(enforced == command + " --port 43127")
    }

    @Test func runnerIsMatchedByItsBaseName() throws {
        let enforced = try EndpointEnforcer.enforce(
            "/opt/homebrew/bin/bun x dev", framework: "vue", localDomain: "", endpoint: endpoint)
        #expect(enforced == "/opt/homebrew/bin/bun x dev -- --host 127.0.0.1 --port 43127 --strictPort")
    }

    @Test(arguments: [
        ("npm run dev -- --open", "npm run dev -- --open --host 127.0.0.1 --port 43127 --strictPort"),
        ("bun run dev -- --open", "bun run dev -- --open --host 127.0.0.1 --port 43127 --strictPort"),
        ("pnpm dev -- --open", "pnpm dev --host 127.0.0.1 --port 43127 --strictPort -- --open"),
        ("yarn dev --", "yarn dev --host 127.0.0.1 --port 43127 --strictPort --"),
    ])
    func existingSeparatorIsNotRepeated(command: String, expected: String) throws {
        let enforced = try EndpointEnforcer.enforce(command, framework: "vite", localDomain: "", endpoint: endpoint)
        #expect(enforced == expected)
        #expect(CommandLineSplitter.split(enforced).filter { $0 == "--" }.count == 1)
    }

    @Test(arguments: [
        ("bun run dev --open", "bun run dev --open --host 127.0.0.1 --port 43127 --strictPort"),
        ("bun dev --base /$PORT", "bun dev --base /43127 --host 127.0.0.1 --port 43127 --strictPort"),
        ("bun run dev --mode dev", "bun run dev --mode dev --host 127.0.0.1 --port 43127 --strictPort"),
        ("bun run dev -- --mode dev", "bun run dev -- --mode dev --host 127.0.0.1 --port 43127 --strictPort"),
        ("pnpm dev --open", "pnpm dev --open --host 127.0.0.1 --port 43127 --strictPort"),
    ])
    func argumentsAfterTheScriptKeepTheFlagsEffective(command: String, expected: String) throws {
        let enforced = try EndpointEnforcer.enforce(command, framework: "vite", localDomain: "", endpoint: endpoint)
        #expect(enforced == expected)
    }

    @Test(arguments: ["npm run build:dev", "npm run devserver", "bun run dev:remote"])
    func devMustBeAWholeArgument(command: String) throws {
        let enforced = try EndpointEnforcer.enforce(command, framework: "vite", localDomain: "", endpoint: endpoint)
        #expect(enforced == command)
    }

    @Test(arguments: ["", "   ", "\"\""])
    func emptyCommandFails(command: String) {
        #expect(throws: RuntimeError.message("runtime: empty dev command")) {
            try EndpointEnforcer.enforce(command, framework: "vite", localDomain: "", endpoint: endpoint)
        }
    }

    @Test func substitutePort() {
        #expect(PortSubstitution.apply("uvicorn main:app --port $PORT", port: 4321) == "uvicorn main:app --port 4321")
        #expect(
            PortSubstitution.apply("python manage.py runserver :$PORT", port: 4321)
                == "python manage.py runserver :4321")
        #expect(PortSubstitution.apply("flask run --port ${PORT}", port: 4321) == "flask run --port 4321")
        #expect(PortSubstitution.apply("node server.js", port: 4321) == "node server.js")
    }

    @Test(arguments: [
        ("$PORTABLE", "$PORTABLE"),
        ("${PORT:-3000}", "4321"),
        ("a=$PORT,b", "a=4321,b"),
        ("$PORT_X", "$PORT_X"),
        ("${PORT-3000}", "4321"),
        ("$PORT9", "$PORT9"),
        ("$PORT", "4321"),
        ("${PORTABLE}", "${PORTABLE}"),
        ("${PORT:-3000", "${PORT:-3000"),
        ("$PORT$PORT", "43214321"),
        ("x ${PORT:-} y ${PORT} z", "x 4321 y 4321 z"),
        ("$PORTé", "4321é"),
        ("vite --port ${PORT:-${VITE_PORT}}", "vite --port 4321"),
        ("${PORT-${A:-${B}}} x", "4321 x"),
        ("${PORT:-${VITE_PORT}", "${PORT:-${VITE_PORT}"),
    ])
    func substitutePortRespectsWordBoundaries(input: String, expected: String) {
        #expect(PortSubstitution.apply(input, port: 4321) == expected)
    }
}
