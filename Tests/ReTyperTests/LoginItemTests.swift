import XCTest
import ServiceManagement
@testable import ReTyper

final class LoginItemTests: XCTestCase {
    /// A login service whose answers are set by the test.
    private final class FakeService {
        var state: LoginItemState
        var registerError: Int?, unregisterError: Int?
        var stateAfterRegister = LoginItemState.enabled
        init(_ state: LoginItemState) { self.state = state }

        var item: LoginItem {
            LoginItem(state: { self.state }, register: {
                if let code = self.registerError { throw NSError(domain: "secret-path", code: code) }
                self.state = self.stateAfterRegister
            }, unregister: {
                if let code = self.unregisterError { throw NSError(domain: "secret-path", code: code) }
                self.state = .disabled
            })
        }
    }

    private var directory: URL!
    private var log: [String] = []
    private var agentFile: URL { directory.appendingPathComponent("com.retyper.app.plist") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("login-item-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        log = []
    }

    override func tearDownWithError() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try FileManager.default.removeItem(at: directory)
    }

    private func set(_ item: LoginItem, _ enabled: Bool) -> LoginItemState { item.set(enabled: enabled) { log.append($0) } }
    private func agent(_ executable: String? = "/bin/ls") -> LoginItem { .launchAgent(directory: directory, executable: executable) }

    // MARK: - Service (macOS 13+)

    func testServiceTurnsOnAndOff() {
        let item = LoginItem.service(FakeService(.disabled).item, replacing: agent())
        XCTAssertEqual(set(item, true), .enabled)
        XCTAssertEqual(set(item, false), .disabled)
        XCTAssertEqual(log, ["Login item: requested=enabled state=enabled", "Login item: requested=disabled state=disabled"])
    }

    func testRefusedServiceStaysOffAndLogsNoSuccessAndNoDetails() {
        let service = FakeService(.disabled)
        service.registerError = 3
        XCTAssertEqual(set(.service(service.item, replacing: agent()), true), .disabled)
        XCTAssertEqual(log, ["Login item update failed (code=3)", "Login item: requested=enabled state=disabled"])
    }

    func testFailedServiceRemovalStaysOn() {
        let service = FakeService(.enabled)
        service.unregisterError = 2
        XCTAssertEqual(set(.service(service.item, replacing: agent()), false), .enabled)
    }

    func testServiceWaitingForTheUserIsNotReportedAsOn() {
        let service = FakeService(.disabled)
        service.stateAfterRegister = .needsApproval
        XCTAssertEqual(set(.service(service.item, replacing: agent()), true), .needsApproval)
        // macOS also reports the user's refusal as an error.
        service.registerError = Int(kSMErrorLaunchDeniedByUser)
        XCTAssertEqual(set(.service(service.item, replacing: agent()), true), .needsApproval)
    }

    func testStateFollowsChangesMadeOutsideTheApp() {
        let service = FakeService(.enabled)
        let item = LoginItem.service(service.item, replacing: agent())
        service.state = .needsApproval
        XCTAssertEqual(item.state(), .needsApproval)
        service.state = .disabled
        XCTAssertEqual(item.state(), .disabled)
    }

    func testRepeatedRequestsDoNotCallTheServiceAgain() {
        let service = FakeService(.enabled)
        service.registerError = Int(kSMErrorAlreadyRegistered)
        service.unregisterError = Int(kSMErrorJobNotFound)
        let item = LoginItem.service(service.item, replacing: agent())
        XCTAssertEqual(set(item, true), .enabled)
        service.state = .disabled
        XCTAssertEqual(set(item, false), .disabled)
        XCTAssertFalse(log.contains { $0.contains("failed") })
    }

    @available(macOS 13.0, *)
    func testEveryServiceStatusHasAState() {
        XCTAssertEqual(LoginItem.state(of: .enabled), .enabled)
        XCTAssertEqual(LoginItem.state(of: .requiresApproval), .needsApproval)
        XCTAssertEqual(LoginItem.state(of: .notRegistered), .disabled)
        XCTAssertEqual(LoginItem.state(of: .notFound), .disabled)
    }

    // MARK: - Agent file left by macOS 12

    func testAgentFromMacOS12CountsAndIsReplacedByTheService() throws {
        try agent().register()
        let service = FakeService(.disabled)
        let item = LoginItem.service(service.item, replacing: agent())
        XCTAssertEqual(item.state(), .enabled)
        XCTAssertEqual(set(item, true), .enabled)
        XCTAssertEqual(service.state, .enabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: agentFile.path))
    }

    func testAgentTurnedOffByTheUserWaitsForApprovalUntilTheServiceReplacesIt() {
        let service = FakeService(.disabled), old = FakeService(.needsApproval)
        let item = LoginItem.service(service.item, replacing: old.item)
        XCTAssertEqual(item.state(), .needsApproval)
        XCTAssertEqual(set(item, true), .enabled)
        XCTAssertEqual(old.state, .disabled)
    }

    func testTurningOffAlsoRemovesTheAgentFromMacOS12() throws {
        try agent().register()
        XCTAssertEqual(set(.service(FakeService(.disabled).item, replacing: agent()), false), .disabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: agentFile.path))
    }

    func testRefusedServiceKeepsTheWorkingAgent() throws {
        try agent().register()
        let service = FakeService(.disabled)
        service.registerError = 3
        XCTAssertEqual(set(.service(service.item, replacing: agent()), true), .enabled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: agentFile.path))
    }

    // MARK: - Agent file (macOS 12)

    func testAgentTurnsOnAndOff() throws {
        XCTAssertEqual(set(agent(), true), .enabled)
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: agentFile), format: nil) as? [String: Any]
        XCTAssertEqual(plist?["ProgramArguments"] as? [String], ["/bin/ls"])
        XCTAssertEqual(plist?["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(set(agent(), false), .disabled)
        XCTAssertEqual(set(agent(), false), .disabled)
        XCTAssertFalse(log.contains { $0.contains("failed") })
    }

    func testAgentThatCannotBeRemovedStaysOn() throws {
        XCTAssertEqual(set(agent(), true), .enabled)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        XCTAssertEqual(set(agent(), false), .enabled)
        XCTAssertEqual(log.last, "Login item: requested=disabled state=enabled")
        XCTAssertTrue(log.contains { $0.contains("failed") })
    }

    func testAgentThatCannotBeWrittenStaysOff() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        XCTAssertEqual(set(agent(), true), .disabled)
        XCTAssertEqual(set(agent(nil), true), .disabled)
    }

    func testAgentOfAMovedAppIsOffAndADamagedOneIsUnknown() throws {
        try agent(directory.appendingPathComponent("moved").path).register()
        XCTAssertEqual(agent().state(), .disabled)
        try Data("damaged".utf8).write(to: agentFile)
        XCTAssertEqual(agent().state(), .unknown)
    }
}
