import Testing
@testable import EnvFileClaimKit

/// Correct answers flagged and wrong answers caught, per blind set (see the README for when each was measured).
struct BlindTests {
    @Test(arguments: [("set1", 0, 8), ("set2", 0, 9), ("set3", 0, 6), ("set4", 0, 6), ("set5", 0, 8)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Blind.load(name)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
    }
}
