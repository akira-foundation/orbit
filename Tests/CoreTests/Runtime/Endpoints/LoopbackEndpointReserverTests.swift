import Darwin
import Synchronization
import Testing

@testable import Core

struct LoopbackEndpointReserverTests {
    private static let portAttempts = 8

    @Test(.enabled(if: Self.hasIPv6Loopback()))
    func reservesIPv4LoopbackAvoidingAnIPv6Conflict() throws {
        let occupied = try #require(Self.listenOnIPv6Loopback())
        defer { close(occupied.descriptor) }

        let endpoint = try LoopbackEndpointReserver().reserve()

        #expect(endpoint.host == "127.0.0.1")
        #expect((1024...65535).contains(endpoint.port))
        #expect(endpoint.port != occupied.port)
    }

    @Test(.enabled(if: Self.hasIPv6Loopback()))
    func defaultProbeReportsAnOccupiedIPv6Port() throws {
        let occupied = try #require(Self.listenOnIPv6Loopback())
        defer { close(occupied.descriptor) }

        #expect(LoopbackEndpointReserver.bindIPv6Loopback(port: occupied.port) == EADDRINUSE)
    }

    @Test(.enabled(if: Self.hasIPv6Loopback()))
    func defaultProbeAcceptsAPortTakenOnlyOnIPv4() throws {
        let accepted = try (0..<Self.portAttempts).contains { _ in
            let ipv4 = try TestListener.open()
            defer { ipv4.close() }
            return LoopbackEndpointReserver.bindIPv6Loopback(port: ipv4.port) == 0
        }
        #expect(accepted)
    }

    @Test(.enabled(if: Self.hasIPv6Loopback()))
    func defaultProbeReleasesThePort() throws {
        let released = try (0..<Self.portAttempts).contains { _ in
            let ipv4 = try TestListener.open()
            defer { ipv4.close() }
            return LoopbackEndpointReserver.bindIPv6Loopback(port: ipv4.port) == 0
                && LoopbackEndpointReserver.bindIPv6Loopback(port: ipv4.port) == 0
        }
        #expect(released)
    }

    @Test func reservedPortIsFreeForTheDevServer() throws {
        let released = try (0..<Self.portAttempts).contains { _ in
            let endpoint = try LoopbackEndpointReserver { _ in 0 }.reserve()
            guard let server = try? TestListener.open(port: endpoint.port) else { return false }
            server.close()
            return true
        }
        #expect(released)
    }

    @Test func ipv6CollisionRetriesAndMissingIPv6Accepts() throws {
        let collisions = Mutex<[Int]>([])
        let retrying = LoopbackEndpointReserver { port in
            collisions.withLock { probed in
                probed.append(port)
                return probed.count <= 2 ? EADDRINUSE : 0
            }
        }
        let retried = try retrying.reserve()
        let probed = collisions.withLock { $0 }
        #expect(probed.count == 3)
        #expect(retried.host == "127.0.0.1")
        #expect(retried.port == probed.last)

        let missing = Mutex(0)
        let withoutIPv6 = LoopbackEndpointReserver { _ in
            missing.withLock { calls in
                calls += 1
                return EADDRNOTAVAIL
            }
        }
        let accepted = try withoutIPv6.reserve()
        #expect(missing.withLock { $0 } == 1)
        #expect(accepted.host == "127.0.0.1")
        #expect(accepted.port > 0)

        let always = Mutex(0)
        let exhausted = LoopbackEndpointReserver { _ in
            always.withLock { calls in
                calls += 1
                return EADDRINUSE
            }
        }
        #expect(throws: RuntimeError.message("runtime: no loopback-safe port available")) {
            try exhausted.reserve()
        }
        #expect(always.withLock { $0 } == LoopbackEndpointReserver.attempts)
        #expect(LoopbackEndpointReserver.attempts == 32)
    }

    @Test func ipv4FailureNamesTheSystemError() {
        #expect(
            LoopbackEndpointReserver.ipv4Failure(EMFILE)
                == RuntimeError.message("reserve IPv4 loopback: Too many open files"))
    }

    @Test func probeReceivesTheReservedPort() throws {
        let probed = Mutex<[Int]>([])
        let reserver = LoopbackEndpointReserver { port in
            probed.withLock { $0.append(port) }
            return 0
        }
        let endpoint = try reserver.reserve()
        #expect(probed.withLock { $0 } == [endpoint.port])
    }

    private static func hasIPv6Loopback() -> Bool {
        guard let listener = listenOnIPv6Loopback() else { return false }
        close(listener.descriptor)
        return true
    }

    private static func listenOnIPv6Loopback() -> (descriptor: Int32, port: Int)? {
        let descriptor = socket(AF_INET6, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_addr = in6addr_loopback
        var length = socklen_t(MemoryLayout<sockaddr_in6>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
                bind(descriptor, generic, length) == 0 && listen(descriptor, 1) == 0
                    && getsockname(descriptor, generic, &length) == 0
            }
        }
        guard bound else {
            close(descriptor)
            return nil
        }
        return (descriptor, Int(UInt16(bigEndian: address.sin6_port)))
    }
}
