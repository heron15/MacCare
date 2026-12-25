// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct CalculatorTests {
    @Test(arguments: [
        ("1+2", 3.0), ("2 + 3 * 4", 14), ("(2 + 3) * 4", 20), ("10 / 4", 2.5), ("2^10", 1024), ("2^3^2", 512), ("-3 + 5", 2), ("2 * -3", -6),
        ("1,200 * 3", 3600), ("15% * 200", 30), ("200 + 10%", 200.1), ("12 x 3", 36), ("9 ÷ 3", 3), ("sqrt(16) + 1", 5), ("round(2.6)", 3),
        ("2 * pi", 2 * Double.pi), ("1.5e0", nil), ("0.1 + 0.2", 0.1 + 0.2), ("abs(-4)", 4),
    ] as [(String, Double?)])
    func worksOutSums(text: String, expected: Double?) {
        #expect(Calculator.result(of: text) == expected)
    }

    @Test(arguments: ["3000", "", "port 3000", "1 +", "(1 + 2", "1 / 0", "2 ** 3", "abc(2)", "1 + 2)", "pi", "-5", "node-18", "v1.2.0", "10^10^10"])
    func leavesOtherTextAlone(text: String) {
        #expect(Calculator.result(of: text) == nil)
    }

    @Test func survivesVeryLongAndDeepInput() {
        #expect(Calculator.result(of: String(repeating: "(", count: 100) + "1+1" + String(repeating: ")", count: 100)) == nil)
        #expect(Calculator.result(of: String(repeating: "1+", count: 500) + "1") == nil)
    }

    @Test func writesResults() {
        #expect(Calculator.plain(3600) == "3600")
        #expect(Calculator.readable(3600) == "3,600")
        #expect(Calculator.plain(2.5) == "2.5")
        #expect(Calculator.plain(0.1 + 0.2) == "0.3")
        #expect(Calculator.plain(-12) == "-12")
        #expect(Calculator.plain(1e20) == "100000000000000000000")
    }
}

struct FileSearchTests {
    @Test func listsAppsOnce() throws {
        let home = try TemporaryHome()
        try home.folder("Applications/Notes.app")
        try home.folder("Applications/Utilities/Terminal.app")
        try home.folder("Other/Notes.app")
        try home.file("Applications/readme.txt")
        let search = FileSearch(homeDirectory: home.path, applicationFolders: [home.path + "/Applications", home.path + "/Applications/Utilities", home.path + "/Other", home.path + "/Missing"])
        #expect(search.listApps() == [
            LaunchableApp(name: "Notes", path: home.path + "/Applications/Notes.app"),
            LaunchableApp(name: "Terminal", path: home.path + "/Applications/Utilities/Terminal.app"),
        ])
    }

    @Test func matchesTheTextAsItIs() {
        #expect(FileSearch.query(for: "report") == #"kMDItemDisplayName == "*report*"cd"#)
        #expect(FileSearch.query(for: #"a"b*c\d'e"#) == #"kMDItemDisplayName == "*a\"b\*c\\d\'e*"cd"#)
    }

    @Test func leavesOutWhatNobodyLooksFor() {
        let search = FileSearch(homeDirectory: "/Users/me", applicationFolders: [])
        #expect(search.isWorthShowing("/Users/me/Documents/report.pdf"))
        #expect(search.isWorthShowing("/Users/me/Downloads"))
        #expect(!search.isWorthShowing("/Users/me/Library/Caches/report.pdf"))
        #expect(!search.isWorthShowing("/Users/me/work/app/node_modules/report/index.js"))
        #expect(!search.isWorthShowing("/Users/me/.ssh/report"))
        #expect(!search.isWorthShowing("/Users/other/report.pdf"))
        #expect(!search.isWorthShowing("/Users/me"))
    }

    /// Asks the real Spotlight index. A name with signs that mean something in a query must not find everything.
    @Test func searchesWithoutBeingFooledBySigns() async {
        let search = FileSearch()
        #expect(await search.files(named: #"zq"*"xj-\#(UUID().uuidString)"#).isEmpty)
        #expect(await search.files(named: "ab").isEmpty)
    }
}

