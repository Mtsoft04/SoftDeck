import Foundation
import UIKit

@MainActor
protocol IdleTimerApplication: AnyObject {
    var isIdleTimerDisabled: Bool { get set }
}

extension UIApplication: IdleTimerApplication {}

@MainActor
final class IdleTimer {
    private let application: any IdleTimerApplication
    private var owners: Set<UUID> = []
    private var previous: Bool?

    init(application: any IdleTimerApplication = UIApplication.shared) {
        self.application = application
    }

    func keepAwake(_ enable: Bool, owner: UUID) {
        if enable {
            if owners.isEmpty {
                previous = application.isIdleTimerDisabled
                application.isIdleTimerDisabled = true
            }
            owners.insert(owner)
        } else {
            owners.remove(owner)
            if owners.isEmpty, let previous {
                application.isIdleTimerDisabled = previous
                self.previous = nil
            }
        }
    }
}
