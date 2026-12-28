# LyricGlass

[![CI Build & Test](https://github.com/SurajHelloWorld/LyricGlass/actions/workflows/ci.yml/badge.svg)](https://github.com/SurajHelloWorld/LyricGlass/actions/workflows/ci.yml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/License-GPL--3.0--or--later-blue.svg)](COPYING)
[![KDE Plasma 6](https://img.shields.io/badge/KDE%20Plasma-6.0%2B-1d99f3.svg)](https://kde.org/plasma-desktop/)

A standalone, open-source **KDE Plasma 6** desktop widget that displays animated, word-synchronized song lyrics from any MPRIS2-compatible music player or web browser, featuring genuine **Liquid Glass** optical refraction, adaptive spring scrolling, intelligent music detection, and a privacy-first design.

LyricGlass is completely independent of [Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced) and does not require any specific music player to be installed.

---

## Highlights (`v1.0.0`)

- **Real Liquid Glass Optics** — Multi-pass Dual Kawase (1–6 levels) and Full-Res Gaussian blur pyramid paired with Snell-on-a-dome superellipse refraction, chromatic edge dispersion, corner specular highlights, brightness/saturation/contrast controls, and **auto-detected live video/animated wallpaper refraction**.
- **Word-by-Word Lyrics by Default** — Queries **[LRC.RED](https://lrc.red)** first (Phase 0, trying up to 3 ranked ISRCs so word-timed soundtrack releases beat line-only compilations), then gracefully falls back to **Better Lyrics** (TTML), **QQ Music** (QRC), **KuGou**, **LRCLIB**, and **lyrics.ovh**.
- **GPU Gradient Word-Sweep Shader** — Pre-baked `word_sweep.frag.qsb` renders silky smoothstep progressive highlighting for **LTR (English, Hindi, Punjabi) and RTL (Urdu)** scripts without breaking HarfBuzz ligatures, paired with subtle word float, sustain emphasis, active halo bloom, and depth-of-field blur.
- **Adaptive Spring Scroll** — Critically-damped physical spring driven by `FrameAnimation` that adapts stiffness to the gap between consecutive lines (snappy on rapid verses, silky glide on normal lines, gentle drift on long pauses and seeks).
- **4 Distinct Layouts** — Floating (transparent desktop lyrics), Liquid Glass panel, Compact bar (1–2 lines), and Expanded card (artwork, interactive progress bar, transport controls), plus KDE panel single-line mode.
- **Typography & Scripts** — Bundled-free font support with 7 curated style presets, a **custom local `.ttf`/`.otf` `FontLoader` picker** (e.g., user-installed SF Pro without redistributing proprietary fonts), and automatic Devanagari / Gurmukhi / Nastaliq Urdu font probing with `NativeRendering`.
- **Intelligent Music Detection** — Confidence-based local classification separates real songs (including Hindi/Bollywood & YouTube official tracks) from tutorials, podcasts, and ads, with Strict/Balanced/Permissive modes, allowlists/blocklists, player locking, and 1500 ms hysteresis.
- **Zero C++, Zero KWallet (Primary Edition)** — Pure QML/JS + pre-baked cross-arch `.qsb` shader bytecode (~102 KB). Works identically on Fedora, Arch, Kubuntu, Debian, openSUSE, EndeavourOS, NixOS, and immutable OSes (SteamOS, Bazzite, Fedora Kinoite, Aeon).

---

## Target Platform

- **All Linux distributions running KDE Plasma 6.0+** (Wayland primary, X11 supported)
- Standard supported Linux kernels (**6.1+ LTS** and newer)
- AMD, Intel, and NVIDIA GPUs with Qt 6 RHI (OpenGL / Vulkan)

---

## Two Editions

| Feature | **Pure-QML `.plasmoid` (Primary / KDE Store)** | **Optional Native C++ Edition** |
| :--- | :--- | :--- |
| Install | 1-click from KDE Store or `kpackagetool6` | Compile via `./scripts/install.sh` or RPM |
| Works on immutable OSes (SteamOS / Kinoite / Bazzite) | Yes | Limited (requires overlay/packaging) |
| KWallet prompts | **None** | Optional (`KF6::Wallet` with `0600` fallback) |
| Liquid Glass shaders (`.qsb`) | Yes (7 pre-baked cross-arch shaders bundled) | Yes |
| MPRIS2 detection & hysteresis | Yes (`org.kde.plasma.private.mpris` + `Classifier.js`) | Yes (event-driven D-Bus + `SessionSelector`) |
| Providers | LRC.RED (default Phase 0), Better Lyrics, QQ Music, KuGou, LRCLIB, lyrics.ovh | Same + NetEase (YRC) |
| Local sidecar `.lrc` & embedded TagLib tags | No | Yes |
| Persistent cache | `QtQuick.LocalStorage` SQLite (`v3` + stable offsets) | Atomic XDG JSON files |
| Network isolation | Strict HTTPS host allowlist, timeouts, 512 KiB cap | Same + out-of-process `lyricglass-helper` |

---

## Installation

### Install `.plasmoid` (Recommended — All KDE Plasma 6 Distros)

```bash
# Install a downloaded release archive:
kpackagetool6 --type Plasma/Applet --install LyricGlass-v1.0.1.plasmoid

# Upgrade an existing install:
kpackagetool6 --type Plasma/Applet --upgrade LyricGlass-v1.0.1.plasmoid
systemctl --user restart plasma-plasmashell
```

Or build it directly from source (requires only `qt6` shader tools / `qsb`):

```bash
./scripts/build-plasmoid.sh
kpackagetool6 --type Plasma/Applet --install dist/LyricGlass-v1.0.1.plasmoid
```

To verify a release download:

```bash
sha256sum -c SHA256SUMS
```

To remove:

```bash
kpackagetool6 --type Plasma/Applet --remove io.github.SurajHelloWorld.LyricGlass
```

After installing, right-click your KDE Plasma 6 desktop → **Add Widgets…** → search **LyricGlass**.

*(For **KDE Store** submission, upload `dist/LyricGlass-v1.0.1.plasmoid` directly — it includes `metadata.json` at root, `COPYING`, `NOTICE.md`, pure QML/JS, and all 7 pre-baked `.qsb` shaders.)*

### Optional: Build the Native C++ Edition

Only needed for TagLib embedded lyrics, local sidecar `.lrc` files, NetEase YRC, or out-of-process `lyricglass-helper`:

- **Fedora / openSUSE:** `cmake ninja-build gcc-c++ pkgconfig qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel kf6-kwallet-devel extra-cmake-modules taglib-devel`
- **Ubuntu / Debian:** `cmake ninja-build g++ pkg-config qt6-base-dev qt6-declarative-dev qt6-shadertools-dev libtag1-dev` (plus `libkf6wallet-dev` on Plasma 6 releases)
- **Arch Linux:** `cmake ninja gcc pkgconf qt6-base qt6-declarative qt6-shadertools kwallet extra-cmake-modules taglib`

```bash
./scripts/install.sh      # build, test, and install
./scripts/uninstall.sh    # remove cleanly
```

---

## Configuration Tips

- **Custom fonts (e.g., SF Pro Display):** Point **Appearance → Custom font file** to a legitimately obtained local `.ttf` or `.otf`. No proprietary fonts are bundled.
- **Bright wallpapers:** Increase **Appearance → Glass Tint Opacity** slightly (or adjust **Glass Brightness**) and tune **Inactive Opacity** (default `58%`) for crisp legibility.
- **LRC.RED contact email:** LRC.RED works out of the box using LyricGlass's identifying `User-Agent` header. An optional contact email field in **Settings → Lyrics** is sent *only* to `lrc.red` and never logged.
- **Checking sync mode:** Hover over the widget (or view the track subtitle) to see the active provider and sync level (e.g., `LRC.RED · Word`, `Better Lyrics · Line`).

---

## Architecture Overview

| Component | Path | Purpose |
| :--- | :--- | :--- |
| **Pure-QML KDE Store Package** | `plasmoid/` | Primary distro-independent widget (`Matcher.js`, `Classifier.js`, `Parsers.js`, `Providers.js`, `Cache.js`, `GlassSurface.qml`, `LyricRow.qml`, `WordToken.qml`, `WaveLoader.qml`, `HoverControls.qml`, `ResumeWatcher.qml`, 6 Kirigami config pages) |
| **Qt 6 Shaders (GLSL 440 → `.qsb`)** | `plasmoid/contents/ui/shaders/` | `crop`, `kawase_down`, `kawase_up`, `blur_h`, `blur_v`, `liquidglass`, and `word_sweep` |
| **Plasmoid Builder** | `scripts/build-plasmoid.sh` | Bakes cross-arch `.qsb` shaders, packages `dist/LyricGlass-v1.0.0.plasmoid`, generates `dist/SHA256SUMS` |
| **JS Unit Tests** | `tests/test_js_modules.js` | 12 automated tests covering matching, Bollywood multi-artist ranking, classifier, TTML/QRC/eLRC/XXE/RTL, nested `x-bg` stripping, and Phase 0 LRC.RED waterfall |
| **Optional C++ Helper & Plugin** | `src/` | Out-of-process `lyricglass-helper`, TagLib, local `.lrc` sidecars, optional `KF6::Wallet`, artwork palette |
| **Optional C++ Package & RPM** | `package/`, `packaging/lyricglass.spec` | Native Plasma 6 widget frontend & Fedora RPM spec |
| **CI & Release Workflows** | `.github/workflows/` | Automated testing across Ubuntu, Fedora, and Arch Linux + tagged release publishing |

---

## Privacy & Security

- Zero telemetry, analytics, ads, audio uploading, library scanning, microphone access, screen recording, or remote album artwork downloading.
- Pure-QML edition: zero KWallet prompts, zero credentials required, strictly HTTPS requests to an explicit host allowlist (`lrc.red`, `api.betterlyrics.org`, `lyrics.kugou.com`, `lrclib.net`, `api.lyrics.ovh`). Only minimal title, artist, album, and duration metadata are sent.
- Offline-only mode disables all network lookups completely.

---

## Known Limitations

- **Hindi / Punjabi / Urdu script:** LyricGlass displays whatever script the winning provider returns. Because `lrc.red` stores romanized (Hinglish/Latin) text for many Hindi, Punjabi, and Urdu tracks with word timings (while `LRCLIB` often holds Devanagari/Gurmukhi/Urdu line-synced text), LyricGlass currently shows the word-synced text by default.
- **Wayland Liquid Glass:** Pure-QML plasmoids can refract the live desktop wallpaper (inside `plasmashell`), including animated/video wallpapers, but cannot sample arbitrary moving windows behind the widget without a compositor-level KWin effect.
- **MPRIS detection:** Classification depends on the `xesam:*` metadata each player or browser exposes. Detection sensitivity, allowlists/blocklists, player lock, and temporary per-track overrides are included.
- **SELinux:** User-session plasmoids run unconfined with no custom policy required.

---

## Verification

- **Pure-QML JS unit tests (`tests/test_js_modules.js`):** 12/12 passed
- **Qt 6 `QJSEngine` runtime check:** `Matcher.js`, `Parsers.js`, and `Providers.js` verified inside Qt 6
- **QML static checks (`qmllint --bare`):** 0 syntax errors across 13 files
- **CI matrix (`ubuntu-qt6`, `fedora-kde6`, `arch-kde6`, `plasmoid-kde-store`):** All green, including `kpackagetool6` install/remove verification on Arch Plasma 6
- **Live desktop:** Tested on KDE Plasma 6 Wayland with live video wallpaper refraction, SF Pro Display Bold, and LRC.RED

---

## License

Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [`COPYING`](COPYING) and [`NOTICE.md`](NOTICE.md).