struct SnippetTests {
    private let mail = Snippet(shortcut: ";mail", text: "me@example.com")
    private let address = Snippet(shortcut: ";addr", text: "House 1\nRoad 2")

    @Test func noticesATypedShortcut() {
        var matcher = SnippetMatcher(snippets: [mail, address])
        #expect(matcher.type("h") == nil)
        #expect(matcher.type("i ") == nil)
        for character in ";mai" { #expect(matcher.type(String(character)) == nil) }
        #expect(matcher.type("l") == mail)
        // What was typed before does not count twice.
        #expect(matcher.type("l") == nil)
        #expect(matcher.type(";addr") == address)
    }

    @Test func followsCorrections() {
        var matcher = SnippetMatcher(snippets: [mail])
        _ = matcher.type(";maik")
        matcher.deleteLast()
        #expect(matcher.type("l") == mail)
        _ = matcher.type(";mai")
        matcher.reset()
        #expect(matcher.type("l") == nil)
        _ = matcher.type(";ma")
        #expect(matcher.type(" il") == nil)
        matcher.deleteLast()
        matcher.deleteLast()
        matcher.deleteLast()
        #expect(matcher.type(";mail") == mail)
    }

    @Test func remembersOnlyAsMuchAsTheLongestShortcut() {
        var matcher = SnippetMatcher(snippets: [mail])
        #expect(matcher.type(String(repeating: "x", count: 10_000) + ";mail") == mail)
        var empty = SnippetMatcher(snippets: [])
        #expect(empty.isEmpty)
        #expect(empty.type(";mail") == nil)
    }

    @Test func refusesShortcutsThatCannotWork() {
        func problem(_ shortcut: String, text: String = "x") -> String? {
            SnippetRules.problem(with: Snippet(shortcut: shortcut, text: text), among: [mail])
        }
        #expect(problem(";sig") == nil)
        #expect(problem("a") != nil)
        #expect(problem("my mail") != nil)
        #expect(problem(";mail") != nil)
        #expect(problem(";mailing") != nil)
        #expect(problem(";ma") != nil)
        #expect(problem(";sig", text: "") != nil)
        #expect(problem(String(repeating: "a", count: 40)) != nil)
        // Saving a snippet again must not collide with itself.
        #expect(SnippetRules.problem(with: mail, among: [mail]) == nil)
    }

    @Test func fillsInDateTimeAndClipboard() throws {
        let date = Date(timeIntervalSince1970: 1_798_300_800)
        let (locale, zone) = (Locale(identifier: "en_US"), try #require(TimeZone(identifier: "UTC")))
        let text = SnippetText.filled("On {date} at {time}: {clipboard} {unknown} {", date: date, clipboard: "{date}", locale: locale, timeZone: zone)
        // The time is written with a narrow space before PM.
        #expect(text.replacingOccurrences(of: "\u{202F}", with: " ") == "On December 26, 2026 at 4:00 PM: {date} {unknown} {")
        #expect(SnippetText.filled("{clipboard}!", clipboard: nil) == "!")
        #expect(SnippetText.filled("plain", clipboard: "x") == "plain")
        #expect(SnippetText.needsClipboard("a {clipboard}"))
        #expect(!SnippetText.needsClipboard("a {date}"))
    }

    @Test func savesSnippetsForTheUserOnly() throws {
        let home = try TemporaryHome()
        let file = SnippetFile(url: URL(fileURLWithPath: home.path + "/Support/MacCare/snippets.json"))
        #expect(file.load().isEmpty)
        try file.save([mail, address])
        #expect(file.load() == [mail, address])
        let permissions = try FileManager.default.attributesOfItem(atPath: home.path + "/Support/MacCare/snippets.json")[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        try home.write("Support/MacCare/snippets.json", "not json")
        #expect(file.load().isEmpty)
        #expect(address.title == "House 1")
    }
}
