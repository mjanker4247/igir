import Foundation
import IgirCore

enum TestTeardown {
    static func cancelPendingWork() {
        IgirTimer.cancelAll()
        MultiBar.stop()
    }
}
