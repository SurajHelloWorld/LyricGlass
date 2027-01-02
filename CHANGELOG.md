# Changelog

All notable changes to **LyricGlass** are documented in this file.

## [1.1.3] — 2027-01-02

### Improved
- **Floating hover controls pill:** In **Floating** and **Liquid Glass** modes, transport/offset controls now float as a rounded overlay pill at the bottom edge instead of reserving permanent blank layout height — lyrics flow smoothly all the way to the bottom border.
- **First-time user defaults:** `hideBehaviorNoLyrics` now defaults to **Show title & artist** (showing a subtle `Lyrics not available` or `♪ Instrumental` message when missing), and the widget stays visibly discoverable (`♪ LyricGlass` / `No music playing`) until **Hide widget when no music is playing** is enabled in **Settings → General**.
- **Finer sync offset control:** Both **Global offset** and **Browser offset** now use **`10 ms` steps** (`Browser offset` defaults to **`+160 ms`** for Firefox/Chrome while native players stay at `0 ms`).

### Fixed
- **Stuck loading waveform:** Added a hard **`12 s` `lookupWatchdogTimer`** that cancels stalled Qt 6 XHR requests and cleanly exits to the fallback state, properly completes lookups when `artist` remains missing, and lowered per-provider timeouts from `6500 ms` → `4500 ms`.
- **Lyric scrolling flickers & glitches:** Matched `wrappedRows` wrap width to `plainText` margins (`width - 20`), stabilized `implicitHeight` across active/inactive transitions, enabled `layer.smooth: true` with `autoPaddingEnabled: false` on distant-row blur, fixed stale pre-step `disp` convergence in `scrollSpring`, and added a `< 1.0 px` reflow guard.
- **Choppy word-sweep jitter:** Ignored tiny backward MPRIS jitter (`-90 ms < delta < 0`) during playback and softened larger negative blends (`0.22`) so active word sweeps never visibly rewind.

## [1.1.2] — 2027-01-02

### Added
- **NetEase Cloud Music in pure-QML `.plasmoid`:** Ported `parseYrc` and `parseNetEaseJson` (`YRC` → `KLyric` → `LRC`) to `Parsers.js`, added `music.163.com` to the strict HTTPS allowlist, enabled `netease` in Phase 1 fallback with multi-artist matching, and migrated legacy default provider lists seamlessly.
- **Browser-only sync offset (`browserOffsetMs`):** Added **Settings → Lyrics → Browser offset (ms)** (`-2000` to `+2000 ms`, `50 ms` steps, default `0`) applying strictly to web browsers (Firefox, Chrome, Brave, Edge, etc.) so native music players stay unaffected.

### Fixed
- **Word-sweep shader dead lead-in lag:** Updated `word_sweep.frag` travel range from `[-fw, 1+fw]` to `[-fw/2, 1+fw/2]` so the first glyph starts illuminating right at `wBegin` with zero pre-lighting and zero wasted ~15–25% ramp-in delay.
- **MPRIS D-Bus round-trip latency compensation:** Added `requestPositionUpdate()` to measure async `Position` reply RTT and compensate by `min(120 ms, RTT/2)` while leaving fast native players untouched.
- **Native C++ helper NetEase search:** Switched `ProviderEngine.cpp` from `/api/search/get/web` (encrypted response) to plaintext `/api/search/get` and joined all artist names for multi-artist matching.

## [1.1.1] — 2027-01-02

### Fixed
- **Browser MPRIS lyrics delay (Firefox & Chrome):** Eliminated the 1.2 s stall on tracks that initially emit `durationSec = 0` (`delayedMetaTimer` now waits `250 ms` for missing duration or `450 ms` for missing artist, and re-evaluates immediately as soon as either arrives).
- **Staged browser metadata thrashing:** Added `Matcher.isSameTrackEnrichment()` so incremental `title` → `artist` → `length` → `album` updates keep active lyrics, `positionMs`, and in-flight requests intact instead of clearing and restarting.
- **Cross-player cache hits:** Added a duration-safe `norm_index` fallback in `Cache.js` (`cleanTitle` + `primaryArtist` + `recordingVariant`, `±5 s` tolerance, positive entries only) so Firefox and Chrome immediately reuse cached lyrics and offsets from native players.
- **Faster browser `Position` settle:** Queries `updatePosition()` before snapping on track change and adds a second `550 ms` settle poll (`postChangeSettleTimer`, active only while playing).

### Documentation
- Added a live demo GIF (linked to the full `60 fps` silent MP4) and a 3-column screenshot gallery to `README.md`.

## [1.1.0] — 2026-12-29

### Changed (Breaking for Existing Installs)
- **Lowercase KDE Widget ID:** Renamed `io.github.SurajHelloWorld.LyricGlass` → **`io.github.surajhelloworld.lyricglass`** across metadata, CMake/QML plugin, RPM spec, CI, and docs to follow standard reverse-DNS conventions before KDE Store / COPR publication.
  - *Upgrading from `1.0.x`:* Remove the old widget (`kpackagetool6 --type Plasma/Applet --remove io.github.SurajHelloWorld.LyricGlass`), install `lyricglass-1.1.0.plasmoid`, and re-add **LyricGlass** to your desktop once.
