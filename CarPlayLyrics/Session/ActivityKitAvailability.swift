import ActivityKit
import Foundation

enum ActivityKitAvailability {
    static var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }
}
