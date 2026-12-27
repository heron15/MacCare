// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import MacCareCore

struct DartSourceTests {
    @Test func tellsCodeFromCommentsAndTexts() {
        let facts = DartFacts([UInt8](#"""
        import 'package:dio/dio.dart';
        // AssetsPath.commented
        /* outer /* AssetsPath.nested */ still a comment */
        final a = Image.asset(AssetsPath.logo);
        final b = r'C:\$raw/x.png';
        final c = 'It\'s ${AssetsPath.inText} and ${pick(AssetsPath.inCode)}';
        final d = '''
        long AssetsPath.long
        ''';
        """#.utf8))
        func has(_ name: String) -> Bool { facts.members.contains(DartFacts.key("AssetsPath.\(name)")) }
        #expect(has("logo") && has("inCode"))
        #expect(!has("commented") && !has("nested") && !has("long"))
        #expect(facts.packages == ["dio"])
        #expect(facts.strings.contains([.text(#"C:\$raw/x.png"#)]))
    }

    @Test func readsConstants() {
        let facts = DartFacts([UInt8](#"""
        abstract final class AssetsPath {
          const AssetsPath._();
          static const String _base = "assets";
          static const logo = 'assets/' 'logo.png';
          static final String icon = "${_base}/icon.svg";
          static const List<String> all = [logo];
          static const Color red = Color(0xffEF3030);
          static const Color clear = Colors.transparent;
          static const int count = 3;
        }
        const other = 'assets/other.png';
        """#.utf8))
        #expect(facts.constants.map(\.name) == ["_base", "logo", "icon", "red", "clear"])
        #expect(facts.constants[1].value == .string([.text("assets/"), .text("logo.png")]))
        #expect(facts.constants[3].value == .color(0xFFEF3030))
        #expect(facts.constants[4].value == .color(nil))
        #expect(facts.ownUses.contains("logo"))
        #expect(facts.strings == [[.text("assets/other.png")]])
    }

    @Test func survivesUnfinishedCode() {
        for text in ["", "'", "class", "class A {", "static const", "class A { static const x = 'a", "'${", "'${a", "/*", "'\\", "\"\"\"x", "$", "'$", "class A { static const String x"] {
            #expect(DartFacts([UInt8](text.utf8)).constants.isEmpty)
        }
    }

    @Test func writesNamesTheWayDartDoes() {
        #expect(DartName.snakeCase("Home Icon-2") == "home_icon_2")
        #expect(DartName.snakeCase("navHomeFilled") == "nav_home_filled")
        #expect(DartName.snakeCase("  ছবি ") == "")
        #expect(DartName.camelCase("settings_personal_info") == "settingsPersonalInfo")
        #expect(DartName.camelCase("3d_box") == "k3dBox")
        #expect(DartName.camelCase("class") == "kClass")
    }
}

struct PubspecAssetsTests {
    private static let sample = """
    name: app
    flutter:
      uses-material-design: true
      assets:
        #- assets/old/
        - assets/images/ # pictures
        - assets/one.json
      fonts:
        - family: Hind
          fonts:
            - asset: assets/fonts/Hind.ttf
    flutter_native_splash:
      image: assets/splash/logo.png
    """

    @Test func readsAndChangesOnlyItsList() {
        var list = PubspecAssets(Self.sample)
        #expect(list.paths == ["assets/images/", "assets/one.json"])
        #expect(list.contains("assets/images/a.png"))
        #expect(!list.contains("assets/images/in/a.png"))
        #expect(!list.textOutsideList.contains("one.json"))
        let isAdded1 = list.add("assets/icons/")
        #expect(isAdded1)
        #expect(list.text == Self.sample.replacingOccurrences(of: "    - assets/one.json\n", with: "    - assets/one.json\n    - assets/icons/\n"))
        list.remove(file: "assets/icons/")
        #expect(list.text == Self.sample)
    }

    @Test func startsAListWhenThereIsNone() {
        var bare = PubspecAssets("name: app\nflutter:\n  uses-material-design: true\n")
        let isAdded2 = bare.add("assets/images/")
        #expect(isAdded2)
        #expect(bare.text == "name: app\nflutter:\n  assets:\n    - assets/images/\n  uses-material-design: true\n")
        var none = PubspecAssets("name: app\n")
        let isAdded3 = none.add("assets/images/")
        #expect(isAdded3)
        #expect(none.text == "name: app\n\nflutter:\n  assets:\n    - assets/images/\n")
        var commented = PubspecAssets("flutter:\n  assets:\n    # - assets/a/\n  generate: true\n")
        let isAdded4 = commented.add("assets/images/")
        #expect(isAdded4)
        #expect(commented.paths == ["assets/images/"])
        // This form is not understood, so it is left alone.
        var short = PubspecAssets("flutter:\n  assets: [assets/a/]\n")
        let isAdded5 = short.add("assets/images/")
        #expect(!isAdded5)
        #expect(short.text == "flutter:\n  assets: [assets/a/]\n")
    }

    @Test func keepsWindowsLineEndsAndFlavors() {
        var list = PubspecAssets("flutter:\r\n  assets:\r\n    - path: assets/a/\r\n      flavors:\r\n        - dev\r\n")
        #expect(list.paths == ["assets/a/"])
        let isAdded6 = list.add("assets/b/")
        #expect(isAdded6)
        #expect(list.text == "flutter:\r\n  assets:\r\n    - path: assets/a/\r\n      flavors:\r\n        - dev\r\n    - assets/b/\r\n")
    }
}

struct FlutterProjectTests {
    private static let paths = """
    class AssetsPath {
      static const String _basePath = "assets";
      static const String _imageBasePath = "$_basePath/images";
      static const String _iconBasePath = "$_basePath/icons";

      static const String logo = "$_imageBasePath/logo.png";
      /// Not used any more.
      static const String oldBanner = "$_imageBasePath/old_banner.png"; // remove?

      static const String home = "$_iconBasePath/home.svg";
      static const String gone = "$_iconBasePath/gone.svg";
    }

    """

    private let home: TemporaryHome
    private let project: String

    init() throws {
        home = try TemporaryHome()
        project = home.path + "/app"
        try home.write("app/pubspec.yaml", """
        name: app
        flutter:
          assets:
            - assets/images/
            - assets/icons/
            - assets/stickers/
          fonts:
            - family: Hind
              fonts:
                - asset: assets/fonts/Hind.ttf
        flutter_native_splash:
          image: assets/splash/splash.png

        """)
        try home.write("app/lib/app/assets_path.dart", Self.paths)
        try home.write("app/lib/main.dart", """
        import 'package:dio/dio.dart';
        final a = Image.asset(AssetsPath.logo);
        final b = SvgPicture.asset('${AssetsPath.home}');
        final c = AssetSource('sounds/tap.mp3');
        final d = 'assets/stickers/$name.png';
        // AssetsPath.oldBanner
        """)
        for (name, size) in [
            ("images/logo.png", 100), ("images/2.0x/logo.png", 300), ("images/old_banner.png", 5000), ("icons/home.svg", 10), ("sounds/tap.mp3", 20),
            ("stickers/cat.png", 30), ("stickers/cat.txt", 1), ("fonts/Hind.ttf", 40), ("fonts/Unused.ttf", 50), ("splash/splash.png", 60), ("images/listed.png", 7), ("images/.DS_Store", 9),
        ] { try home.file("app/assets/" + name, bytes: size) }
        try home.write("app/assets/data.json", #"{"items": [{"picture": "listed.png"}]}"#)
        try home.file("app/build/assets/images/copy.png")
        try home.file("app/assets/images/native.png")
        try home.write("app/android/app/src/main/kotlin/Main.kt", "val a = \"assets/images/native.png\"\n// it's here")
    }

    private func read() async throws -> FlutterCode { try #require(try await FlutterCodeReader(project: project).read()) }
    private func text(_ path: String) throws -> String { try String(contentsOfFile: project + "/" + path, encoding: .utf8) }

    private func editor() -> FlutterProjectEditor {
        var editor = FlutterProjectEditor(project: project)
        editor.moveToTrash = { try FileManager.default.removeItem(at: $0) }
        return editor
    }

    @Test func findsWhatIsUsed() async throws {
        let code = try await read()
        let usage = Dictionary(uniqueKeysWithValues: code.assets.map { ($0.path, $0.usage) })
        #expect(usage == [
            "assets/data.json": .unused, "assets/images/logo.png": .used, "assets/images/old_banner.png": .unused, "assets/icons/home.svg": .used,
            "assets/sounds/tap.mp3": .used, "assets/stickers/cat.png": .possible, "assets/stickers/cat.txt": .unused, "assets/fonts/Hind.ttf": .used,
            "assets/fonts/Unused.ttf": .unused, "assets/splash/splash.png": .used, "assets/images/listed.png": .used,
            "assets/images/native.png": .used,
        ])
        #expect(code.assets.filter(\.isUnused).map(\.path) == ["assets/images/old_banner.png", "assets/stickers/cat.txt"])
        let logo = try #require(code.assets.first { $0.name == "logo.png" })
        #expect(logo.size == 400)
        #expect(logo.files == ["assets/images/logo.png", "assets/images/2.0x/logo.png"])
        #expect(logo.constants == ["AssetsPath.logo"])
        #expect(logo.places == ["lib/main.dart"])
        #expect(logo.isBundled)
        #expect(code.assets.first { $0.name == "tap.mp3" }?.isBundled == false)
        #expect(code.missing.map(\.constant) == ["AssetsPath.gone"])
        #expect(code.assetHome == DartHome(file: "lib/app/assets_path.dart", className: "AssetsPath"))
        #expect(code.importedPackages == ["dio"])
    }

    @Test func readsAgainOnlyAfterAChange() async throws {
        let reader = FlutterCodeReader(project: project)
        #expect(try await reader.read() != nil)
        #expect(try await reader.read() == nil)
        try home.write("app/lib/other.dart", "final x = AssetsPath.oldBanner;")
        let code = try #require(try await reader.read())
        #expect(code.assets.first { $0.name == "old_banner.png" }?.usage == .used)
    }

    @Test func removesFilesAndTheirCode() async throws {
        let code = try await read()
        let change = await editor().remove(code.assets.filter { $0.name == "old_banner.png" }, constantsIn: code.constantFiles)
        #expect(change.paths == ["assets/images/old_banner.png"])
        #expect(change.bytes == 5000)
        #expect(change.problems.isEmpty)
        #expect(!home.exists("app/assets/images/old_banner.png"))
        #expect(try text("lib/app/assets_path.dart") == Self.paths.replacingOccurrences(of: "  /// Not used any more.\n  static const String oldBanner = \"$_imageBasePath/old_banner.png\"; // remove?\n", with: ""))
        try await editor().remove(code.missing)
        #expect(try !text("lib/app/assets_path.dart").contains("gone"))
        let after = try await read()
        #expect(after.missing.isEmpty)
        #expect(after.assets.count == code.assets.count - 1)
    }

    /// When the file cannot go, its code must stay.
    @Test func keepsTheCodeOfAFileThatStays() async throws {
        let code = try await read()
        var editor = editor()
        editor.moveToTrash = { _ in throw TextToolError("No.") }
        let change = await editor.remove(code.assets, constantsIn: code.constantFiles)
        #expect(change.paths.isEmpty)
        #expect(change.problems.count == code.assets.count)
        #expect(try text("lib/app/assets_path.dart") == Self.paths)
    }

    @Test func addsFilesInTheStyleOfTheProject() async throws {
        let new = try home.file("Downloads/Nav Home@3x.PNG", bytes: 3)
        let base = try home.file("Downloads/Nav Home.png", bytes: 2)
        let sound = try home.file("Downloads/Tap.mp3")
        let place = DartHome(file: "lib/app/assets_path.dart", className: "AssetsPath")
        var change = try await editor().add([base, new].map { NewAsset(file: URL(fileURLWithPath: $0)) }, to: "assets/icons", home: place)
        #expect(change.paths == ["assets/icons/nav_home.png", "assets/icons/3.0x/nav_home.png"])
        #expect(change.constants == ["AssetsPath.navHome"])
        #expect(try text("lib/app/assets_path.dart").contains("gone.svg\";\n  static const String navHome = \"$_iconBasePath/nav_home.png\";\n}"))

        // A taken name gets a number, and a new folder goes on the list of the app.
        change = try await editor().add([NewAsset(content: .data(Data([1])), name: "nav home", fileExtension: "png")], to: "assets/icons", home: place)
        #expect(change.constants == ["AssetsPath.navHome2"])
        change = try await editor().add([NewAsset(file: URL(fileURLWithPath: sound))], to: "assets/audios", home: place)
        #expect(try text("pubspec.yaml").contains("    - assets/stickers/\n    - assets/audios/\n"))
        #expect(try text("lib/app/assets_path.dart").contains("tap = \"$_basePath/audios/tap.mp3\";"))
        #expect(home.exists("Downloads/Tap.mp3"))
        let code = try await read()
        #expect(code.assets.first { $0.name == "tap.mp3" && $0.folder == "assets/audios" }?.isBundled == true)
    }

    @Test func startsAClassWhenThereIsNone() async throws {
        try home.folder("empty/lib/core")
        try home.write("empty/pubspec.yaml", "name: empty\n")
        let editor = FlutterProjectEditor(project: home.path + "/empty")
        let place = FlutterProjectEditor.newAssetHome(in: home.path + "/empty")
        #expect(place.file == "lib/core/assets_path.dart")
        let change = try await editor.add([NewAsset(content: .data(Data("<svg/>".utf8)), name: "Star", fileExtension: "svg")], to: "assets/icons", home: place)
        #expect(change.constants == ["AssetsPath.star"])
        let color = try await editor.addColor(0xFF1447E6, name: "Brand Blue", to: FlutterProjectEditor.newColorHome(in: home.path + "/empty"))
        #expect(color == "AppColors.brandBlue")
        let code = try #require(try await FlutterCodeReader(project: home.path + "/empty").read())
        #expect(code.assets.map(\.constants) == [["AssetsPath.star"]])
        #expect(code.colors.map(\.value) == [0xFF1447E6])
        #expect(code.colors.map(\.isUsed) == [false])
    }

    @Test func refusesPlacesOutsideTheProject() async throws {
        let asset = NewAsset(content: .data(Data([1])), name: "a", fileExtension: "png")
        for folder in ["", "../x", "/tmp", "assets/../../x", "lib/images", "assets//x", ".git"] {
            await #expect(throws: (any Error).self) { try await editor().add([asset], to: folder, home: nil) }
        }
        try home.folder("outside")
        try home.link("app/assets/linked", to: home.path + "/outside")
        let change = try await editor().add([asset], to: "assets/linked", home: nil)
        #expect(change.paths.isEmpty && change.problems.count == 1)
        #expect(!home.exists("outside/a.png"))
    }

    @Test func renamesFileAndCode() async throws {
        let code = try await read()
        let logo = try #require(code.assets.first { $0.name == "logo.png" })
        let change = try await editor().rename(logo, to: "Brand Mark", code: code.constantFiles)
        #expect(change.constants == ["AssetsPath.brandMark"])
        #expect(home.exists("app/assets/images/2.0x/brand_mark.png"))
        #expect(try text("lib/app/assets_path.dart").contains("static const String brandMark = \"$_imageBasePath/brand_mark.png\";"))
        #expect(try text("lib/main.dart").contains("Image.asset(AssetsPath.brandMark)"))

        let icon = try #require(code.assets.first { $0.name == "home.svg" })
        _ = try await editor().rename(icon, to: "start", code: code.constantFiles)
        #expect(try text("lib/main.dart").contains("'${AssetsPath.start}'"))
        let splash = try #require(code.assets.first { $0.name == "splash.png" })
        _ = try await editor().rename(splash, to: "intro", code: code.constantFiles)
        #expect(try text("pubspec.yaml").contains("image: assets/splash/intro.png"))

        // These are named in a way that cannot be changed for sure.
        for name in ["cat.png", "tap.mp3"] {
            let asset = try #require(code.assets.first { $0.name == name })
            await #expect(throws: (any Error).self) { try await editor().rename(asset, to: "x", code: code.constantFiles) }
            #expect(home.exists("app/" + asset.path))
        }
        #expect(try await read().missing.map(\.constant) == ["AssetsPath.gone"])
    }

    @Test func findsUnusedColors() async throws {
        try home.write("app/lib/app/app_colors.dart", """
        class AppColors {
          static const Color primary = Color(0xff1447E6);
          static const Color old = Color(0xffFAA82A);
          static const Color inside = Color(0xff000000);
          static const List<Color> tints = [inside];
        }
        class _Painter { static const Color line = Color(0xff123456); }
        """)
        try home.write("app/lib/theme.dart", "final x = AppColors.primary;")
        let code = try await read()
        #expect(code.colors.map(\.constant) == ["AppColors.primary", "AppColors.old", "AppColors.inside"])
        #expect(code.colors.map(\.isUsed) == [true, false, true])
        #expect(code.colorHome?.className == "AppColors")
        try await editor().remove(code.colors.filter { !$0.isUsed })
        #expect(try !text("lib/app/app_colors.dart").contains("old"))
    }
}