- **Lowercase `.plasmoid` filename:** `LyricGlass-v<ver>.plasmoid` → **`lyricglass-<ver>.plasmoid`** (matches `lyricglass-<ver>.tar.gz`).
- **RPM spec:** Kept package name `lyricglass` and updated `Source0` to the full HTTPS GitHub release tarball URL.

## [1.0.1] — 2026-12-28

### Fixed
- **Word-by-word shader sweep not visible on Qt 6:** `ShaderEffectSource` in `WordToken.qml` used `visible: false`, which caused Qt 6 to skip `updatePaintNode()` and leave `wordTex` blank while `baseGlyph` remained drawn solid white. Switched to the proven `opacity: 0` + `anchors.fill: baseGlyph` + `hideSource` + `scheduleUpdate()` pattern matching `GlassSurface.qml`.
- **Stronger active-line word contrast:** Set active-line unsung word alpha to `0.36` (inactive lines keep their clean `58% / 39% / 26%` full-alpha ramp).
- **Wrapper-safe word check:** Replaced `Array.isArray(lineData.words)` in `LyricRow.qml` with a Qt 6 sequence-safe length check.
- **Always-visible sync badge:** Kept `· LRC.RED · Word` in its own un-elided label so long artist lists never hide it.

## [1.0.0] — 2026-12-28

First stable release of **LyricGlass** (`io.github.SurajHelloWorld.LyricGlass`), a standalone KDE Plasma 6 synchronized lyrics widget with genuine Liquid Glass optics and word-by-word lyrics.

### Highlights
- **Pure-QML KDE Store `.plasmoid` (Primary Edition):** Zero C++, zero KWallet prompts, distro-independent across KDE Plasma 6.0+ (including SteamOS, Bazzite, Fedora Kinoite, Aeon), packaged with 7 pre-baked cross-arch `.qsb` shaders.
- **Liquid Glass Pipeline:** Multi-pass Dual Kawase (1–6 levels) and Full-Res Gaussian blur with Snell-on-a-dome superellipse refraction, chromatic edge dispersion, specular highlights, brightness/saturation/contrast sliders, wake recovery (`ResumeWatcher.qml`), and auto-enabled real-time refraction for video/animated wallpaper plugins.
- **Word-by-Word Lyrics by Default:** `LRC.RED` enabled out of the box in Phase 0 using LyricGlass's identifying `User-Agent` (no account or email required; optional contact email supported), ranking up to 3 ISRCs so word-timed official soundtracks beat line-only compilation re-uploads. Graceful fallback to Better Lyrics (TTML), QQ Music (QRC), KuGou, LRCLIB, and lyrics.ovh.
- **GPU Gradient Word-Sweep Shader:** Pre-baked `word_sweep.frag.qsb` renders smoothstep progressive highlighting for LTR (English, Hindi, Punjabi) and RTL (Urdu) scripts without breaking HarfBuzz shaping, with strict ascending `smoothstep` bounds for AMD/Intel/Mesa compatibility.
- **Apple Music–Inspired Motion & Legibility:** Adaptive interval-aware critically-damped physical spring scrolling driven by `FrameAnimation`, ease-out word float, asymmetric emphasis curve, subtle halo bloom, distance depth-of-field blur, and a clean single-layer inactive opacity ramp (fixing double-multiplied alpha).
- **4 Distinct Layouts & Panel Mode:** Floating, Liquid Glass, Compact bar (1–2 lines), Expanded card (bounded rounded artwork, interactive progress bar, transport controls), and single-line KDE panel mode.
- **Typography & Localization:** 7 style presets, local `.ttf`/`.otf` `FontLoader` picker (no proprietary fonts bundled), NFC normalization, and automatic Devanagari / Gurmukhi / Nastaliq Urdu font probing with `NativeRendering`.
- **Smart Matching & Sync:** Bollywood multi-artist credit matching, strict recording-variant guards (`Live`/`Remix`/`Acoustic`/`Slowed`), depth-tracking TTML scanner skipping nested `x-bg` spans cleanly, `v3` SQLite cache preserving user sync offsets, silent background upgrade from cached line-only to word-synced lyrics, and 2.5 s drift damping.
- **Release Infrastructure:** Automated GitHub Actions CI across Ubuntu, Fedora, and Arch Linux, plus automated tagged release workflow (`.github/workflows/release.yml`).
- **Optional Native C++ Edition:** Includes out-of-process `lyricglass-helper`, TagLib embedded lyrics, local `.lrc` sidecars, NetEase YRC, optional `KF6::Wallet`, and Fedora RPM spec (`packaging/lyricglass.spec`).
