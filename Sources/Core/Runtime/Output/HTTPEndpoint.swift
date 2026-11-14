struct HTTPEndpoint: Sendable, Equatable {
    let scheme: String
    let host: String
    let port: Int
}
