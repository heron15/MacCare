cask "maccare" do
  version "1.2.1"
  sha256 "6d1b6057bdd3dbcfac996a82d9bba2bdc6f3561e2c4cc39e0c3d20402753172a"

  url "https://github.com/heron15/MacCare/releases/download/v#{version}/MacCare.dmg"
  name "MacCare"
  desc "Care, everyday and developer tools in one app"
  homepage "https://github.com/heron15/MacCare"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "MacCare.app"

  uninstall quit: "local.maccare.app"

  zap trash: [
    "~/Library/Application Support/MacCare",
    "~/Library/Caches/local.maccare.app",
    "~/Library/HTTPStorages/local.maccare.app",
    "~/Library/Preferences/local.maccare.app.plist",
    "~/Library/Saved Application State/local.maccare.app.savedState",
  ]

  caveats <<~EOS
    MacCare is not notarized by Apple, so macOS blocks it the first time.
    Open it once, then choose Open Anyway next to MacCare in
    System Settings > Privacy & Security.
  EOS
end
