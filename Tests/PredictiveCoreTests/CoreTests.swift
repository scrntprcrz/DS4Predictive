import XCTest
@testable import PredictiveCore

final class CoreTests: XCTestCase {
    func testPrefixRanking() {
        let engine = LanguageEngine()
        engine.addWord("programar", weight: 30)
        engine.addWord("programación", weight: 15)
        engine.addWord("probar", weight: 25)
        engine.addWord("proyecto", weight: 15)
        let before = engine.predict(TextContext(before: "quiero pro"))
        XCTAssertEqual(before.characters.first, "g")
        let after = engine.predict(TextContext(before: "quiero prog"))
        XCTAssertEqual(after.characters.first, "r")
        XCTAssertEqual(Set(after.words), ["programar", "programación"])
    }
    func testContextAndLearning() {
        let engine = LanguageEngine()
        engine.train("quiero programar en swift quiero programar en swift quiero programar en python")
        XCTAssertEqual(engine.predict(TextContext(before: "programar en ")).words.first, "swift")
        engine.learn("SwiftUI", history: ["usando"])
        XCTAssertEqual(engine.predict(TextContext(before: "usando swi")).words.first, "SwiftUI")
        let unknown = engine.predict(TextContext(before: "qzz"))
        XCTAssertTrue(unknown.words.isEmpty)
        XCTAssertEqual(Set(unknown.characters), Set(LanguageEngine.alphabet))
    }
    func testPaging() {
        let ranking = LanguageEngine.alphabet
        var layout = CharacterLayout(ranked: ranking)
        XCTAssertEqual((0..<8).compactMap { layout.character(at: $0) }, Array(ranking.prefix(8)))
        layout.advance(0)
        XCTAssertEqual(layout.character(at: 0), ranking[8])
        XCTAssertEqual(layout.character(at: 4), ranking[4])
        var found = Set<String>()
        for side in 0..<2 { for _ in 0..<((layout.banks[side].count + 3)/4) { for index in 0..<4 { if let char = layout.character(at: side*4+index) { found.insert(char) } }; layout.advance(side) } }
        XCTAssertEqual(found, Set(ranking))
    }
    func testReportsAndMode() throws {
        for (id, size, base) in [(1,64,1),(17,78,3)] {
            var bytes = Array(repeating: UInt8(0), count: size)
            bytes[0] = UInt8(id); bytes[base] = 128; bytes[base+1] = 128; bytes[base+4] = 0x28; bytes[base+5] = 2
            bytes[base+32] = 1; bytes[base+34] = 7; bytes[base+35] = 0x23; bytes[base+36] = 0x41; bytes[base+37] = 0x12; bytes[base+38] = 128
            let report = try XCTUnwrap(DS4Report.decode(id: UInt32(id), bytes: bytes))
            XCTAssertEqual(report.contacts.first?.first?.x, 291)
            XCTAssertEqual(report.contacts.first?.first?.y, 292)
            var router = ButtonRouter()
            XCTAssertEqual(router.route(report, time: 0), [.mode(true), .select(6)])
            XCTAssertTrue(router.route(report, time: 0.01).isEmpty)
            bytes[base+4] = 8; bytes[base+5] = 12
            let release = try XCTUnwrap(DS4Report.decode(id: UInt32(id), bytes: Array(bytes.dropFirst())))
            XCTAssertEqual(router.route(release, time: 0.02), [.mode(false), .space])
        }
    }
    func testMidWord() {
        let context = TextContext(before: "quiero pro", after: "bar ahora")
        XCTAssertEqual(context.prefix, "pro"); XCTAssertEqual(context.suffix, "bar"); XCTAssertEqual(context.history, ["quiero"])
    }
}
