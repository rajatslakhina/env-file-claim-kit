import Foundation
@testable import EnvFileClaimKit

let checker = EnvFileClaimChecker()

/// Answer sets written by agents that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
enum Blind {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func report(_ item: Item) -> EnvFileReport {
        checker.check(item.answer, context: item.question)
    }
}
