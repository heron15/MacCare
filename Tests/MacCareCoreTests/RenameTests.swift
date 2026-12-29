// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

private let dots = RenameRule(find: ".", action: .space)

struct RenamePlanTests {
    private func newName(_ name: String, _ rules: [RenameRule], isFolder: Bool = false, options: RenameOptions = RenameOptions()) -> String? {
        let item = RenameItem(path: "/m/" + name, isFolder: isFolder)
        return RenamePlan(items: [item], selection: [item.id], rules: rules, options: options).changes[item.id]?.newName
    }

    private func cut(_ texts: String...) -> [RenameRule] { texts.map { RenameRule(find: $0) } }

    @Test func cleansDownloadedNames() {
        #expect(newName("Dark.S02E01.1080p.WEB-DL.Hindi.ESub.x265.mkv", cut("1080p", "WEB-DL", "Hindi", "ESub", "x265") + [dots]) == "Dark S02E01.mkv")
        #expect(newName("MLWBD.Com.Looper 2012 1080p .mkv", cut("mlwbd.com", "1080p") + [dots]) == "Looper 2012.mkv")
        #expect(newName("MLWBD.com Fight Club (1999) [Dual].mkv", cut("MLWBD.com", "Dual")) == "Fight Club (1999).mkv")
        #expect(newName("Your_Name.mp4", [RenameRule(find: "_", action: .text, replacement: " - ")]) == "Your - Name.mp4")
    }

    @Test(arguments: ["mp4", ".mp4", "."])
    func neverChangesTheExtension(find: String) {
        let name = newName("a.mp4.b.mp4", [RenameRule(find: find, action: .text, replacement: "X")])
        #expect(name?.hasSuffix(".mp4") == true)
        #expect(newName("film.mp4", [RenameRule(find: find)]) == nil)
    }

    @Test func knowsWhatAnExtensionIs() {
        #expect(newName("my.old.files.TAR.gz", [dots]) == "my old files.TAR.gz")
        #expect(newName("Dark.2017", [dots], isFolder: true) == "Dark 2017")
        #expect(newName("Vol.1 Notes", [dots]) == "Vol 1 Notes")
    }

    @Test func rulesRunFromTopToBottom() {
        #expect(newName("MLWBD.com.Up.mkv", cut("MLWBD.com") + [dots]) == "Up.mkv")
        #expect(newName("MLWBD.com.Up.mkv", [dots] + cut("MLWBD.com")) == "MLWBD com Up.mkv")
    }

    @Test func wholeWordsAndCase() {
        #expect(newName("George.org.mkv", cut("ORG")) == "George..mkv")
        #expect(newName("George.mkv", cut("org")) == nil)
        #expect(newName("in_hindi_dub.mkv", cut("hindi")) == "in__dub.mkv")
        var options = RenameOptions()
        options.wholeWords = false
        #expect(newName("George.mkv", cut("org"), options: options) == "Gee.mkv")
        options.matchesCase = true
        #expect(newName("George.mkv", cut("ORG"), options: options) == nil)
    }

    @Test func signsAreTakenLiterally() {
        #expect(newName("a$1 b.mkv", [RenameRule(find: "$1", action: .text, replacement: #"\$0"#)]) == #"a\$0 b.mkv"#)
        #expect(newName("Up (x) y.mkv", cut("(x)")) == "Up y.mkv")
    }

    @Test func findsTextStoredInParts() {
        #expect(newName("Cafe\u{301} Up.mkv", cut("Café")) == "Up.mkv")
        #expect(newName("Cafe\u{301}.mkv", cut("x")) == nil)
    }

    @Test func untouchedNamesAreNotTidied() {
        #expect(newName("Up  2009 .mkv", cut("1080p")) == nil)
        #expect(newName("Up  2009 .mkv", []) == nil)
    }

    @Test func reportsNamesThatCannotBeUsed() {
        func problem(_ names: [String], _ rules: [RenameRule], selected: [String]? = nil, tidiesUp: Bool = true) -> RenameChange.Problem? {
            var options = RenameOptions()
            options.tidiesUp = tidiesUp
            let items = names.map { RenameItem(path: "/m/" + $0, isFolder: false) }
            let plan = RenamePlan(items: items, selection: Set((selected ?? names).map { "/m/" + $0 }), rules: rules, options: options)
            #expect(plan.ready.allSatisfy { $0.problem == nil })
            return plan.changes[items[0].id]?.problem
        }
        #expect(problem(["1080p.mkv"], cut("1080p")) == .nothingLeft)
        #expect(problem(["x.Up.mkv"], cut("x"), tidiesUp: false) == .hidden)
        #expect(problem(["Up 720p.mkv", "Up 1080p.mkv"], cut("720p", "1080p")) == .nameTaken)
        #expect(problem(["Up 720p.mkv", "up.mkv"], cut("720p"), selected: ["Up 720p.mkv"]) == .nameTaken)
        #expect(problem(["Up 720p.mkv", "Up.srt"], cut("720p")) == nil)
        #expect(problem(["UP.mkv"], [RenameRule(find: "UP", action: .text, replacement: "Up")]) == nil)
    }

