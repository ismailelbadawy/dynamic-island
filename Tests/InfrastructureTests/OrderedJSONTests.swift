import Foundation
import Infrastructure
import Testing

@Test func parsingAndWritingKeepsKeyOrderAndNumberSpelling() throws {
    let source = #"{"zeta": 1.50, "alpha": [true, null, -2e3], "mid": {"b": "x", "a": "\u00e9\n\"q\""}}"#

    let value = try OrderedJSON(parsing: Data(source.utf8))
    let written = String(decoding: value.serialized(), as: UTF8.self)

    #expect(
        written == """
            {
              "zeta": 1.50,
              "alpha": [
                true,
                null,
                -2e3
              ],
              "mid": {
                "b": "x",
                "a": "é\\n\\"q\\""
              }
            }

            """
    )
    #expect(try OrderedJSON(parsing: value.serialized()) == value)
}

@Test func emojiAndEscapedSurrogatesSurviveARoundTrip() throws {
    let value = try OrderedJSON(parsing: Data(#"{"a":"🙂 \ud83d\ude00"}"#.utf8))

    #expect(value["a"] == .string("🙂 😀"))
    #expect(try OrderedJSON(parsing: value.serialized()) == value)
}

@Test(arguments: ["{", "{\"a\":}", "[1,]", "{\"a\":1} x", "tru", "{'a':1}", "01x"])
func invalidJSONIsRejected(source: String) {
    #expect(throws: OrderedJSON.ParseError.self) {
        try OrderedJSON(parsing: Data(source.utf8))
    }
}

@Test func settingAMemberReplacesInPlaceOrAppends() {
    var value = OrderedJSON.object([.init("a", .number("1")), .init("b", .number("2"))])

    value.setMember("a", to: .string("x"))
    value.setMember("c", to: .null)
    value.setMember("b", to: nil)

    #expect(value == .object([.init("a", .string("x")), .init("c", .null)]))
}
