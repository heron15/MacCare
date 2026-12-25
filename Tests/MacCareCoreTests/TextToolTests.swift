// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct JSONValueTests {
    @Test func keepsOrderAndNumbers() throws {
        let text = #"{"z":1.0,"a":12345678901234567890,"list":[1e3,-0,true,null],"e":{},"n":[]}"#
        let value = try JSONValue(parsing: text)
        #expect(value.text(style: .compact) == text)
        #expect(value.text(style: .compact, sortsKeys: true).hasPrefix(#"{"a":12345678901234567890,"e""#))
        #expect(value.text() == """
        {
          "z": 1.0,
          "a": 12345678901234567890,
          "list": [
            1e3,
            -0,
            true,
            null
          ],
          "e": {},
          "n": []
        }
        """)
    }

    @Test func textIsReadAndWrittenBack() throws {
        let value = try JSONValue(parsing: #""\u0986\u09ae\u09bf \ud83d\ude00 \"q\" \\ \/ \n \u0001 \ud800x""#)
        #expect(value == .string("আমি 😀 \"q\" \\ / \n \u{1} \u{FFFD}x"))
        #expect(try JSONValue(parsing: value.text()) == value)
    }

    @Test(arguments: [
        ("{\n  \"a\": 1,\n}", 3, 1), ("[1 2]", 1, 4), ("{'a': 1}", 1, 2), ("[01]", 1, 3), ("[1.]", 1, 4), ("tru", 1, 1), ("", 1, 1),
        ("{} x", 1, 4), ("\"a\nb\"", 1, 3), ("\"abc", 1, 5), (#""\x""#, 1, 3), (#""\u+123""#, 1, 4), ("[", 1, 2), ("[1,]", 1, 4),
    ])
    func showsWhereItIsWrong(text: String, line: Int, column: Int) {
        #expect { try JSONValue(parsing: text) } throws: { error in
            let error = error as? JSONParseError
            return error?.line == line && error?.column == column
        }
    }

    @Test func deepNestingIsRefusedInsteadOfCrashing() throws {
        #expect(throws: JSONParseError.self) { try JSONValue(parsing: String(repeating: "[", count: 200_000)) }
        #expect(throws: Never.self) { try JSONValue(parsing: String(repeating: "[", count: 128) + String(repeating: "]", count: 128)) }
    }

    /// Agrees with Apple's reader on what is valid.
    @Test func matchesFoundation() {
        for text in ["1", "-1.5E+10", "[1,[2]]", "{\"a\":{\"b\":[]}}", "-", "+1", ".5", "1e", "[,]", "{\"a\"}", "nul", "[1]]", "\t[ ]\r\n"] {
            let isValid = (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)) != nil
            #expect(((try? JSONValue(parsing: text)) != nil) == isValid, "\(text)")
        }
    }
}

struct ModelGeneratorTests {
    static let example = #"""
    {"id": 7, "full_name": "Rahim", "score": 4.5, "is-active": true, "nickname": null, "class": "A", "$ref": "x",
     "address": {"city": "Dhaka", "geo": {"lat": 23.8, "lng": 90}},
     "tags": ["a", null], "matrix": [[1, 2.5], [3]],
     "orders": [{"id": 1, "total": 10, "note": "x"}, {"id": 2, "total": 9.5, "address": {"street": "1"}, "note": null}],
     "empty": [], "mixed": [1, "a"], "String": {}, "user_name": "a", "userName": "b", "2fa": false, "নাম": "ক"}
    """#

    @Test func dart() throws {
        let code = try ModelGenerator.generate(Self.example, name: "user", language: .dart)
        for line in [
            "class User {", "final int id;", "final double score;", "final bool isActive;", "final dynamic nickname;", "final String classValue;",
            "final List<String?> tags;", "final List<List<double>> matrix;", "final List<Order> orders;", "final List<dynamic> mixed;",
            "final String? note;", "final Address2? address;", "final StringModel string;", "final String userName2;", "final bool value2fa;",
            #"score: (json['score'] as num).toDouble(),"#, #"ref: json['\$ref'] as String,"#, "'orders': orders.map((e) => e.toJson()).toList(),",
            "address: json['address'] == null ? null : Address2.fromJson(json['address'] as Map<String, dynamic>),", "class Geo {",
        ] { #expect(code.contains(line), "\(line)") }
        // Writes the files, to check them with `dart analyze` and `tsc`.
        if let folder = ProcessInfo.processInfo.environment["MODEL_DIR"] {
            try code.write(toFile: folder + "/user.dart", atomically: true, encoding: .utf8)
            try ModelGenerator.generate(Self.example, name: "user", language: .typeScript).write(toFile: folder + "/user.ts", atomically: true, encoding: .utf8)
            try Self.example.write(toFile: folder + "/user.json", atomically: true, encoding: .utf8)
        }
    }

    @Test func typeScript() throws {
        let code = try ModelGenerator.generate(Self.example, name: "user", language: .typeScript)
        for line in [
            "export interface User {", "  id: number;", "  full_name: string;", "  \"is-active\": boolean;", "  tags: (string | null)[];",
            "  matrix: number[][];", "  orders: Order[];", "  note?: string | null;", "  mixed: unknown[];", "  $ref: string;", "  nickname: unknown;",
        ] { #expect(code.contains(line), "\(line)") }
    }

    @Test func rootListAndOtherValues() throws {
        #expect(try ModelGenerator.generate(#"[{"a":1},{"b":2}]"#, name: "", language: .typeScript).contains("export interface Model {\n  a?: number | null;\n  b?: number | null;"))
        #expect(throws: TextToolError.self) { try ModelGenerator.generate("[1]", name: "x", language: .dart) }
    }
}

struct TextConverterTests {
    @Test func base64BothWays() throws {
        #expect(TextConverter.base64("আমি?>", isURLSafe: false) == Data("আমি?>".utf8).base64EncodedString())
        for text in ["", "a", "ab", "abc", "আমি 😀?>~"] {
            for safe in [true, false] { #expect(try TextConverter.decodeBase64(TextConverter.base64(text, isURLSafe: safe)) == text) }
        }
        #expect(throws: TextToolError.self) { try TextConverter.decodeBase64("a*b") }
        #expect(throws: TextToolError.self) { try TextConverter.decodeBase64("/////w==") }
    }

    @Test func urlBothWays() throws {
        #expect(TextConverter.encodeURL("a b&c=ঢ/?") == "a%20b%26c%3D%E0%A6%A2%2F%3F")
        #expect(try TextConverter.decodeURL("a+b%26c") == "a b&c")
        #expect(throws: TextToolError.self) { try TextConverter.decodeURL("100%") }
    }

    @Test func jwt() throws {
        let token = "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyfQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c\n"
        let decoded = try TextConverter.decodeJWT(token)
        #expect(decoded.payload.contains("\"name\": \"John Doe\""))
        #expect(decoded.issued == Date(timeIntervalSince1970: 1_516_239_022))
        #expect(decoded.expires == nil)
        #expect(throws: TextToolError.self) { try TextConverter.decodeJWT("a.b") }
        #expect(throws: TextToolError.self) { try TextConverter.decodeJWT("a.b.c") }
    }

    @Test func dates() throws {
        let expected = Date(timeIntervalSince1970: 1_767_225_600)
        for text in ["1767225600", "1767225600000", "1767225600000000", "1767225600000000000", "2026-01-01T00:00:00Z", "2026-01-01T06:00:00+06:00", "2026-01-01T00:00:00.000Z"] {
            #expect(try TextConverter.date(from: text) == expected, "\(text)")
        }
        #expect(throws: TextToolError.self) { try TextConverter.date(from: "hello") }
        #expect(throws: TextToolError.self) { try TextConverter.date(from: "1e300") }
        #expect(TextConverter.describe(expected).map(\.value).prefix(3) == ["1767225600", "1767225600000", "2026-01-01T00:00:00Z"])
    }

    @Test func hashes() {
        #expect(TextConverter.hashes(of: "abc").map(\.value).prefix(3) == [
            "900150983cd24fb0d6963f7d28e17f72", "a9993e364706816aba3e25717850c26c9cd0d89d",
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        ])
        #expect(Set(TextConverter.uuids(count: 50)).count == 50)
    }
}

struct RegexTesterTests {
    @Test func matchesWithGroups() throws {
        let result = try RegexTester.test(#"(\w+)@(\w+)(\.x)?"#, in: "ami@bd tumi@in", ignoresCase: false)
        #expect(result.matches.map(\.text) == ["ami@bd", "tumi@in"])
        #expect(result.matches[1].groups == ["tumi", "in", nil])
        #expect(!result.isIncomplete)
        #expect(throws: TextToolError.self) { try RegexTester.test("(", in: "", ignoresCase: false) }
        #expect(try RegexTester.test("x*", in: "abc", ignoresCase: false).matches.count == 4)
    }

    /// This pattern would run for years.
    @Test func endlessPatternStops() throws {
        let start = Date.now
        _ = try RegexTester.test("^(a+)+$", in: String(repeating: "a", count: 60) + "b", ignoresCase: false, timeLimit: 0.5)
        #expect(Date.now.timeIntervalSince(start) < 5)
    }

    @Test func manyMatchesAreLimited() throws {
        let result = try RegexTester.test("a", in: String(repeating: "a", count: 5000), ignoresCase: false)
        #expect(result.matches.count == 1000)
        #expect(result.isIncomplete)
    }
}

struct SearchRankingTests {
    @Test func bestMatchFirst() {
        func score(_ query: String, _ name: String, _ keywords: String = "") -> Int { SearchRanking.score(query, name: name, keywords: keywords) ?? -1 }
        #expect(score("port", "Port") > score("port", "Ports"))
        #expect(score("ports", "Ports") > score("ports", "Open Ports"))
        #expect(score("speed net", "Network Speed") > 0)
        #expect(score("ns", "Network Speed") > 0)
        #expect(score("kill", "Ports", "kill localhost") > 0)
        #expect(score("xyz", "Ports", "kill") == -1)
        #expect(SearchRanking.score("  ", name: "a") == 0)
    }
}
