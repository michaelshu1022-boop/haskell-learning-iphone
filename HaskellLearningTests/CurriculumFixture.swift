import XCTest
@testable import HaskellLearning

/// Decodes the datasets that ship in the app bundle, so tests run against real content.
enum CurriculumFixture {
    static let chapters: [Chapter] = decode("chapters")
    static let reductions: [ReductionScenario] = decode("reduction_scenarios")
    static let typeclassGraph: TypeclassGraphDataset = decode("typeclass_graph")

    static func decode<T: Decodable>(_ name: String) -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Data") else {
            fatalError("\(name).json missing from the app bundle")
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
        } catch {
            fatalError("\(name).json failed to decode: \(error)")
        }
    }
}
