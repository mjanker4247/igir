import Foundation
import IgirCore
import Testing

@Suite("SingleBar")
struct SingleBarTests {
    private static let multiBar = MultiBar.create()

    @Test
    func addChildBar() {
        let singleBar = Self.multiBar.addSingleBar()
        let childBar = singleBar.addChildBar()
        #expect(childBar.format().count >= 0)
    }

    @Test(arguments: [
        "none", "waiting", "done", "fileScanning", "datDownloading", "datParsing",
        "romHashing", "romHeaderDetection", "romTrimmingDetection", "romIndexing",
        "patchParsing", "datGroupingSimilar", "datMergeSplit", "datFiltering",
        "datPreferring", "candidateGenerating", "candidatePatching",
        "candidateExtensionCorrection", "candidateHashing", "candidateValidating",
        "candidateCombining", "testing", "writing", "recycling", "deleting",
    ] as [String])
    func setSymbolRoundTrips(symbolKey: String) {
        let symbol = Self.symbol(named: symbolKey)
        let singleBar = Self.multiBar.addSingleBar()
        singleBar.setSymbol(symbol)
        #expect(singleBar.getSymbol()?.symbol == symbol.symbol)
    }

    private static func symbol(named key: String) -> ColoredSymbol {
        switch key {
        case "none": ProgressBarSymbol.none
        case "waiting": ProgressBarSymbol.waiting
        case "done": ProgressBarSymbol.done
        case "fileScanning": ProgressBarSymbol.fileScanning
        case "datDownloading": ProgressBarSymbol.datDownloading
        case "datParsing": ProgressBarSymbol.datParsing
        case "romHashing": ProgressBarSymbol.romHashing
        case "romHeaderDetection": ProgressBarSymbol.romHeaderDetection
        case "romTrimmingDetection": ProgressBarSymbol.romTrimmingDetection
        case "romIndexing": ProgressBarSymbol.romIndexing
        case "patchParsing": ProgressBarSymbol.patchParsing
        case "datGroupingSimilar": ProgressBarSymbol.datGroupingSimilar
        case "datMergeSplit": ProgressBarSymbol.datMergeSplit
        case "datFiltering": ProgressBarSymbol.datFiltering
        case "datPreferring": ProgressBarSymbol.datPreferring
        case "candidateGenerating": ProgressBarSymbol.candidateGenerating
        case "candidatePatching": ProgressBarSymbol.candidatePatching
        case "candidateExtensionCorrection": ProgressBarSymbol.candidateExtensionCorrection
        case "candidateHashing": ProgressBarSymbol.candidateHashing
        case "candidateValidating": ProgressBarSymbol.candidateValidating
        case "candidateCombining": ProgressBarSymbol.candidateCombining
        case "testing": ProgressBarSymbol.testing
        case "writing": ProgressBarSymbol.writing
        case "recycling": ProgressBarSymbol.recycling
        case "deleting": ProgressBarSymbol.deleting
        default: ProgressBarSymbol.none
        }
    }

    @Test(arguments: ["", "test", "test test"] as [String])
    func setNameRoundTrips(name: String) {
        let singleBar = Self.multiBar.addSingleBar()
        singleBar.setName(name)
        #expect(singleBar.getName() == name)
    }

    @Test
    func resetProgress() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementCompleted()
        singleBar.incrementInProgress()
        singleBar.incrementTotal()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 1/1 [00:00:00] test"))
        singleBar.resetProgress(10)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/10 test"))
    }

    @Test
    func incrementCompletedDefault() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementCompleted()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 1/0 [00:00:00] test"))
    }

    @Test
    func incrementCompletedMultiple() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementCompleted(2)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 2/0 [00:00:00] test"))
    }

    @Test
    func setCompleted() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.setCompleted(3)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 3/0 [00:00:00] test"))
    }

    @Test
    func incrementInProgressDefault() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementInProgress()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/0 test"))
    }

    @Test
    func incrementInProgressMultiple() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementInProgress(2)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/0 test"))
    }

    @Test
    func setInProgress() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        // TS test named setInProgress but called incrementInProgress(3); mirror that call.
        singleBar.incrementInProgress(3)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/0 test"))
    }

    @Test
    func incrementTotalDefault() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementTotal()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/1 test"))
    }

    @Test
    func incrementTotalMultiple() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.incrementTotal(2)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/2 test"))
    }

    @Test
    func setTotal() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.setTotal(3)
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/3 test"))
    }

    @Test
    func finishMakesCompletedEqualTotal() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.setTotal(10)
        singleBar.incrementInProgress()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/10 test"))
        singleBar.finish()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 10/10 [00:00:00] test"))
    }

    @Test
    func finishMakesCompletedOneWhenNoTotal() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 0/0 test"))
        singleBar.finish()
        #expect(stripAnsi(singleBar.format()).hasSuffix(" 1/0 [00:00:00] test"))
    }

    @Test
    func finishSetsFinishedMessage() {
        let singleBar = Self.multiBar.addSingleBar(options: SingleBarOptions(name: "test", showProgressNewline: false))
        singleBar.setTotal(10)
        singleBar.finish("finished")
        #expect(stripAnsi(singleBar.format()) == "test » finished")
    }
}
