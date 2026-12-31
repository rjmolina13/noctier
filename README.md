<!-- Improved compatibility of back to top link: See: https://github.com/othneildrew/Best-README-Template/pull/73 -->
<a id="readme-top"></a>

<!-- PROJECT SHIELDS -->
[![Contributors][contributors-shield]][contributors-url]
[![Forks][forks-shield]][forks-url]
[![Stargazers][stars-shield]][stars-url]
[![Issues][issues-shield]][issues-url]
[![GPL-3.0-or-later License][license-shield]][license-url]



<!-- PROJECT LOGO -->
<br />
<div align="center">
  <a href="https://github.com/rjmolina13/noctier">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/logo-dark.svg">
      <img src="docs/assets/readme/logo.svg" alt="Noctier Logo" width="88" height="88">
    </picture>
  </a>

<h3 align="center">Noctier</h3>

  <p align="center">
    Noctier is a local-first fork of Vorssaint adding Menu Bar Tray management, customizable menu bar monitors, Antigravity/Gemini AI tracking, and community fixes.
    <br />
    One Apple Silicon menu bar icon doing the job of a dozen Mac utilities. Install only what you use.
    <br />
    <a href="https://github.com/rjmolina13/noctier/tree/main/docs"><strong>Explore the docs »</strong></a>
    <br />
    <br />
    <a href="#usage">View Screenshots</a>
    &middot;
    <a href="https://github.com/rjmolina13/noctier/issues/new?template=bug_report.yml">Report Bug</a>
    &middot;
    <a href="https://github.com/rjmolina13/noctier/issues/new?template=feature_request.yml">Request Feature</a>
  </p>
</div>



<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#fork-disclaimer">Fork Disclaimer</a></li>
        <li><a href="#built-with">Built With</a></li>
      </ul>
    </li>
    <li>
      <a href="#getting-started">Getting Started</a>
      <ul>
        <li><a href="#prerequisites">Prerequisites</a></li>
        <li><a href="#installation">Installation</a></li>
        <li><a href="#unsigned-macos-gatekeeper-note">Unsigned macOS Gatekeeper Note</a></li>
      </ul>
    </li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>



<!-- ABOUT THE PROJECT -->
## About The Project

<div align="center">
  <img src="docs/assets/readme/panel-overview.png" width="320" alt="Noctier Menu Bar Panel">
  <img src="docs/assets/readme/about-noctier.png" width="520" alt="Noctier Settings and About">
</div>

<br />

Noctier bundles everyday macOS utilities behind a single native menu bar icon: per-app audio mixing, real-time system monitoring and fan control, a live-preview app switcher and window layout manager, Menu Bar Tray hiding and custom stats, Dynamic Island with AI agent tracking (Claude, Codex, OpenCode, Copilot, Cursor, Antigravity, Gemini), clipboard history, text snippets, screen capture and recording, a floating shelf, and app cleanup tools.

Every module is optional: uninstalled features stop loading entirely and disappear from the interface, and setup only requests permissions for features you enable. Noctier is **100% local-first** with no accounts, no analytics, and no remote upload or feedback servers.

### Fork Disclaimer

