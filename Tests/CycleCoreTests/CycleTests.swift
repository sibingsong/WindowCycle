import Testing
import CycleCore
struct CycleTests {
    @Test func testFrozenOrderAndReverse() {
        var cycle = Cycle(["A","B","C","D"], current: "C", history: ["C","D","A","B"], reverse: false)!
        #expect(cycle.target == "D")
        cycle.advance(reverse: false)
        #expect(cycle.target == "A")
        cycle.advance(reverse: true)
        #expect(cycle.target == "D")
    }
    @Test func testToggle() {
        var recent = Recency<Int>()
        [1,2,3,2].forEach { recent.focus($0) }
        #expect(Cycle([1,2,3], current: 2, history: recent.history, reverse: false)?.target == 3)
    }
    @Test func testWrapAndStaleEntries() {
        var cycle = Cycle([1,1,2,3], current: 1, history: [9,3,3], reverse: true)!
        #expect(cycle.target == 2)
        cycle.advance(reverse: false)
        #expect(cycle.target == 1)
    }
    @Test func testNoCandidate() {
        #expect(Cycle([1], current: 1, history: [], reverse: false) == nil)
        #expect(Cycle([2,3], current: 1, history: [], reverse: false) == nil)
    }
}