    @Test func rulesThatCannotBeUsedDoNothing() {
        let rule = RenameRule(find: "a", action: .text, replacement: "../x")
        #expect(rule.problem != nil)
        #expect(newName("a.mkv", [rule, RenameRule()]) == nil)
    }

    @Test func countsMatchesInSelectedItems() {
        let items = ["a.b.mkv", "c.d.mkv", "e.mkv"].map { RenameItem(path: "/m/" + $0, isFolder: false) }
        let plan = RenamePlan(items: items, selection: [items[0].id, items[2].id], rules: [dots], options: RenameOptions())
        #expect(plan.matches == [dots.id: 1])
        #expect(plan.ready.map(\.newName) == ["a b.mkv"])
    }
}

struct RenameNumberingTests {
    private func numbering(_ name: String = "Book", _ change: (inout RenameNumbering) -> Void = { _ in }) -> RenameNumbering {
        var result = RenameNumbering()
        result.name = name
        change(&result)
        return result
    }

    private func item(_ name: String, isFolder: Bool = false, created: TimeInterval = 0) -> RenameItem {
        RenameItem(path: "/m/" + name, isFolder: isFolder, created: Date(timeIntervalSince1970: created))
    }

    private func names(_ items: [RenameItem], _ numbering: RenameNumbering, without deselected: String? = nil) -> [String] {
        let selection = Set(items.filter { $0.name != deselected }.map(\.id))
        return RenamePlan(items: items, selection: selection, numbering: numbering).ready.map(\.newName)
    }

    @Test func numbersEveryKindOfFileInOrder() {
        let items = [item("a.jpg"), item("Extras", isFolder: true), item("b.mp4"), item("c.tar.gz"), item("d")]
        #expect(names(items, numbering()) == ["Book 1.jpg", "Book 2.mp4", "Book 3.tar.gz", "Book 4"])
        #expect(names(items, numbering(), without: "b.mp4") == ["Book 1.jpg", "Book 2.tar.gz", "Book 3"])
        #expect(names(items, numbering { $0.includesFolders = true })[1] == "Book 2")
    }

    @Test(arguments: [
        (RenameNumbering.Style.space, "Book 07"), (.dash, "Book-07"), (.underscore, "Book_07"), (.brackets, "Book (07)"),
        (.attached, "Book07"), (.before, "07 Book"), (.beforeWithDot, "07. Book"),
    ])
    func styles(style: RenameNumbering.Style, expected: String) {
        let numbering = numbering(" Book ") { ($0.style, $0.digits) = (style, 2) }
        #expect(numbering.baseName(7) == expected)
        #expect(numbering.baseName(123).contains("123"))
    }

    @Test func startsWhereAsked() {
        #expect(names([item("a.jpg"), item("b.jpg")], numbering { $0.start = 9 }) == ["Book 9.jpg", "Book 10.jpg"])
    }

    @Test(arguments: ["", "  ", "a/b"])
    func needsAUsableName(name: String) { #expect(names([item("a.jpg")], numbering(name)).isEmpty) }

    @Test func numbersAgainInANewOrder() {
        #expect(names([item("Book 2.jpg"), item("Book 1.jpg"), item("Book 3.jpg")], numbering()) == ["Book 1.jpg", "Book 2.jpg"])
    }

    @Test func leavesFilesThatAreNotSelectedAlone() {
        // `a` cannot become 1, so it stays, and nothing can take a name from it either.
        let items = [item("a.jpg"), item("b.jpg"), item("Book 1.jpg")]
        let plan = RenamePlan(items: items, selection: ["/m/a.jpg", "/m/b.jpg"], numbering: numbering())
        #expect(plan.ready.map(\.newName) == ["Book 2.jpg"])
        #expect(plan.changes["/m/a.jpg"]?.problem == .nameTaken)
    }

    @Test func orders() {
        let items = [item("b", created: 3), item("a10", created: 1), item("a2", created: 2)]
        #expect(RenameOrder.name.sorted(items).map(\.name) == ["a2", "a10", "b"])
        #expect(RenameOrder.oldestFirst.sorted(items).map(\.name) == ["a10", "a2", "b"])
        #expect(RenameOrder.newestFirst.sorted(items).map(\.name) == ["b", "a2", "a10"])
    }
}

struct FileRenamerTests {
    private let home: TemporaryHome
    private let renamer: FileRenamer
    private var movies: String { home.path + "/Movies" }

    init() throws {
        home = try TemporaryHome()
        renamer = FileRenamer(homeDirectory: home.path)
    }

    private func plan(_ rules: [RenameRule], subfolders: Bool = true) async throws -> RenamePlan {
        let items = try await renamer.items(in: movies, includesSubfolders: subfolders)
        return RenamePlan(items: items, selection: Set(items.map(\.id)), rules: rules, options: RenameOptions())
    }

