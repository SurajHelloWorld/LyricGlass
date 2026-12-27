# LyricGlass

> **Status:** Both editions build and pass automated checks across **Ubuntu**, **Fedora**, and **Arch Linux (KDE Plasma 6)**. The **pure-QML `.plasmoid` (KDE Store edition)** is the **primary product** — zero compiling, zero C++, zero KWallet prompts, ~57 KB with pre-baked cross-arch Qt 6 shaders. Live Plasma 6 Wayland desktop testing is the final step before tagging `v0.1.0`.

A standalone, open-source **KDE Plasma 6** desktop widget that displays animated, real-time synchronized song lyrics from any MPRIS2-compatible music player or web browser, with genuine **Liquid Glass** SDF optics, intelligent music detection, and a privacy-first design.

LyricGlass is completely independent of [Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced) and does not require any specific music player to be installed.

## Target Platform

- **All modern Linux distributions running KDE Plasma 6.0+** — including Fedora, Arch, Kubuntu, Debian, openSUSE, EndeavourOS, NixOS, and immutable OSes (SteamOS, Bazzite, Fedora Kinoite, Aeon)
- Standard supported Linux kernels (**6.1+ LTS** and newer — kernel version is not a blocker for Liquid Glass shaders)
- Wayland (primary) and X11, AMD & Intel integrated/dedicated GPUs

## Two Editions — Pick What Fits You

| Feature | **KDE Store Pure-QML `.plasmoid` (Primary / Recommended)** | **Optional Native C++ Edition** |
| :--- | :--- | :--- |
| Install | 1-click from **KDE Store / Get New Widgets…** or `kpackagetool6` | Compile via `./scripts/install.sh` or RPM |
| Works on immutable OSes (SteamOS / Kinoite / Bazzite) | Yes | Limited (requires overlay/packaging) |
| KWallet prompts | **None** | Optional (`KF6::Wallet` with `0600` fallback) |
| Liquid Glass SDF shaders (`.qsb`) | Yes (pre-baked cross-arch bytecode bundled) | Yes |
| MPRIS2 music detection & hysteresis | Yes (`org.kde.plasma.private.mpris` + `Classifier.js`) | Yes (event-driven D-Bus + `SessionSelector`) |
| Providers | Better Lyrics (TTML), QQ Music (QRC), KuGou, LRCLIB, lyrics.ovh (keyless HTTPS) | All above + LRC.RED (with contact email) & NetEase (YRC) |
| Local sidecar `.lrc` & embedded TagLib tags | No | Yes |
| Persistent cache | `QtQuick.LocalStorage` SQLite | Atomic XDG JSON files |
| Network isolation | Strict HTTPS host allowlist, timeouts, 512 KiB cap | Same + out-of-process `lyricglass-helper` |
| Automatic artwork-derived colors | KDE accent / white / monochrome / custom | Local artwork palette extraction |

## Quick Install — Pure-QML `.plasmoid` (All KDE Plasma 6 Distros)

```bash
# Install from a built/downloaded .plasmoid archive:
kpackagetool6 --type Plasma/Applet --install LyricGlass-v0.1.0.plasmoid

# Or build it yourself (requires only qt6 shader tools / qsb):
./scripts/build-plasmoid.sh
kpackagetool6 --type Plasma/Applet --install dist/LyricGlass-v0.1.0.plasmoid
```

To remove:

```bash
kpackagetool6 --type Plasma/Applet --remove io.github.SurajHelloWorld.LyricGlass
```

After installing, right-click your KDE Plasma 6 desktop → **Add Widgets…** → search **LyricGlass**.

*(For **KDE Store** submission, upload `dist/LyricGlass-v0.1.0.plasmoid` directly — it contains `metadata.json` at root, `COPYING`, `NOTICE.md`, pure QML/JS, and pre-baked `.qsb` shader bytecode.)*

## Optional: Build the Full Native C++ Edition

Only needed if you want TagLib embedded lyrics, local sidecar `.lrc` files, out-of-process `lyricglass-helper`, or optional `lrc.red`/NetEase/`KF6::Wallet` support.

### Dependencies

- **Fedora / openSUSE:** `cmake ninja-build gcc-c++ pkgconfig qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel kf6-kwallet-devel taglib-devel`
- **Ubuntu / Debian:** `cmake ninja-build g++ pkg-config qt6-base-dev qt6-declarative-dev qt6-shadertools-dev libtag1-dev` (plus `libkf6wallet-dev` on KDE Plasma 6 releases)
- **Arch Linux:** `cmake ninja gcc pkgconf qt6-base qt6-declarative qt6-shadertools kwallet taglib`

