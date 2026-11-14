public struct SpawnRequest: Sendable {
    var executable: String
    var arguments: [String]
    var environment: EnvironmentList
    var directory: String?
    var group: ProcessGroupPlacement
    var captureOutput: Bool
    var controlDescriptor: Int32?

    public init(
        executable: String, arguments: [String] = [], environment: EnvironmentList, directory: String? = nil,
        group: ProcessGroupPlacement = .newLeader, captureOutput: Bool = false, controlDescriptor: Int32? = nil
    ) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.directory = directory
        self.group = group
        self.captureOutput = captureOutput
        self.controlDescriptor = controlDescriptor
    }
}