    @Test func listsWhatCanBeRenamed() async throws {
        for file in ["b.mkv", "A.B/c.mkv", ".hidden", "Tool.app/Contents/x", "new.mkv.crdownload"] { try home.file("Movies/" + file) }
        let flat = try await renamer.items(in: movies, includesSubfolders: false)
        #expect(flat.map(\.name) == ["A.B", "b.mkv", "Tool.app"])
        #expect(flat.map(\.isFolder) == [true, false, false])
        let all = try await renamer.items(in: movies, includesSubfolders: true)
        #expect(all.map(\.path) == ["A.B", "A.B/c.mkv", "b.mkv", "Tool.app"].map { movies + "/" + $0 })
        #expect(all.map(\.subfolder) == [nil, "A.B", nil, nil])
    }

    @Test func renamesInsideRenamedFoldersAndUndoes() async throws {
        try home.file("Movies/My.Show/E.01.mkv", bytes: 7)
        try home.file("Movies/My.Show/other.mkv")
        let report = await renamer.rename(try await plan([dots]).ready)
        #expect(report.failures.isEmpty && report.completed.count == 2)
        #expect(home.exists("Movies/My Show/E 01.mkv"))
        #expect(report.newPaths(of: ["E.01.mkv", "other.mkv"].reduce(into: []) { $0.insert(movies + "/My.Show/" + $1) }) == [movies + "/My Show/E 01.mkv", movies + "/My Show/other.mkv"])

        let undone = await renamer.undo(report.completed)
        #expect(undone.failures.isEmpty && undone.stepsLeftToUndo.isEmpty)
        #expect(home.exists("Movies/My.Show/E.01.mkv") && !home.exists("Movies/My Show"))
    }

    @Test func neverReplacesAFile() async throws {
        try home.file("Movies/a.b.mkv", bytes: 1)
        let ready = try await plan([dots]).ready
        // Appears after the list was read.
        try home.file("Movies/a b.mkv", bytes: 9)
        let report = await renamer.rename(ready)
        #expect(report.completed.isEmpty && report.failures.count == 1)
        #expect(home.exists("Movies/a.b.mkv"))
        #expect(try Data(contentsOf: URL(fileURLWithPath: movies + "/a b.mkv")).count == 9)
    }

    /// Files hold their size as content, so a swap shows.
    private func sizes() throws -> [String: Int] {
        try Dictionary(uniqueKeysWithValues: FileManager.default.contentsOfDirectory(atPath: movies).map {
            ($0, try Data(contentsOf: URL(fileURLWithPath: movies + "/" + $0)).count)
        })
    }

    @Test(arguments: [[2, 1, 3], [2, 3, 1], [3, 1, 2], [4, 1, 2]])
    func swapsNumbersAndUndoes(order: [Int]) async throws {
        for number in order { try home.file("Movies/Book \(number).jpg", bytes: number) }
        let before = try sizes()
        var numbering = RenameNumbering()
        numbering.name = "Book"
        let items = order.map { RenameItem(path: movies + "/Book \($0).jpg", isFolder: false) }
        let report = await renamer.rename(RenamePlan(items: items, selection: Set(items.map(\.id)), numbering: numbering).ready)
        #expect(report.failures.isEmpty)
        #expect(try sizes() == ["Book 1.jpg": order[0], "Book 2.jpg": order[1], "Book 3.jpg": order[2]])
        #expect(await renamer.undo(report.completed).failures.isEmpty)
        #expect(try sizes() == before)
    }

    @Test func aFailedStepLosesNothing() async throws {
        for number in 1...3 { try home.file("Movies/Book \(number).jpg", bytes: number) }
        var numbering = RenameNumbering()
        numbering.name = "Book"
        let items = [3, 1, 2].map { RenameItem(path: movies + "/Book \($0).jpg", isFolder: false) }
        let ready = RenamePlan(items: items, selection: Set(items.map(\.id)), numbering: numbering).ready
        // Disappears after the list was read, in the middle of the circle.
        try FileManager.default.removeItem(atPath: movies + "/Book 1.jpg")
        let report = await renamer.rename(ready)
        #expect(!report.failures.isEmpty)
        #expect(try Set(sizes().values) == [2, 3])
    }

    @Test func changesOnlyTheCase() async throws {
        try home.file("Movies/UP.mkv")
        let report = await renamer.rename(try await plan([RenameRule(find: "UP", action: .text, replacement: "Up")]).ready)
        #expect(report.failures.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: movies) == ["Up.mkv"])
    }

    @Test func staysOutOfFoldersOfAppsAndMacOS() async throws {
        try home.folder("Library/Data")
        for folder in ["", "/Library", "/Library/Data"] { #expect(!renamer.canRename(in: home.path + folder)) }
        for folder in ["/", "/Applications", "/System", "/Volumes"] { #expect(!renamer.canRename(in: folder)) }
        #expect(renamer.canRename(in: "/Volumes/Films"))
        // A link does not get around it.
        try home.link("Shortcut", to: home.path + "/Library/Data")
        await #expect(throws: TextToolError.self) { try await renamer.items(in: home.path + "/Shortcut", includesSubfolders: false) }
    }
}
