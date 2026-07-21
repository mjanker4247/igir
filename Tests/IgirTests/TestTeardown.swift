import Foundation
import Igir

enum TestTeardown {
    static func cancelPendingWork() {
        Timer.cancelAll()
        MultiBar.stop()
    }
}
