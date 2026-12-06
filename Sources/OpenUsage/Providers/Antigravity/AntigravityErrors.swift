import Foundation

/// Antigravity surfaces two user-facing failures, both from `agy usage`.
enum AntigravityError: Error, LocalizedError, Equatable {
    /// `agy` is missing or reports no signed-in Antigravity account.
    case notSignedIn
    /// `agy` is installed and signed in, but the quota report could not be read (outage, timeout, or
    /// an unusable report).
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return "Start Antigravity or run `agy` and try again."
        case .unavailable:
            return "Antigravity usage is temporarily unavailable. Try again shortly."
        }
    }
}
