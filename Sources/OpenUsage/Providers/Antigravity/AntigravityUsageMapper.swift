import Foundation

/// Turns the `agy usage --json` report into the app's metric lines.
///
/// The report has two groups, "Gemini Models" (shown as Session and Weekly) and "Claude and GPT models"
/// (shown as Claude and Claude Weekly), each with a 5-hour and a weekly bucket. Buckets match by exact
/// `id`: an unknown id never joins a meter, and a bucket without a usable `remaining_fraction` drops its
/// row so it reads "No data" instead of a fabricated value.
enum AntigravityUsageMapper {
    static let bucketSpecs: [(bucketID: String, label: String, periodMs: Int)] = [
        ("gemini-5h", AntigravityMetric.sessionLabel, MetricPeriod.sessionMs),
        ("gemini-weekly", AntigravityMetric.weeklyLabel, MetricPeriod.weekMs),
        ("3p-5h", AntigravityMetric.claudeLabel, MetricPeriod.sessionMs),
        ("3p-weekly", AntigravityMetric.claudeWeeklyLabel, MetricPeriod.weekMs),
        ("gemini-argon-wtu-weekly", AntigravityMetric.argonWeeklyLabel, MetricPeriod.weekMs)
    ]

    /// Nil when the bytes are not a successful usage report; the caller treats that as unavailable.
    static func parseUsage(_ data: Data) -> [MetricLine]? {
        guard let report = try? JSONDecoder().decode(ReportEnvelope.self, from: data) else {
            AppLog.warn(LogTag.plugin("antigravity"), "agy usage output is not a usage report")
            return nil
        }
        guard report.status == "SUCCESS", let groups = report.command?.data?.groups else {
            AppLog.warn(LogTag.plugin("antigravity"), "agy usage report has status \(report.status ?? "absent") and no groups")
            return nil
        }

        var pooled: [String: (fraction: Double, resetTime: Date?)] = [:]
        for bucket in groups.flatMap({ $0.buckets ?? [] }) {
            guard let id = bucket.id, bucketSpecs.contains(where: { $0.bucketID == id }) else {
                AppLog.warn(LogTag.plugin("antigravity"), "agy usage: skipping unrecognized bucket id '\(bucket.id ?? "<absent>")'")
                continue
            }
            guard pooled[id] == nil else { continue }
            guard let fraction = bucket.remainingFraction, fraction.isFinite else {
                AppLog.warn(LogTag.plugin("antigravity"), "agy usage: bucket '\(id)' has no usable remaining_fraction; dropping its line")
                continue
            }
            pooled[id] = (fraction, bucket.resetTime.flatMap { OpenUsageISO8601.date(from: $0) })
        }

        return bucketSpecs.compactMap { spec in
            guard let entry = pooled[spec.bucketID] else { return nil }
            return line(pool: spec.label, fraction: entry.fraction, resetTime: entry.resetTime, periodMs: spec.periodMs)
        }
    }

    static func line(pool: String, fraction: Double, resetTime: Date?, periodMs: Int) -> MetricLine {
        let clamped = max(0, min(1, fraction))
        let used = (1 - clamped) * 100
        return .progress(
            label: pool,
            used: used.rounded(),
            limit: 100,
            format: .percent,
            resetsAt: resetTime,
            periodDurationMs: periodMs
        )
    }
}

private struct ReportEnvelope: Decodable {
    let status: String?
    let command: ReportCommand?
}

private struct ReportCommand: Decodable {
    let data: ReportData?
}

private struct ReportData: Decodable {
    let groups: [ReportGroup]?
}

private struct ReportGroup: Decodable {
    let buckets: [ReportBucket]?
}

/// A bucket never fails its containing array: a malformed field decodes to nil and the mapper drops
/// only that bucket's row.
private struct ReportBucket: Decodable {
    let id: String?
    let remainingFraction: Double?
    let resetTime: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case remainingFraction = "remaining_fraction"
        case resetTime = "reset_time"
    }

    init(from decoder: Decoder) {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        id = container.flatMap { (try? $0.decodeIfPresent(String.self, forKey: .id)) ?? nil }
        remainingFraction = container.flatMap { (try? $0.decodeIfPresent(Double.self, forKey: .remainingFraction)) ?? nil }
        resetTime = container.flatMap { (try? $0.decodeIfPresent(String.self, forKey: .resetTime)) ?? nil }
    }
}
