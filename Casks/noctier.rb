# Homebrew Cask template for a personal tap (e.g. rjmolina13/homebrew-tap)
# Copy this file to Casks/noctier.rb in github.com/rjmolina13/homebrew-tap
# Users install with:
#   brew tap rjmolina13/tap
#   brew install --cask noctier

cask "noctier" do
  version "4.0.0-beta.1"
  sha256 :no_check # Replace with SHA-256 from SHA256SUMS on each tagged release

  url "https://github.com/rjmolina13/noctier/releases/download/v#{version}/Noctier-#{version}.dmg"
  name "Noctier"
  desc "Local-first modular macOS menu bar toolkit (fork of Vorssaint)"
  homepage "https://github.com/rjmolina13/noctier"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "Noctier.app"

  # Community builds are self-signed (not Apple-notarized). Clear the browser/download
  # quarantine flag so Gatekeeper opens Noctier cleanly on Apple Silicon.
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-cr", "#{appdir}/Noctier.app"],
                   sudo: false
  end

  uninstall quit: "com.noctier.app"

  zap trash: [
    "~/Library/Application Support/com.noctier.app",
    "~/Library/Caches/com.noctier.app",
    "~/Library/HTTPStorages/com.noctier.app",
    "~/Library/Preferences/com.noctier.app.plist",
    "~/Library/Preferences/com.noctier.app.finder-new-file-menu.plist",
    "~/Library/Saved Application State/com.noctier.app.savedState",
  ]
end
