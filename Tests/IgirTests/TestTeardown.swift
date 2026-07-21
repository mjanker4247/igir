import Foundation
import IgirCore

enum TestTeardown {
    static func cancelPendingWork() {
        Timer.cancelAll()
        MultiBar.stop()
    }
}
