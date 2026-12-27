# LyricGlass

> **Status: Early Development (Phase 1 & Phase 2)** — Architecture research and interactive WebGL SDF Liquid Glass prototype are complete. Native KDE Plasma 6 C++/QML implementation (Phase 3) has not started yet.

A standalone, open-source **KDE Plasma 6** desktop widget that displays animated, real-time synchronized song lyrics from any MPRIS2-compatible music player or web browser, with genuine **Liquid Glass** optics, intelligent music detection, adaptive artwork-derived colors, and a privacy-first architecture.

LyricGlass is completely independent of [Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced) and does not require any specific music player to be installed.

## Target Platform

- **All modern Linux distributions running KDE Plasma 6** (Fedora, Arch, Kubuntu, Debian, openSUSE, NixOS, etc.)
- Standard supported Linux kernels (**6.1+ LTS** and newer — kernel version is not a blocker for Liquid Glass shaders)
- Wayland (primary) and X11, AMD & Intel integrated/dedicated GPUs, Qt 6.6+, KDE Frameworks 6.0+

## Current Contents

| Path | Description |
| :--- | :--- |
| [`docs/architecture.md`](docs/architecture.md) | Phase 1 research, Gapless-Enhanced audit, KDE Plasma 6 / Wayland blur findings, MPRIS2 classifier, multi-player hysteresis, isolated async helper & caching architecture |
| [`prototype/index.html`](prototype/index.html) | Phase 2 standalone interactive **WebGL GLSL SDF Liquid Glass** visual prototype (not embedded in the final native widget) |
| [`NOTICE.md`](NOTICE.md) | GPL-3.0 licensing and upstream attribution |
| [`COPYING`](COPYING) | GNU General Public License v3.0 |

### Previewing the Phase 2 Prototype

Open `prototype/index.html` directly in any modern WebGL-capable browser (no build step, server, or external CDN required). Drag the glass slab across the crisp wallpaper shapes to inspect real SDF bevel refraction, RGB chromatic dispersion, Fresnel specular highlights, and word-by-word highlighting across English, Hindi (Devanagari), Urdu (RTL), and line-only LRC demos.

## Liquid Glass Approach on KDE Plasma 6

- **Tier 1 (Default — all Plasma 6 distros, zero hacks):** Qt 6 `ShaderEffect` (compiled via `qsb`) implementing an analytical rounded-box SDF bevel, Snell-style UV refraction, chromatic dispersion, Fresnel specular rim, caustic bounce light, and interior frost over the desktop wallpaper texture. Survives Plasma 6.0–6.8+ updates with no KWin API rebuilds and no screen recording.
- **Tier 2 (Optional future companion):** A KWin compositor effect for users who want live refraction of arbitrary moving windows behind a floating surface (requires rebuilding per KWin minor upgrade).
- **Panel Popup:** Uses native compositor blur (`ext-background-effect-v1` on KWin 6.7+ / `org_kde_kwin_blur_manager` on KWin 6.0–6.6).

## Privacy Design

- Zero telemetry, analytics, ads, audio uploading, library scanning, microphone access, or screen recording.
- Online lyrics requests will run exclusively inside an isolated `lyricglass-helper` process over HTTPS with certificate verification, domain allowlists, response caps, and no redirects/proxies.
- Only minimal track metadata (title, artist, album, duration, optional ISRC) is sent to enabled providers; file paths never leave the device.
- Offline-only mode and KWallet credential storage (for optional LRC.RED contact email / Better Lyrics API key) are planned for Phase 3.

## Roadmap

- [x] **Phase 1:** Research & architecture (`docs/architecture.md`)
- [x] **Phase 2:** Interactive WebGL SDF Liquid Glass prototype (`prototype/index.html`)
- [ ] **Phase 3:** Native Plasma 6 C++/QML widget, `lyricglass-helper`, MPRIS2 classifier, parsers & caching
- [ ] **Phase 4:** Automated & real-hardware testing, performance tuning
- [ ] **Phase 5:** Packaging (RPM, `.plasmoid` notes, distro build docs, checksums) & GitHub Releases

## License

Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [`COPYING`](COPYING) and [`NOTICE.md`](NOTICE.md).
