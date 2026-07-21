import Foundation
import IgirCore
import Testing

@Suite("TimeUtil")
struct TimeUtilTests {
    @Test(arguments: [10, 100, 1000])
    func hrtimeMillisCalculatesDifference(timeoutMs: UInt64) async {
        let before = TimeUtil.hrtimeMillis()
        try? await Task.sleep(nanoseconds: timeoutMs * 1_000_000)
        let after = TimeUtil.hrtimeMillis(before)
        // Allow the event loop some wiggle room.
        #expect(after >= timeoutMs &- 1)
    }
}
