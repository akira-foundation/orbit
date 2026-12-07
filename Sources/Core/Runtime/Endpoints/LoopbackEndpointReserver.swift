import Darwin

public struct LoopbackEndpointReserver: EndpointReserving {
    public static let attempts = 32

    private let ipv6Probe: @Sendable (Int) -> Int32

    public init() {
        self.init(ipv6Probe: Self.bindIPv6Loopback)
    }

    init(ipv6Probe: @escaping @Sendable (Int) -> Int32) {
        self.ipv6Probe = ipv6Probe
    }

    public func reserve() throws -> Endpoint {
        for _ in 0..<Self.attempts {
            let descriptor = try Self.listenOnIPv4Loopback()
            defer { close(descriptor.socket) }
            if ipv6Probe(descriptor.port) != EADDRINUSE {
                return Endpoint(host: "127.0.0.1", port: descriptor.port)
            }
        }
        throw RuntimeError.message("runtime: no loopback-safe port available")
    }

    private static func listenOnIPv4Loopback() throws -> (socket: Int32, port: Int) {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw ipv4Failure(errno) }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = in_addr_t(INADDR_LOOPBACK).bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
                bind(descriptor, generic, length) == 0 && listen(descriptor, 1) == 0
                    && getsockname(descriptor, generic, &length) == 0
            }
        }
        guard bound else {
            let failure = errno
            close(descriptor)
            throw ipv4Failure(failure)
        }
        return (descriptor, Int(UInt16(bigEndian: address.sin_port)))
    }

    static func ipv4Failure(_ code: Int32) -> RuntimeError {
        RuntimeError.message("reserve IPv4 loopback: \(String(cString: strerror(code)))")
    }

    static func bindIPv6Loopback(port: Int) -> Int32 {
        let descriptor = socket(AF_INET6, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return errno }
        defer { close(descriptor) }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        var only: Int32 = 1
        guard setsockopt(descriptor, IPPROTO_IPV6, IPV6_V6ONLY, &only, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            return errno
        }
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_addr = in6addr_loopback
        address.sin6_port = in_port_t(UInt16(port)).bigEndian
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
                bind(descriptor, generic, socklen_t(MemoryLayout<sockaddr_in6>.size)) == 0
                    && listen(descriptor, 1) == 0
            }
        }
        return bound ? 0 : errno
    }
}
