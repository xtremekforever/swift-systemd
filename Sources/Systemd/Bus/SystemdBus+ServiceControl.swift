#if os(Linux)
import Glibc

public extension SystemdBus {
  /// Mode for starting/stopping systemd units
  enum JobMode: String, Sendable {
    case replace
    case fail
    case isolate
    case ignoreDependencies = "ignore-dependencies"
    case ignoreRequirements = "ignore-requirements"
  }

  /// Start a systemd service unit
  ///
  /// - Parameters:
  ///   - service: The name of the service to start (e.g., "nginx.service")
  ///   - mode: The mode to use when starting the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func startUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "StartUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// What became of a job, as the manager's `JobRemoved` signal reports it
  struct JobResult: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
      self.rawValue = rawValue
    }

    /// The job completed: for a start job, the unit is active
    public static let done = Self(rawValue: "done")
    /// The job was cancelled before it finished
    public static let canceled = Self(rawValue: "canceled")
    /// The job's timeout was reached
    public static let timeout = Self(rawValue: "timeout")
    /// The job failed
    public static let failed = Self(rawValue: "failed")
    /// A job this one depended on failed
    public static let dependency = Self(rawValue: "dependency")
    /// The job was not applicable to the unit's state
    public static let skipped = Self(rawValue: "skipped")
  }

  /// Start a systemd unit and wait for its job to finish, as `systemctl start` does
  ///
  /// The manager's `JobRemoved` signal is matched before the job is queued, so a job that
  /// finishes before the reply arrives is not missed. A unit that is already active
  /// finishes at once with ``JobResult/done``.
  ///
  /// - Parameters:
  ///   - service: The name of the unit to start (e.g., "nginx.service")
  ///   - mode: The mode to use when starting the unit. Default is `.replace`.
  ///   - timeout: Optional timeout for the `StartUnit` call; the wait for the job has none,
  ///     and ends with `CancellationError` if the task is cancelled
  /// - Returns: The job's result: ``JobResult/done`` once the unit has started
  /// - Throws: SystemdBusError if the manager refuses the job
  func startUnitAndWait(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> JobResult {
    try await waitForJob {
      try await startUnit(service: service, mode: mode, timeout: timeout)
    }
  }

  /// Stop a systemd service unit
  ///
  /// - Parameters:
  ///   - service: The name of the service to stop (e.g., "nginx.service")
  ///   - mode: The mode to use when stopping the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func stopUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "StopUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// Reload a systemd service unit
  ///
  /// - Parameters:
  ///   - service: The name of the service to reload (e.g., "nginx.service")
  ///   - mode: The mode to use when reloading the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func reloadUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "ReloadUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// Restart a systemd service unit
  ///
  /// - Parameters:
  ///   - service: The name of the service to restart (e.g., "nginx.service")
  ///   - mode: The mode to use when restarting the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func restartUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "RestartUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// Try to restart a systemd service unit (only if already running)
  ///
  /// - Parameters:
  ///   - service: The name of the service to try to restart (e.g., "nginx.service")
  ///   - mode: The mode to use when restarting the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func tryRestartUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "TryRestartUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// Reload or restart a systemd service unit
  ///
  /// - Parameters:
  ///   - service: The name of the service to reload or restart (e.g., "nginx.service")
  ///   - mode: The mode to use when reloading or restarting the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func reloadOrRestartUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "ReloadOrRestartUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }

  /// Reload or try to restart a systemd service unit (only if already running)
  ///
  /// - Parameters:
  ///   - service: The name of the service to reload or try to restart (e.g., "nginx.service")
  ///   - mode: The mode to use when reloading or restarting the service. Default is `.replace`.
  ///   - timeout: Optional timeout for the operation
  /// - Returns: The object path of the job, if reported by systemd
  /// - Throws: SystemdBusError if the operation fails
  @discardableResult
  func reloadOrTryRestartUnit(
    service: String,
    mode: JobMode = .replace,
    timeout: Duration? = nil
  ) async throws -> ObjectPath? {
    try await callManagerMethod(
      "ReloadOrTryRestartUnit",
      fields: [service, mode.rawValue],
      timeout: timeout
    ) as? ObjectPath
  }
}

private extension SystemdBus {
  /// Runs `queue`, which queues a job and returns its path, and returns the job's result
  /// once its `JobRemoved` signal arrives.
  func waitForJob(_ queue: () async throws -> ObjectPath?) async throws -> JobResult {
    let removed = try signals(
      sender: "org.freedesktop.systemd1",
      path: "/org/freedesktop/systemd1",
      interface: "org.freedesktop.systemd1.Manager",
      member: "JobRemoved"
    )
    guard let job = try await queue() else {
      throw SystemdBusError(code: EBADMSG)
    }
    // JobRemoved (uoss): id, job, unit, result
    for await arguments in removed {
      guard arguments.count == 4, (arguments[1] as? ObjectPath)?.path == job.path,
        let result = arguments[3] as? String
      else { continue }
      return JobResult(rawValue: result)
    }
    throw CancellationError()
  }


  /// Invoke a method on the `org.freedesktop.systemd1.Manager` interface.
  @discardableResult
  func callManagerMethod(
    _ member: String,
    fields: [any Sendable] = [],
    timeout: Duration? = nil
  ) async throws -> (any Sendable)? {
    try await callMethod(
      interface: "org.freedesktop.systemd1.Manager",
      member: member,
      fields: fields,
      timeout: timeout
    )
  }
}
#endif
