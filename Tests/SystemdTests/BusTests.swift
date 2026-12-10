#if os(Linux)
    import CSystemd
    import SystemPackage
    import XCTest

    @testable import Systemd

    final class BusTests: XCTestCase {
        private func systemBus() throws -> SystemdBus {
            do {
                return try SystemdBus.system
            } catch {
                throw XCTSkip("no system bus: \(error)")
            }
        }

        func testMethodCallsAutoStartUnlessTold() async throws {
            let bus = try systemBus()
            for autoStart in [true, false] {
                let message = try await bus.newMethodCall(
                    destination: "org.freedesktop.DBus",
                    path: "/org/freedesktop/DBus",
                    interface: "org.freedesktop.DBus.Peer",
                    member: "Ping",
                    autoStart: autoStart
                )
                let flag = try message.withMessagePointer { sd_bus_message_get_auto_start($0) }
                XCTAssertEqual(flag != 0, autoStart)
            }
        }

        func testGetPropertyWithoutAutoStart() async throws {
            let bus = try systemBus()
            let features = try await bus.getProperty(
                destination: "org.freedesktop.DBus",
                path: "/org/freedesktop/DBus",
                interface: "org.freedesktop.DBus",
                member: "Features",
                autoStart: false,
                timeout: .seconds(1)
            )
            XCTAssertNotNil(features as? [any Sendable])
        }

        /// A peer that never answers, so a call to it can only end by timing out.
        private final class SilentPeer: @unchecked Sendable {
            let bus: OpaquePointer
            let name: String

            init() throws {
                var bus: OpaquePointer!
                guard sd_bus_open_user(&bus) >= 0 else { throw XCTSkip("no user bus") }
                var unique: UnsafePointer<CChar>!
                guard sd_bus_get_unique_name(bus, &unique) >= 0 else { throw XCTSkip("no unique name") }
                self.bus = bus
                name = String(cString: unique)
            }

            deinit { sd_bus_flush_close_unref(bus) }
        }

        func testCallsTimeOut() async throws {
            let peer = try SilentPeer()
            let bus = try SystemdBus.user
            let start = ContinuousClock.now
            do {
                _ = try await bus.callMethod(
                    destination: peer.name,
                    path: "/",
                    interface: "org.freedesktop.DBus.Peer",
                    member: "Ping",
                    timeout: .milliseconds(200)
                )
                XCTFail("a silent peer replied")
            } catch let error as SystemdBusError {
                XCTAssertEqual(error.code, .timedOut)
            }
            XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
            withExtendedLifetime(peer) {}
        }

        private func userBus() throws -> SystemdBus {
            do {
                return try SystemdBus.openUser()
            } catch {
                throw XCTSkip("no user bus: \(error)")
            }
        }

        /// The first element of `stream`, or nil if none arrives within `timeout`.
        private func first<Element: Sendable>(
            of stream: AsyncStream<Element>,
            within timeout: Duration = .seconds(5)
        ) async -> Element? {
            await withTaskGroup(of: Element?.self) { group in
                group.addTask { await stream.first { _ in true } }
                group.addTask {
                    try? await Task.sleep(for: timeout)
                    return nil
                }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }
        }

        /// Emits `member` on /org/example/Test with a string and a uint32 from `bus`.
        private func emit(_ member: String, from bus: OpaquePointer) throws {
            var m: OpaquePointer?
            XCTAssertGreaterThanOrEqual(
                sd_bus_message_new_signal(bus, &m, "/org/example/Test", "org.example.Test", member), 0)
            defer { sd_bus_message_unref(m) }
            var number = UInt32(7)
            XCTAssertGreaterThanOrEqual(sd_bus_message_append_basic(m, CChar(SD_BUS_TYPE_STRING), "x"), 0)
            XCTAssertGreaterThanOrEqual(sd_bus_message_append_basic(m, CChar(SD_BUS_TYPE_UINT32), &number), 0)
            XCTAssertGreaterThanOrEqual(sd_bus_send(bus, m, nil), 0)
            XCTAssertGreaterThanOrEqual(sd_bus_flush(bus), 0)
        }

        func testSignalsDeliverOnlyWhatMatches() async throws {
            let emitter = try SilentPeer()
            let bus = try userBus()
            let signals = try await bus.signals(
                path: "/org/example/Test",
                interface: "org.example.Test",
                member: "Ping"
            )
            // the match is in place once a call sent after it has its reply
            _ = try await bus.callMethod(
                destination: "org.freedesktop.DBus",
                path: "/org/freedesktop/DBus",
                interface: "org.freedesktop.DBus.Peer",
                member: "Ping",
                timeout: .seconds(1)
            )
            try emit("Other", from: emitter.bus)
            try emit("Ping", from: emitter.bus)
            let arguments = await first(of: signals)
            XCTAssertEqual(arguments?.count, 2)
            XCTAssertEqual(arguments?.first as? String, "x")
            XCTAssertEqual(arguments?.last as? UInt32, 7)
        }

        /// Starting a unit that is already active queues a job that finishes at once.
        func testStartUnitAndWaitReturnsTheJobsResult() async throws {
            let bus = try userBus()
            do {
                let result = try await bus.startUnitAndWait(service: "default.target", timeout: .seconds(5))
                XCTAssertEqual(result, .done)
            } catch let error as SystemdBusError where error.name == "org.freedesktop.DBus.Error.ServiceUnknown" {
                throw XCTSkip("no user manager")
            }
        }

        func testStartUnitAndWaitThrowsForAMissingUnit() async throws {
            let bus = try userBus()
            do {
                _ = try await bus.startUnitAndWait(service: "no-such-unit-\(getpid()).service", timeout: .seconds(5))
                XCTFail("a missing unit started")
            } catch let error as SystemdBusError {
                guard error.name != "org.freedesktop.DBus.Error.ServiceUnknown" else { throw XCTSkip("no user manager") }
                XCTAssertEqual(error.name, "org.freedesktop.systemd1.NoSuchUnit")
            }
        }

        func testPrivateConnection() async throws {
            let bus: SystemdBus
            do {
                bus = try SystemdBus.openSystem()
            } catch {
                throw XCTSkip("no system bus: \(error)")
            }
            let id = try await bus.getProperty(
                destination: "org.freedesktop.DBus",
                path: "/org/freedesktop/DBus",
                interface: "org.freedesktop.DBus",
                member: "Features",
                autoStart: false,
                timeout: .seconds(1)
            )
            XCTAssertNotNil(id as? [any Sendable])

            // an idle connection must not keep the process busy
            var before = rusage(), after = rusage()
            getrusage(RUSAGE_SELF.rawValue, &before)
            try await Task.sleep(for: .milliseconds(500))
            getrusage(RUSAGE_SELF.rawValue, &after)
            let cpu = (after.ru_utime.tv_sec - before.ru_utime.tv_sec) * 1_000_000
                + (after.ru_utime.tv_usec - before.ru_utime.tv_usec)
                + (after.ru_stime.tv_sec - before.ru_stime.tv_sec) * 1_000_000
                + (after.ru_stime.tv_usec - before.ru_stime.tv_usec)
            XCTAssertLessThan(cpu, 100_000, "µs of CPU while idle")
            withExtendedLifetime(bus) {}
        }
    }
#endif
