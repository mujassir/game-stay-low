import Network
import XCTest
@testable import Stay_Low

/// Players on the same Wi‑Fi, over real connections on this machine. Finding each other
/// (Bonjour) needs two phones: see the list by hand in Docs/multiplayer-test-cases.md.
@MainActor
final class MultiplayerNearbyTests: XCTestCase {
    private var lab: MatchLab!
    private var listeners: [NWListener] = []

    override func setUp() async throws { lab = MatchLab() }
    override func tearDown() async throws {
        lab.phones.forEach { $0.match.leave() }
        listeners.forEach { $0.cancel() }
        listeners = []
        lab = nil
    }

    private func wait(_ what: String, line: UInt = #line, until done: () -> Bool) async {
        for _ in 0..<150 where !done() { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(done(), what, line: line)
    }

    /// A phone others can connect to.
    private func phone(_ name: String) async throws -> (MatchLab.Phone, NWEndpoint) {
        let phone = lab.phone(name)
        let listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { connection in MainActor.assumeIsolated { phone.match.accept(connection) } }
        listener.start(queue: .main)
        listeners.append(listener)
        await wait("listening") { (listener.port?.rawValue ?? 0) != 0 }
        phone.match.startDiscovery()
        return (phone, .hostPort(host: "127.0.0.1", port: listener.port!))
    }

    private func player(_ phone: MatchLab.Phone, _ endpoint: NWEndpoint) -> NearbyMatch.NearbyPlayer {
        .init(id: phone.match.myID, name: phone.name, status: .free, endpoint: endpoint)
    }

    private func game(_ host: MatchLab.Phone, _ endpoint: NWEndpoint) -> NearbyMatch.NearbyGame {
        .init(id: host.match.myID, hostName: host.name, mode: host.match.mode, playerNames: [host.name], isFull: false, endpoint: endpoint)
    }

    private func names(_ phone: MatchLab.Phone) -> [String] { phone.match.members.map(\.name) }

    func testN1_AskToJoinThenPlayAndRematch() async throws {
        let (ana, _) = try await phone("Ana")
        let (bo, boAt) = try await phone("Bo")
        ana.match.add(player(bo, boAt))
        await wait("asked") { bo.match.pendingInvite != nil }
        XCTAssertEqual(bo.match.pendingInvite?.hostName, "Ana")
        bo.match.acceptInvite()
        await wait("joined") { self.names(bo) == ["Ana", "Bo"] }
        XCTAssertFalse(ana.match.isOnlineGame)
        XCTAssertTrue(ana.match.canStart, "asked nearby and said yes: Ready")
        ana.match.startNow()
        await wait("started") { bo.match.phase == .playing }
        lab.ball(ana, score: 70)
        await wait("ball") { bo.match.opponents[0].score == 70 }
        bo.match.localRunEnded(.init(score: 5, elapsed: 5, atBottom: true), bars: 20)
        ana.match.localRunEnded(.init(score: 70, elapsed: 9, atBottom: true, finished: true), bars: 20)
        await wait("results") { [ana, bo].allSatisfy { $0.match.phase == .results } }
        XCTAssertEqual([ana, bo].map(\.match.outcome), [.win, .lose])
        ana.match.requestRematch()
        bo.match.requestRematch()
        await wait("again") { [ana, bo].allSatisfy { $0.match.phase == .playing } }
    }

    func testN2_NoThanks() async throws {
        let (ana, _) = try await phone("Ana")
        let (bo, boAt) = try await phone("Bo")
        ana.match.add(player(bo, boAt))
        await wait("asked") { bo.match.pendingInvite != nil }
        bo.match.declineInvite()
        await wait("told") { ana.match.invites[bo.match.myID] == .declined }
        XCTAssertEqual(names(ana), ["Ana"])
    }

    func testN3_JoiningAnOpenGameAndLeaving() async throws {
        let (ana, anaAt) = try await phone("Ana")
        let (bo, _) = try await phone("Bo")
        let (cy, _) = try await phone("Cy")
        ana.match.startGame()
        ana.match.openGame()
        bo.match.join(game(ana, anaAt))
        cy.match.join(game(ana, anaAt))
        await wait("both in") { self.names(ana).count == 3 && self.names(bo).count == 3 && self.names(cy).count == 3 }
        bo.match.leave()
        await wait("left") { !self.names(cy).contains("Bo") && !self.names(ana).contains("Bo") }
        ana.match.leave()
        await wait("captain left") { cy.match.members.isEmpty }
        XCTAssertEqual(cy.match.problem, .hostLeft)
    }

    func testN4_AskedPlayerWhoDoesntAnswerCanBeAskedAgain() async throws {
        let (ana, _) = try await phone("Ana")
        let (bo, boAt) = try await phone("Bo")
        ana.match.add(player(bo, boAt))
        await wait("asked") { bo.match.pendingInvite != nil }
        lab.advance(60, step: 5)
        XCTAssertEqual(ana.match.invites[bo.match.myID], .noAnswer)
        XCTAssertEqual(names(ana), ["Ana"])
    }
}