```bash
./scripts/install.sh      # build, test, and install
./scripts/uninstall.sh    # remove cleanly
```

## Architecture Overview

| Component | Path | Purpose |
| :--- | :--- | :--- |
| **Pure-QML KDE Store Package** | `plasmoid/` | Primary distro-independent widget (`org.kde.plasma.private.mpris`, `Matcher.js`, `Classifier.js`, `Parsers.js`, `Providers.js`, `Cache.js`, `GlassSurface.qml`, `LyricRow.qml`, `WaveLoader.qml`, `HoverControls.qml`, 6 Kirigami config pages) |
| **Plasmoid Builder** | `scripts/build-plasmoid.sh` | Bakes cross-arch `.qsb` shaders, packages `dist/LyricGlass-v0.1.0.plasmoid`, generates `dist/SHA256SUMS` |
| **JS Unit Tests** | `tests/test_js_modules.js` | Node.js test suite for `Matcher.js`, `Classifier.js`, `Parsers.js` (TTML/QRC/eLRC/XXE/RTL), and `Providers.js` HTTPS allowlist |
| **Optional C++ Helper** | `src/helper/` | Out-of-process `lyricglass-helper` (max 4 concurrent, HTTPS-only, explicit host allowlist, no redirects/proxies, 512 KiB cap, 6.5 s timeout, safe parsers) |
| **Optional C++ QML Plugin** | `src/plugin/` | `MprisWatcher`, `MusicClassifier`, `SessionSelector`, `SyncClock`, `LyricsCache`, `LocalLyrics`, `ArtworkPalette`, `WallpaperProvider`, `SecretStore`, `HelperClient`, `LyricGlassController` |
| **Optional C++ Package** | `package/` | Plasma 6 widget frontend consuming `io.github.SurajHelloWorld.LyricGlass` |
| **C++ Unit Tests** | `tests/tst_lyricglass.cpp` | QtTest suite covering C++ matching, parsing, classification, hysteresis, sync clock, atomic cache, and helper IPC |
| **SDF Liquid Glass Shaders** | `plasmoid/contents/ui/shaders/` | Qt 6 RHI GLSL 440 vertex/fragment shaders (rounded-box SDF bevel, Snell UV refraction, RGB chromatic dispersion, Fresnel specular rim, interior blur) |
| **Phase 2 WebGL Prototype** | `prototype/index.html` | Standalone visual prototype (not embedded in the native widget) |

## Privacy & Security

- Zero telemetry, analytics, ads, audio uploading, library scanning, microphone access, screen recording, or remote album artwork downloading.
- In the **KDE Store pure-QML edition**: zero KWallet usage, zero credentials stored, strictly keyless HTTPS endpoints on an explicit host allowlist (`api.betterlyrics.org`, `lyrics.kugou.com`, `lrclib.net`, `api.lyrics.ovh`). Only minimal title, artist, album, and duration metadata are sent.
- Optional **Liquid Glass wallpaper refraction** only loads a local file path (`file://` or `/...`) you explicitly choose — never screenshots or remote URLs.
- Offline-only mode disables all network lookups completely.

## Honest Notes on Limitations

- **MPRIS music detection:** Cannot be 100% perfect from MPRIS metadata alone (browsers vary in what `xesam:*` fields they expose). Strict/Balanced/Permissive modes, allowlists/blocklists, and a per-track manual override are provided.
- **Liquid Glass refraction:** Tier 1 (`Qt 6 ShaderEffect`) bends a static local wallpaper texture cleanly on every Plasma 6 distro. Live refraction of arbitrary moving windows behind a floating desktop widget requires a compositor-level KWin effect (Tier 2).
- **SELinux:** Normal user-session widgets run unconfined with no custom policy required. Live enforcing-mode verification is still pending on real hardware.

## Verification Status

Automated checks run locally and in GitHub Actions CI:

- **Pure-QML JS unit tests (`tests/test_js_modules.js`):** 9/9 passed
- **Pure-QML `.plasmoid` build (`scripts/build-plasmoid.sh`):** 57 KB archive with baked `.qsb` shaders + `SHA256SUMS` + `kpackagetool6` install validation
- **Optional C++ edition (`ubuntu-qt6`, `fedora-kde6`, `arch-kde6`):** Builds and passes `ctest` (`QT_QPA_PLATFORM=offscreen`)
- **QML syntax (`qmllint --bare`):** 0 syntax errors

*Still requires a real KDE Plasma 6 desktop for final sign-off:* live `plasmashell` Wayland rendering, wallpaper refraction, multi-monitor fractional scaling, live third-party lyrics endpoints, and SELinux enforcing verification.

## License

Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [`COPYING`](COPYING) and [`NOTICE.md`](NOTICE.md).
