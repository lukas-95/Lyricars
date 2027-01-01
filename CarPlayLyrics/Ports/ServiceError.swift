import Foundation

/// What the session needs to know about a failure, without knowing which service failed.
protocol ServiceError: LocalizedError {
    /// How long the service asked the app to wait, if it did.
    var retryAfter: TimeInterval? { get }
    /// The service no longer accepts the saved sign-in.
    var endsSignIn: Bool { get }
}

extension ServiceError {
    var retryAfter: TimeInterval? { nil }
    var endsSignIn: Bool { false }
}
