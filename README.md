# LyricGlass

> **Status: Phase 3 Core Implementation Complete** — Native C++20/Qt 6 backend, isolated `lyricglass-helper`, baked RHI SDF Liquid Glass shaders (`.qsb`), Plasma 6 QML widget package, configuration pages, RPM spec, GitHub Actions CI, and QtTest unit suite are implemented and pushed. Real Plasma 6 desktop testing (Wayland/KWin) and release packaging (Phase 4 & 5) are next.

A standalone, open-source **KDE Plasma 6** desktop widget that displays animated, real-time synchronized song lyrics from any MPRIS2-compatible music player or web browser, with genuine **Liquid Glass** SDF optics, intelligent music detection, adaptive artwork-derived colors, and a privacy-first out-of-process networking architecture.

LyricGlass is completely independent of [Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced) and does not require any specific music player to be installed.

## Target Platform

- **All modern Linux distributions running KDE Plasma 6** (Fedora, Arch, Kubuntu, Debian, openSUSE, NixOS, etc.)
- Standard supported Linux kernels (**6.1+ LTS** and newer — kernel version is not a blocker for Liquid Glass shaders)
- Wayland (primary) and X11, AMD & Intel integrated/dedicated GPUs, Qt 6.4+ (6.6+ recommended), KDE Frameworks 6.0+

## Architecture Overview

| Component | Path | Purpose |
| :--- | :--- | :--- |
| **Shared Types & JSON** | `src/common/` | `LyricsDocument`, `LyricLine`, `LyricWord`, `TrackMetadata`, IPC/cache serialization |
| **Isolated Lyrics Helper** | `src/helper/` | Out-of-process `lyricglass-helper` (`QNetworkAccessManager`, max 4 concurrent, HTTPS-only, explicit host allowlist, no redirects/proxies, 512 KiB cap, 6.5 s timeout, immediate ticket cancellation, safe DTD-rejecting TTML/QRC/YRC/eLRC/LRC/KuGou parsers) |
| **QML Extension Plugin** | `src/plugin/` | `MprisWatcher` (event-driven D-Bus with unique-owner mapping), `MusicClassifier`, `SessionSelector` (1500 ms hysteresis + lock), monotonic `SyncClock`, atomic XDG `LyricsCache`, `LocalLyrics` (sidecar + optional TagLib), `ArtworkPalette` (local only), `WallpaperProvider`, `SecretStore` (`KF6::Wallet` + `0600` fallback), `HelperClient`, `LyricGlassController` |
| **Plasma 6 Widget Package** | `package/` | `metadata.json` (`X-Plasma-API-Minimum-Version: 6.0`), `PlasmoidItem` `main.qml`, `GlassSurface.qml`, `LyricRow.qml` (HarfBuzz-safe dual-layer LTR/RTL karaoke sweep), `WaveLoader.qml`, `HoverControls.qml`, KConfigXT `main.xml`, 6 native Kirigami config pages |
| **SDF Liquid Glass Shaders** | `package/contents/ui/shaders/` | Qt 6 RHI GLSL 440 vertex/fragment shaders baked via `qsb` (rounded-box SDF bevel, Snell UV refraction, RGB chromatic dispersion, Fresnel specular rim, interior blur) |
| **Automated Tests** | `tests/tst_lyricglass.cpp` | QtTest suite covering matching/Bollywood normalization, XXE rejection, Better Lyrics `preferWordStart`, QRC/YRC/KuGou/eLRC/Urdu RTL, music classifier, hysteresis, monotonic sync clock, atomic cache/recovery, host allowlist, and isolated helper IPC |
| **Phase 2 WebGL Prototype** | `prototype/index.html` | Standalone visual prototype (not embedded in the native widget) |

## Build & Test

### Dependencies

- **Fedora / openSUSE:** `cmake ninja-build gcc-c++ pkgconfig qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel kf6-kwallet-devel taglib-devel`
- **Ubuntu / Debian:** `cmake ninja-build g++ pkg-config qt6-base-dev qt6-declarative-dev qt6-shadertools-dev libtag1-dev` (plus `libkf6wallet-dev` on KDE Plasma 6 releases)
- **Arch Linux:** `cmake ninja gcc pkgconf qt6-base qt6-declarative qt6-shadertools kwallet taglib`

### Quick Install (Any Linux Distro with KDE Plasma 6)

```bash
./scripts/install.sh
```

Or manually:

```bash
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON
cmake --build build
ctest --test-dir build --output-on-failure
sudo cmake --install build
```

To uninstall cleanly:

```bash
./scripts/uninstall.sh
```

After installing, right-click your KDE Plasma 6 desktop → **Add Widgets…** → search **LyricGlass**.

> **Minimum requirement:** **KDE Plasma 6.0+** on any modern Linux distribution (Fedora, Arch, Kubuntu, Debian, openSUSE, EndeavourOS, NixOS, etc.). No specific distro or bleeding-edge kernel is required.

## Privacy & Security

- Zero telemetry, analytics, ads, audio uploading, library scanning, microphone access, screen recording, or remote album artwork downloading.
- File paths, `xesam:url`, and `mpris:artUrl` never cross IPC to `lyricglass-helper`.
- Optional credentials (`lrc.red` contact email, Better Lyrics API key) are isolated strictly to their matching provider host and stored in `KF6::Wallet` when available.
- Offline-only mode disables all network lookups completely.

## Verification Status

Verified across **three Linux distribution families** via GitHub Actions CI ([run `52132077300`](https://github.com/SurajHelloWorld/LyricGlass/actions/runs/52132077300)) and local build:

- **Ubuntu 24.04 (`Qt 6.4.2`, GCC 13, TagLib, `qsb`):** Build + `ctest` (headless, `QT_QPA_PLATFORM=offscreen`) **PASSED**
- **Fedora (`Qt 6.10.3`, `KF6::Wallet 6.30`, ECM, TagLib, `qsb`):** Build + `ctest` **PASSED**
- **Arch Linux (full KDE Plasma 6 `plasma-workspace`, `kwallet`, ECM, TagLib, `qsb`):** Build + `cmake --install` + `ctest` + `kpackagetool6 --type Plasma/Applet --install package` + `metadata.json` validation **PASSED**
- **QML lint (`qmllint --bare`):** **0 syntax errors** across all QML files

*Still requires your real desktop for final Phase 4/5 sign-off:* live `plasmashell` Wayland visual rendering, multi-monitor fractional scaling check, live third-party lyrics providers, and real `KWallet` unlock prompt.

## Roadmap

- [x] **Phase 1:** Research & architecture (`docs/architecture.md`)
- [x] **Phase 2:** Interactive WebGL SDF Liquid Glass prototype (`prototype/index.html`)
- [x] **Phase 3:** Native Plasma 6 C++/QML widget, `lyricglass-helper`, shaders, config UI & unit tests
- [ ] **Phase 4:** Live Plasma 6 Wayland testing, multi-player/multi-monitor/scaling polish & performance profiling
- [ ] **Phase 5:** Distro packages (RPM/SRPM, build guides, checksums) & GitHub Releases

## License

Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [`COPYING`](COPYING) and [`NOTICE.md`](NOTICE.md).
