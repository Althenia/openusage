import Foundation

/// Reads Antigravity quota from `agy usage --json`. The CLI owns sign-in and the Google calls, so
/// OpenUsage holds no Antigravity credentials.
struct AntigravityUsageCommand: Sendable {
    static let executable = "agy"
    static let timeout: TimeInterval = 30
    static let notLoggedInMarker = "not logged into Antigravity"
    static let notFoundExitCode: Int32 = 127

    var processRunner: ProcessRunning = SystemProcessRunner()
    var environment: @Sendable () -> [String: String] = {
        LoginShellEnvironment.shared.value(for: "PATH").map { ["PATH": $0] } ?? [:]
    }

    func isInstalled() -> Bool {
        guard let result = try? processRunner.run(
            executable: "/usr/bin/which",
            arguments: [Self.executable],
            environment: environment(),
            timeout: 5
        ) else {
            return false
        }
        return result.succeeded
    }

    func fetch() throws -> [MetricLine] {
        let result: ProcessResult
        do {
            result = try processRunner.run(
                executable: Self.executable,
                arguments: ["usage", "--json"],
                environment: environment(),
                timeout: Self.timeout
            )
        } catch ProcessRunnerError.timedOut {
            AppLog.error(LogTag.plugin("antigravity"), "agy usage timed out")
            throw AntigravityError.unavailable
        }

        guard result.succeeded else {
            if result.exitCode == Self.notFoundExitCode {
                throw AntigravityError.notSignedIn
            }
            if (result.stdout + result.stderr).contains(Self.notLoggedInMarker) {
                throw AntigravityError.notSignedIn
            }
            AppLog.error(LogTag.plugin("antigravity"), "agy usage exited with status \(result.exitCode)")
            throw AntigravityError.unavailable
        }

        guard let lines = AntigravityUsageMapper.parseUsage(Data(result.stdout.utf8)) else {
            AppLog.error(LogTag.plugin("antigravity"), "agy usage returned no usable quota report")
            throw AntigravityError.unavailable
        }
        return lines
    }
}
