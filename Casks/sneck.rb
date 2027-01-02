cask "sneck" do
  # Filled in by scripts/update-cask.sh once a release is published.
  version "0.3.0"
  sha256 "5a99c4acf970b1e908a3c7b3d5b3e491d49d549f470a1eed52509a254d565cbd"

  url "https://github.com/dbarobin/sneck/releases/download/v#{version}/Sneck-#{version}.dmg"
  name "Sneck"
  desc "Menu bar switches for system settings and everyday actions"
  homepage "https://github.com/dbarobin/sneck"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "Sneck.app"

  uninstall launchctl: "io.github.dbarobin.sneck.helper",
            quit:      "io.github.dbarobin.sneck",
            delete:    [
              "/Library/LaunchDaemons/io.github.dbarobin.sneck.helper.plist",
              "/Library/PrivilegedHelperTools/io.github.dbarobin.sneck.helper",
            ]

  zap trash: "~/Library/Preferences/io.github.dbarobin.sneck.plist"

  caveats <<~EOS
    Sneck is not notarized by Apple. If macOS blocks the first launch, open
    System Settings > Privacy & Security and choose "Open Anyway".
  EOS
end