> [!NOTE]
> **Noctier** is a local-first fork of [**Vorssaint (`vorssaint/vorssaint-utils`)**](https://github.com/vorssaint/vorssaint-utils) adding Menu Bar Tray management, customizable menu bar monitors, Antigravity/Gemini AI tracking, and community fixes.
> This project retains the original **GPL-3.0-or-later** license by the original author (Vorssaint) while using its own application name, icon, version series (`v4.0.0+`), bundle identifier (`com.noctier.app`), signing identity, and local-first architecture in compliance with [TRADEMARKS.md](TRADEMARKS.md). Noctier is not endorsed by or affiliated with Vorssaint.

#### What's Different from Vorssaint (`v3.4.7`)

* **Menu Bar Tray Manager**: 3-tier `Always Shown / Hidden / Always Hidden` organization, permanent bounded spacers on macOS 27 that keep all stock macOS icons intact, Floating Ice Bar, Quick Search, Automation Rules, Appearance Overlay, Screen Corners, multi-icon per-app support, and universal system menu bar spacing.
* **Customizable Menu Bar Monitor**: Separate metric items, per-element spacing, dynamic width sizing, independent Label and Value fonts/styles/sizes, vertical Y-axis offset alignment, hide-app-icon toggle, and signed Power charging vs discharging readouts.
* **Antigravity & Gemini CLI AI Tracking**: Live Dynamic Island agent tracking, quota monitoring, and a local Coucou-style hook server alongside Claude, Codex, Cursor, OpenCode, and Copilot.
* **100% Local-First Privacy**: Removed all remote screenshot/recording upload and third-party feedback servers; captures save locally under `~/Pictures/Noctier/` and bug reports open pre-filled GitHub Issues on `rjmolina13/noctier`.
* **Independent Versioning & Releases**: Versioned from `v4.0.0-beta.1` (build `400`) under `com.noctier.app` with self-signed CI builds, `SHA256SUMS` verification, and a starter Homebrew Cask (`Casks/noctier.rb`).
* **Audited Upstream PR Fixes**: Community fixes integrated ahead of upstream across Audio Mixer, Mic Mute, Menu Panel, Display Brightness, Fan Control, and Dynamic Island.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



### Built With

* [![Swift][Swift-badge]][Swift-url]
* [![SwiftUI][SwiftUI-badge]][SwiftUI-url]
* [![macOS][macOS-badge]][macOS-url]

Built natively with Swift, SwiftUI, AppKit, CoreAudio, ScreenCaptureKit, and IOKit with zero external Swift Package dependencies.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- GETTING STARTED -->
## Getting Started

### Prerequisites

* Apple Silicon Mac (M1 or newer)
* macOS 14 Sonoma or newer
* Xcode Command Line Tools (`xcode-select --install`) when building from source

### Installation

#### Option 1: Build and Install from Source (Recommended)

1. Clone the repository:
   ```sh
   git clone https://github.com/rjmolina13/noctier.git
   cd noctier
   ```
2. Build, create the stable local `Noctier Signing` identity, install to `/Applications/Noctier.app`, and launch:
   ```sh
   ./build.sh --install --relaunch
   ```
3. To test changes alongside your installed copy without replacing it:
   ```sh
   ./build.sh --dev --install
   ```

#### Option 2: GitHub Release DMG (Self-Signed Community Build)

1. Download `Noctier-<version>.dmg` from [GitHub Releases](https://github.com/rjmolina13/noctier/releases).
2. Drag **Noctier.app** into `/Applications`.
3. Clear the browser quarantine flag once (see below), then open Noctier.

#### Option 3: Personal Homebrew Tap

A ready-to-use cask definition is provided in [`Casks/noctier.rb`](Casks/noctier.rb) for tap distribution:
```sh
brew tap rjmolina13/tap
brew install --cask noctier
```

### Unsigned macOS Gatekeeper Note

Community releases are signed with a reusable self-signed certificate (`Noctier Signing`, not Apple-notarized) so macOS preserves your Accessibility and Screen Recording permissions across updates without requiring a paid Apple Developer account. On first launch after downloading a DMG from a browser, clear the quarantine attribute once:

```sh
xattr -cr /Applications/Noctier.app
```

To uninstall Noctier completely (including helper daemon, login item, permissions, and preferences):

```sh
./Tools/uninstall.sh
```

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- USAGE EXAMPLES -->
## Usage

### Modular Features Hub & Permissions

Choose only the tools you want in **Settings > Features**. Noctier explains every macOS permission clearly and flags unused permissions with a one-click reset.

<div align="center">
  <img src="docs/assets/readme/features-hub.png" width="720" alt="Noctier Features Hub">
</div>

<br />

<div align="center">
  <img src="docs/assets/readme/permissions.png" width="720" alt="Noctier Permissions">
</div>

### Menu Bar Tray, Custom Metrics & Dynamic Island

Manage crowded menu bar icons, customize live hardware metrics, and monitor media, timers, and AI coding agents directly in the Dynamic Island.

<div align="center">
  <img src="docs/assets/readme/menubar-tray.png" width="720" alt="Noctier Menu Bar Tray Settings">
</div>

<br />

<div align="center">
  <img src="docs/assets/readme/dynamic-island.png" width="720" alt="Noctier Dynamic Island Settings">
</div>

### Local-First Bug Reports & Captures

Screenshots and screen recordings stay local on your Mac (`~/Pictures/Noctier/Captures/` and `~/Pictures/Noctier/Issues/`). Reporting a bug from inside Noctier can capture a local screenshot or recording, open a pre-filled GitHub Issue template on `rjmolina13/noctier`, and reveal the exact file in Finder for drag-and-drop upload.

<div align="center">
  <img src="docs/assets/readme/feedback-github-issue.png" width="540" alt="Noctier Local Feedback and GitHub Issue Flow">
</div>

_For detailed guides, see [Privacy](docs/PRIVACY.md), [Permissions](docs/PERMISSIONS.md), [Troubleshooting](docs/TROUBLESHOOTING.md), and [Contributing](CONTRIBUTING.md)._

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- ROADMAP -->
## Roadmap

- [x] Independent Noctier identity, flat Monochrome Horizon Eclipse icon, and `com.noctier.app` bundle isolation
- [x] Local-first screenshot/recording storage and pre-filled GitHub Issue reporting with automatic Finder reveal
- [x] Menu Bar Tray hiding, automation, custom menu bar metrics, and Antigravity/Gemini AI agent tracking
- [x] Self-signed CI release workflow (`SHA256SUMS`) and Homebrew Cask template (`Casks/noctier.rb`)
- [ ] Publish tagged DMG releases and companion `rjmolina13/homebrew-tap`

See the [open issues](https://github.com/rjmolina13/noctier/issues) for proposed features and known issues.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- CONTRIBUTING -->
## Contributing

Contributions are welcome and accepted under **GPL-3.0-or-later**. See [CONTRIBUTING.md](CONTRIBUTING.md) for architecture notes, build commands, and test suites (`./build.sh --test`).

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feat/amazing-feature`)
3. Run `./build.sh`, `./build/Noctier --selftest`, and `./build.sh --test`
4. Commit your Changes (`git commit -m 'feat(scope): add amazing feature'`)
5. Push to the Branch (`git push origin feat/amazing-feature`)
6. Open a Pull Request

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- LICENSE -->
## License

Distributed under the **GNU General Public License v3.0 or later (GPL-3.0-or-later)**. See [`LICENSE`](LICENSE) for the full text.

Noctier is a fork of [vorssaint/vorssaint-utils](https://github.com/vorssaint/vorssaint-utils) and retains the original **GPL-3.0-or-later** license and copyright notices of the original author (**Copyright (C) 2026 Vorssaint**), alongside modifications by Noctier Contributors. Vendored MIT components retain their respective licenses:
* `cgif` (`Sources/RecorderGIFCodec/vendor/cgif/LICENSE`, MIT)
* Blank Finder New File templates (`Resources/FinderNewFileTemplates/LICENSE-MenuWish.txt`, MIT)

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- CONTACT -->
## Contact

Ronanj Molina ([@rjmolina13](https://github.com/rjmolina13))

Project Link: [https://github.com/rjmolina13/noctier](https://github.com/rjmolina13/noctier)

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- ACKNOWLEDGMENTS -->
## Acknowledgments

* [**Vorssaint (`vorssaint/vorssaint-utils`)**](https://github.com/vorssaint/vorssaint-utils) for creating the original open-source macOS menu bar toolkit under GPL-3.0-or-later
* [cgif](https://github.com/dloebl/cgif) (MIT) for fast local GIF encoding
* [MenuWish Templates](Resources/FinderNewFileTemplates/LICENSE-MenuWish.txt) (MIT) for Finder New File blank document templates
* [Best-README-Template](https://github.com/othneildrew/Best-README-Template) for the README structure

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- MARKDOWN LINKS & IMAGES -->
[contributors-shield]: https://img.shields.io/github/contributors/rjmolina13/noctier.svg?style=for-the-badge
[contributors-url]: https://github.com/rjmolina13/noctier/graphs/contributors
[forks-shield]: https://img.shields.io/github/forks/rjmolina13/noctier.svg?style=for-the-badge
[forks-url]: https://github.com/rjmolina13/noctier/network/members
[stars-shield]: https://img.shields.io/github/stars/rjmolina13/noctier.svg?style=for-the-badge
[stars-url]: https://github.com/rjmolina13/noctier/stargazers
[issues-shield]: https://img.shields.io/github/issues/rjmolina13/noctier.svg?style=for-the-badge
[issues-url]: https://github.com/rjmolina13/noctier/issues
[license-shield]: https://img.shields.io/github/license/rjmolina13/noctier.svg?style=for-the-badge
[license-url]: https://github.com/rjmolina13/noctier/blob/main/LICENSE
[Swift-badge]: https://img.shields.io/badge/Swift-F05138?style=for-the-badge&logo=swift&logoColor=white
[Swift-url]: https://swift.org/
[SwiftUI-badge]: https://img.shields.io/badge/SwiftUI-0071E3?style=for-the-badge&logo=apple&logoColor=white
[SwiftUI-url]: https://developer.apple.com/xcode/swiftui/
[macOS-badge]: https://img.shields.io/badge/macOS_14%2B_Apple_Silicon-000000?style=for-the-badge&logo=apple&logoColor=white
[macOS-url]: https://www.apple.com/macos/
