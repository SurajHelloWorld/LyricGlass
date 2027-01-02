<div align="center">

<img src="assets/banner.svg" alt="LyricGlass — Liquid Glass synchronized lyrics for KDE Plasma 6" width="100%"/>

<br/>

# LyricGlass

**Word-by-word synchronized lyrics with genuine Liquid Glass refraction, spring-scroll physics, and zero-telemetry MPRIS2 music detection — built natively for KDE Plasma 6.**

<br/>

[![Release](https://img.shields.io/github/v/release/SurajHelloWorld/LyricGlass?style=flat-square&color=38bdf8&label=release)](https://github.com/SurajHelloWorld/LyricGlass/releases/latest)
[![CI Build & Test](https://github.com/SurajHelloWorld/LyricGlass/actions/workflows/ci.yml/badge.svg)](https://github.com/SurajHelloWorld/LyricGlass/actions/workflows/ci.yml)
[![KDE Plasma](https://img.shields.io/badge/KDE%20Plasma-6.0%2B-1d99f3?style=flat-square)](https://kde.org/plasma-desktop/)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-2dd4bf?style=flat-square)](COPYING)
[![Package Size](https://img.shields.io/badge/plasmoid-~101%20KiB-c084fc?style=flat-square)](https://github.com/SurajHelloWorld/LyricGlass/releases/latest)
[![Zero Telemetry](https://img.shields.io/badge/privacy-zero%20telemetry-10b981?style=flat-square)](SECURITY.md)

<br/>

[Preview](#-preview) ·
[Features](#-features) ·
[Quick Install](#-quick-install) ·
[Providers](#-lyrics-providers) ·
[Players](#-compatible-players) ·
[Privacy](#-privacy--security) ·
[Limitations](#-honest-limitations) ·
[Architecture](#-architecture) ·
[Contributing](#-contributing)

</div>

---

LyricGlass is a standalone, open-source **KDE Plasma 6** desktop widget that quietly disappears when nothing is playing — and gracefully reveals animated, **duration-aware word-by-word lyrics** the moment a real song begins on any MPRIS2-compatible player or web browser.

It works out of the box with no background daemon, no KWallet prompts, and no C++ compilation on **every modern KDE Plasma 6 Linux distribution** (including immutable OSes like SteamOS, Bazzite, Fedora Kinoite, and Aeon).

---

## 🖼 Preview

<div align="center">

<a href="assets/demo/lyricglass-demo.mp4">
  <img src="assets/demo/lyricglass-demo.gif" alt="LyricGlass live demo showing word-by-word sweep, spring scrolling, and video-wallpaper refraction" width="300"/>
</a>
<br/>
<sub><strong>Live Demo</strong> — word-by-word sweep, spring scroll &amp; video-wallpaper refraction · <a href="assets/demo/lyricglass-demo.mp4">Watch full 60 fps MP4</a></sub>

<br/><br/>

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <img src="assets/screenshots/liquid-glass-dark.jpg" alt="LyricGlass liquid glass panel on a dark floral wallpaper with word-by-word lyrics and Korean Hangul" width="245"/>
      <br/>
      <sub><strong>Liquid Glass · Dark</strong><br/>Edge refraction &amp; Hangul fallback</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <img src="assets/screenshots/word-sweep-refraction.jpg" alt="LyricGlass progressive mid-word shader sweep with rainbow chromatic edge dispersion" width="245"/>
      <br/>
      <sub><strong>Word-by-Word Sweep</strong><br/>Mid-glyph GPU gradient fill</sub>
    </td>
    <td width="33%" align="center" valign="top">
      <img src="assets/screenshots/devanagari-word-sync.jpg" alt="LyricGlass Devanagari Hindi word-by-word synchronized lyrics from LRC.RED" width="245"/>
      <br/>
      <sub><strong>Multilingual Sync</strong><br/>Devanagari word timing via LRC.RED</sub>
    </td>
  </tr>
</table>

<sub>Captured live on KDE Plasma 6 (Wayland) · Pure-QML <code>.plasmoid</code> · <code>LRC.RED</code> word-by-word timing</sub>

</div>

---

## ✨ Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🧊 Genuine Liquid Glass Optics</h3>
      Multi-pass <strong>Dual Kawase (1–6 levels)</strong> and <strong>Full-Res Gaussian</strong> blur pyramid paired with <strong>Snell-on-a-dome</strong> superellipse refraction, chromatic edge dispersion, corner specular highlights, and brightness/saturation/contrast controls. Automatically switches to live refraction for animated &amp; video wallpapers.
    </td>
    <td width="50%" valign="top">
      <h3>🎤 Duration-Aware Word-by-Word Sync</h3>
      Custom pre-baked <code>word_sweep.frag.qsb</code> shader renders smooth gradient sweeps across every word — including sub-word syllable spans, <strong>sustain-scaled float &amp; micro-swell</strong> (up to 1.45× on held notes and line endings), leading-edge sheen, and subtle halo bloom.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🌊 Adaptive Spring Scrolling</h3>
      A critically-damped physical spring driven by <code>FrameAnimation</code> adapts stiffness and damping to the gap between consecutive lines — snappy on rapid-fire verses, silky glide on normal lines, slow cinematic drift on long pauses and seeks.
    </td>
    <td width="50%" valign="top">
      <h3>👻 Smart Music Detection &amp; Auto-Hide</h3>
      Local confidence-based MPRIS2 classifier distinguishes real songs (including YouTube music videos &amp; Bollywood soundtracks) from tutorials, podcasts, and ads. Completely transparent when idle, auto-dims and hides on pause, supports player locking &amp; 1500 ms hysteresis.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🪟 4 Distinct Layouts + Panel Mode</h3>
      <strong>Floating</strong> (pure wallpaper typography), <strong>Liquid Glass</strong> (refractive panel + optional artwork), <strong>Compact</strong> (sleek 1–2 line bar), <strong>Expanded</strong> (artwork, interactive seek bar, controls), plus single-line <strong>KDE panel mode</strong>.
    </td>
    <td width="50%" valign="top">
      <h3>🌏 Multilingual Typography</h3>
      7 curated font presets plus a <strong>local <code>.ttf</code>/<code>.otf</code> <code>FontLoader</code> picker</strong> (use SF Pro locally without redistributing proprietary fonts). Auto-probes Devanagari, Gurmukhi, and Nastaliq Urdu fonts with HarfBuzz-safe <code>NativeRendering</code> and RTL shader sweep support.
    </td>
  </tr>
</table>

---

## 📦 Quick Install

### Recommended: Pure-QML `.plasmoid` (All KDE Plasma 6 Distros)

Download the latest release from **[GitHub Releases](https://github.com/SurajHelloWorld/LyricGlass/releases/latest)** (`~101 KiB`, zero compiling, zero KWallet):

```bash
# Optional: verify checksum
sha256sum -c SHA256SUMS --ignore-missing

# Fresh install
kpackagetool6 --type Plasma/Applet --install lyricglass-1.1.2.plasmoid

# Upgrade an existing 1.1.x install
kpackagetool6 --type Plasma/Applet --upgrade lyricglass-1.1.2.plasmoid
systemctl --user restart plasma-plasmashell
```

> **Note for `1.0.x` users:** `v1.1.0` renamed the widget ID to lowercase (`io.github.surajhelloworld.lyricglass`). Remove the old widget once with `kpackagetool6 --type Plasma/Applet --remove io.github.SurajHelloWorld.LyricGlass`, install `lyricglass-1.1.2.plasmoid`, and re-add **LyricGlass** to your desktop.

Then right-click your desktop → **Add Widgets…** → search **LyricGlass** → drag it onto your desktop or panel.

<details>
<summary><strong>Build <code>.plasmoid</code> from source</strong> (requires only Qt 6 <code>qsb</code> shader tools)</summary>

```bash
git clone https://github.com/SurajHelloWorld/LyricGlass.git
cd LyricGlass
./scripts/build-plasmoid.sh
kpackagetool6 --type Plasma/Applet --install dist/lyricglass-1.1.2.plasmoid
```

</details>

<details>
<summary><strong>Uninstall</strong></summary>

```bash
kpackagetool6 --type Plasma/Applet --remove io.github.surajhelloworld.lyricglass
```

</details>

<details>
<summary><strong>Optional: Native C++ Edition</strong> (TagLib embedded lyrics, local <code>.lrc</code> sidecars, NetEase YRC, out-of-process helper)</summary>

- **Fedora / openSUSE:** `cmake ninja-build gcc-c++ pkgconfig qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel kf6-kwallet-devel extra-cmake-modules taglib-devel`
- **Ubuntu / Debian:** `cmake ninja-build g++ pkg-config qt6-base-dev qt6-declarative-dev qt6-shadertools-dev libtag1-dev` (plus `libkf6wallet-dev` on Plasma 6 releases)
- **Arch Linux:** `cmake ninja gcc pkgconf qt6-base qt6-declarative qt6-shadertools kwallet extra-cmake-modules taglib`

```bash
./scripts/install.sh      # build, test, and install
./scripts/uninstall.sh    # remove cleanly
```

</details>

---

## ⚖️ Two Editions

| Feature | **Pure-QML `.plasmoid` (Primary)** | **Optional Native C++ Edition** |
| :--- | :---: | :---: |
| 1-click install on any Plasma 6 distro | ✅ | Requires build / RPM |
| Works on immutable OSes (SteamOS / Bazzite / Kinoite) | ✅ | Limited |
| KWallet prompts | **None** | Optional (`KF6::Wallet` + `0600` fallback) |
| Liquid Glass + `word_sweep` shaders (7 pre-baked `.qsb`) | ✅ | ✅ |
| LRC.RED default word-by-word + 6 fallbacks (incl. NetEase YRC) | ✅ | ✅ |
| Local sidecar `.lrc` & embedded TagLib lyrics | — | ✅ |
| Persistent cache | SQLite (`QtQuick.LocalStorage`, `v3`) | Atomic XDG JSON |
| Out-of-process network helper (`lyricglass-helper`) | — | ✅ |

---

## 🎼 Lyrics Providers

LyricGlass prioritizes **recording accuracy and word-level timing** using a strict 3-phase waterfall:

| Phase | Provider | Preferred Format | Host Allowlist | Notes |
| :---: | :--- | :--- | :--- | :--- |
| **0** | **[LRC.RED](https://lrc.red)** | Word / syllable TTML | `lrc.red` | Default primary — tries up to 3 ranked ISRCs so word-timed official soundtracks beat line-only compilations. Uses LyricGlass's identifying `User-Agent`; optional contact email supported. |
| **1** | **[Better Lyrics](https://docs.betterlyrics.org/)** | Word / line TTML | `api.betterlyrics.org` | Fast keyless fallback when `lrc.red` misses or lacks word timing. |
| **1** | **QQ Music** *(via Better Lyrics)* | Word-level QRC | `api.betterlyrics.org` | Great coverage for Asian & pop catalogs. |
| **1** | **NetEase Cloud Music** | Word YRC / KLyric / LRC | `music.163.com` | Keyless plaintext search + YRC/KLyric/LRC fallback with multi-artist matching. |
| **2** | **KuGou** | Synced LRC | `api.betterlyrics.org`, `lyrics.kugou.com` | Gateway + direct UTF-8 base64 fallback. |
| **2** | **[LRCLIB](https://lrclib.net/)** | Synced LRC / Plain | `lrclib.net` | Exact + cleaned + free-text recovery searches. |
| **2** | **[lyrics.ovh](https://lyricsovh.docs.apiary.io/)** | Plain text | `api.lyrics.ovh` | Last-resort plain fallback. |

- Strict recording-variant matching prevents mixing up **Live / Remix / Acoustic / Slowed / Lo-Fi** versions.
- Composer-first **multi-artist Bollywood credits** (e.g., `Pritam, Arijit Singh, Amitabh Bhattacharya`) and `(From "...")` soundtracks are handled natively.
- Cached line-only lyrics silently upgrade to word-by-word when available, while preserving per-track sync offsets (`-10 s` to `+10 s`, 50 ms steps).
- Click any lyric line to seek when supported by the player.

---

## 🎧 Compatible Players

Works automatically with any **MPRIS2-compatible** player on the session D-Bus — no plugins or player modifications needed:

- **Dedicated music players:** Spotify, Strawberry, Elisa, Audacious, Rhythmbox, Clementine, Tauon Music Box, DeaDBeeF (MPRIS), VLC, MPV (MPRIS), and other MPRIS2 players
- **Web browsers** *(via `MediaSession` metadata)*: Chrome, Chromium, Brave, Firefox, Edge, Vivaldi — for YouTube Music, Spotify Web, Apple Music Web, SoundCloud, Tidal, Deezer, JioSaavn, Gaana, and official music videos on YouTube.

---

## ⚙️ Configuration Tips

- **Custom local fonts (e.g., SF Pro Display):** Set **Appearance → Custom font file** to a legitimately obtained local `.ttf` or `.otf`. No proprietary fonts are bundled.
- **Bright wallpapers:** Raise **Appearance → Glass Tint Opacity** slightly (or nudge **Glass Brightness**) and tune **Inactive Opacity** (default `58%`) for crisp legibility.
- **Check active source & sync level:** The track subtitle and hover tooltip always display the active provider and sync mode (e.g., `LRC.RED · Word` or `LRCLIB · Line`) — kept un-elided even next to long artist lists.
- **Keyboard-free tuning:** Hover the widget for play/pause, skip, refresh, and per-track offset nudge controls; right-click for lock-to-player, temporary hide, and manual track override.

---

## 🔒 Privacy & Security

LyricGlass makes **only** lyrics requests — nothing else.

- **Zero** telemetry, analytics, ads, crash reports, update checks, audio uploads, microphone access, screen recording, library scans, or remote artwork/font/wallpaper downloads.
- **Strict HTTPS host allowlist** (`lrc.red`, `api.betterlyrics.org`, `music.163.com`, `lyrics.kugou.com`, `lrclib.net`, `api.lyrics.ovh`), `6.5 s` request timeouts, `512 KiB` response caps, and `5,000`-line limits.
- Rejects XML `<!DOCTYPE` / `<!ENTITY` (DTD/XXE), validates ISRCs and optional contact emails, and renders lyrics strictly with `Text.PlainText`.
- **Offline-only mode** disables all network requests completely.
- Full details and private vulnerability reporting: **[SECURITY.md](SECURITY.md)**.

---

## 🧭 Honest Limitations

- **Wayland refraction scope:** Pure-QML plasmoids refract the live desktop **wallpaper** (including animated/video wallpapers) because both run inside `plasmashell`. Bending arbitrary overlapping *windows* behind a floating widget or app requires a compositor-level effect (e.g., a native C++ KWin effect), since Wayland intentionally isolates window pixels from other apps.
- **Hindi / Punjabi / Urdu script:** LyricGlass renders whatever script the winning provider returns. Because `lrc.red` stores romanized (Hinglish/Latin) text for many Indian tracks with word timings (while `LRCLIB` often holds native Devanagari/Gurmukhi/Urdu line-synced lyrics), word-synced text is chosen by default.
- **Browser metadata variance:** MPRIS detection accuracy depends on what `xesam:*` fields each browser/site exposes. Adjustable Strict / Balanced / Permissive modes, allowlists/blocklists, and a per-track manual override are built in.

---

## 🏗 Architecture

```text
LyricGlass/
├── plasmoid/                 # Primary pure-QML KDE Store widget (~101 KiB packaged)
│   ├── metadata.json         # Plasma 6.0+ applet metadata
│   └── contents/
│       ├── config/           # KConfig schema (main.xml) & tabs
│       └── ui/
│           ├── main.qml      # MPRIS2 watcher, sync clock, adaptive spring scroll, layouts
│           ├── components/   # GlassSurface, LyricRow, WordToken, WaveLoader, HoverControls, ResumeWatcher
│           ├── config/       # 6 Kirigami settings pages
│           ├── js/           # Matcher, Classifier, Parsers, Providers, Cache (SQLite)
│           └── shaders/      # 7 GLSL 440 shaders → baked to cross-arch .qsb bytecode
├── scripts/build-plasmoid.sh # Compiles .qsb shaders & builds .plasmoid + SHA256SUMS
├── tests/test_js_modules.js  # Automated unit & regression tests (12/12 passing)
├── src/, package/, packaging/# Optional native C++ edition & Fedora RPM spec
├── docs/architecture.md      # Deep-dive architecture notes
└── .github/workflows/        # CI matrix (Ubuntu, Fedora, Arch) & tagged release automation
```

**Supported Platform:** Any Linux distro running **KDE Plasma 6.0+** (Wayland primary, X11 supported), Linux **6.1+ LTS** and newer, AMD / Intel / NVIDIA GPUs via Qt 6 RHI.

---

## 🤝 Contributing

Contributions are welcome! See **[CONTRIBUTING.md](CONTRIBUTING.md)** for local dev commands, Qt 6 `QJSEngine` / `ShaderEffectSource` conventions, and PR guidelines.

- Found a bug? **[Open a bug report](https://github.com/SurajHelloWorld/LyricGlass/issues/new?template=bug_report.yml)**
- Have an idea? **[Request a feature](https://github.com/SurajHelloWorld/LyricGlass/issues/new?template=feature_request.yml)**
- See what changed: **[CHANGELOG.md](CHANGELOG.md)**

---

## 📜 Credits & License

Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See **[COPYING](COPYING)** and **[NOTICE.md](NOTICE.md)** for full license text and third-party attributions.

<div align="center">
  <sub>Made for KDE Plasma 6 · Zero telemetry · Built with Qt 6, QML, and GLSL</sub>
</div>
