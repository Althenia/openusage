import XCTest
@testable import OpenUsage

@MainActor
final class AntigravityUsageCommandTests: XCTestCase {
    private let fullReport = """
    {"conversation_id":"","status":"SUCCESS","response":"","command":{"name":"usage","data":{"groups":[
      {"name":"Gemini Models","buckets":[
        {"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.75,"reset_time":"2026-12-12T23:01:30Z"},
        {"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.8,"reset_time":"2026-12-06T04:01:30Z"}
      ]},
      {"name":"Claude and GPT models","buckets":[
        {"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},
        {"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.5,"reset_time":"2026-12-06T02:00:00Z"}
      ]}
    ]}}}
    """

    func testParseUsageOrdersPoolsAndConvertsRemainingToUsed() throws {
        let lines = try XCTUnwrap(AntigravityUsageMapper.parseUsage(Data(fullReport.utf8)))

        XCTAssertEqual(lines.map(\.label), ["Session", "Weekly", "Claude", "Claude Weekly"])
        XCTAssertEqual(used(lines[0]), 20)
        XCTAssertEqual(used(lines[1]), 25)
        XCTAssertEqual(used(lines[2]), 50)
        XCTAssertEqual(used(lines[3]), 0)
    }

    func testParseUsageDropsUnknownBucketsAndBucketsWithoutFraction() throws {
        let report = """
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"buckets":[
          {"id":"gemini-image-5h","window":"5h","remaining_fraction":0.1},
          {"id":"gemini-5h","window":"5h"},
          {"id":"3p-5h","window":"5h","remaining_fraction":"half"},
          {"id":"3p-weekly","window":"weekly","remaining_fraction":0.9}
        ]}]}}}
        """
        let lines = try XCTUnwrap(AntigravityUsageMapper.parseUsage(Data(report.utf8)))

        XCTAssertEqual(lines.map(\.label), ["Claude Weekly"])
        XCTAssertEqual(used(lines[0]), 10)
    }

    func testParseUsageRejectsNonSuccessAndNonReportOutput() {
        XCTAssertNil(AntigravityUsageMapper.parseUsage(Data(#"{"status":"ERROR","command":{"data":{"groups":[]}}}"#.utf8)))
        XCTAssertNil(AntigravityUsageMapper.parseUsage(Data("not json".utf8)))
    }

    func testFetchRunsAgyUsageJSONAndMapsReport() throws {
        let runner = AntigravityUsageRunner(result: ProcessResult(exitCode: 0, stdout: fullReport, stderr: "I1206 logs"))
        let command = AntigravityUsageCommand(processRunner: runner, environment: { ["PATH": "/login/bin"] })

        let lines = try command.fetch()

        XCTAssertEqual(lines.map(\.label), ["Session", "Weekly", "Claude", "Claude Weekly"])
        XCTAssertEqual(runner.calls.map(\.executable), ["agy"])
        XCTAssertEqual(runner.calls.map(\.arguments), [["usage", "--json"]])
        XCTAssertEqual(runner.calls.map(\.environment), [["PATH": "/login/bin"]])
    }

    func testFetchReportsNotSignedInWhenAgySaysSo() {
        let runner = AntigravityUsageRunner(result: ProcessResult(
            exitCode: 1,
            stdout: "",
            stderr: "Error: retrieving quota summary: error getting token source: You are not logged into Antigravity."
        ))
        XCTAssertThrowsError(try AntigravityUsageCommand(processRunner: runner).fetch()) { error in
            XCTAssertEqual(error as? AntigravityError, .notSignedIn)
        }
    }

    func testFetchReportsNotSignedInWhenAgyIsMissing() {
        let runner = AntigravityUsageRunner(result: ProcessResult(exitCode: 127, stdout: "", stderr: "env: agy: No such file or directory"))
        XCTAssertThrowsError(try AntigravityUsageCommand(processRunner: runner).fetch()) { error in
            XCTAssertEqual(error as? AntigravityError, .notSignedIn)
        }
    }

    func testFetchReportsUnavailableOnFailureTimeoutOrUnusableReport() {
        let failing = AntigravityUsageRunner(result: ProcessResult(exitCode: 1, stdout: "", stderr: "dial tcp: connection refused"))
        XCTAssertThrowsError(try AntigravityUsageCommand(processRunner: failing).fetch()) { error in
            XCTAssertEqual(error as? AntigravityError, .unavailable)
        }

        let timedOut = AntigravityUsageRunner(error: ProcessRunnerError.timedOut(executable: "agy", timeout: 30))
        XCTAssertThrowsError(try AntigravityUsageCommand(processRunner: timedOut).fetch()) { error in
            XCTAssertEqual(error as? AntigravityError, .unavailable)
        }

        let unusable = AntigravityUsageRunner(result: ProcessResult(exitCode: 0, stdout: "{}", stderr: ""))
        XCTAssertThrowsError(try AntigravityUsageCommand(processRunner: unusable).fetch()) { error in
            XCTAssertEqual(error as? AntigravityError, .unavailable)
        }
    }

    func testIsInstalledUsesWhichOnTheLoginPath() {
        let runner = AntigravityUsageRunner(result: ProcessResult(exitCode: 0, stdout: "/Users/x/.local/bin/agy", stderr: ""))
        let command = AntigravityUsageCommand(processRunner: runner, environment: { ["PATH": "/login/bin"] })

        XCTAssertTrue(command.isInstalled())
        XCTAssertEqual(runner.calls.map(\.executable), ["/usr/bin/which"])
        XCTAssertEqual(runner.calls.map(\.arguments), [["agy"]])
    }

    func testRefreshSurfacesQuotaLinesFromAgyUsage() async {
        let provider = makeProvider(result: ProcessResult(exitCode: 0, stdout: fullReport, stderr: ""))

        let snapshot = await provider.refresh()

        XCTAssertFalse(snapshot.lines.contains { $0.isError })
        XCTAssertEqual(snapshot.lines.prefix(4).map(\.label), ["Session", "Weekly", "Claude", "Claude Weekly"])
        XCTAssertNil(snapshot.plan)
    }

    func testRefreshReportsNotLoggedInCategory() async {
        let provider = makeProvider(result: ProcessResult(
            exitCode: 1,
            stdout: "",
            stderr: "You are not logged into Antigravity"
        ))

        let snapshot = await provider.refresh()

        XCTAssertTrue(snapshot.lines.contains { $0.isError })
        XCTAssertEqual(snapshot.errorCategory, .notLoggedIn)
    }

    private func makeProvider(result: ProcessResult) -> AntigravityProvider {
        AntigravityProvider(
            usageCommand: AntigravityUsageCommand(processRunner: AntigravityUsageRunner(result: result), environment: { [:] }),
            dbUsageScanner: AntigravityDbUsageScanner(conversationsDirectories: { [] }),
            now: { antigravityNow },
            pricing: { antigravityPricing }
        )
    }

    private func used(_ line: MetricLine?) -> Double? {
        guard case .progress(_, let used, _, _, _, _, _)? = line else { return nil }
        return used
    }
}
