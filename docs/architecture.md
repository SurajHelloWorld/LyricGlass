# LyricGlass — Phase 1 Research & Architecture

> **Status:** Phase 1 Complete · Ready for Phase 2 Interactive Visual Prototype Review
> **Identifiers:** `LyricGlass` · package `lyricglass` · widget ID `io.github.surajhelloworld.lyricglass`
> **License:** GPL-3.0-or-later (reusing & adapting suitable algorithms from [Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced) with full GPL-3.0 attribution to SurajHelloWorld and original G4Music author neithern)

---

## 1. Key Findings from Research

### A. Target Platform — All Modern Linux Distros Running KDE Plasma 6

| Component | Verified Scope | Architectural Impact |
| :--- | :--- | :--- |
| **Distributions & Kernels** | **All modern KDE Plasma 6 distros** (Fedora, Arch, Kubuntu, Debian, openSUSE, NixOS, etc.) · standard supported kernels (e.g., **Linux 6.1+ LTS** and newer) — **kernel version is not a Liquid Glass blocker** | Avoid Fedora-only assumptions; package RPM (Fedora/openSUSE), `.plasmoid` + CMake/AUR/DEB-friendly build |
| **Qt / Frameworks** | **Qt 6.6+** (tested through 6.11) · **KDE Frameworks 6.0+** (through 6.30+) · **Plasma 6.0–6.8+** | Use unversioned QML imports, `PlasmoidItem` root (`org.kde.plasma.plasmoid`), `metadata.json` with `"X-Plasma-API-Minimum-Version": "6.0"`, `MultiEffect`, `qsb`-baked `ShaderEffect` |
| **Wayland Blur Protocol** | KWin 6.0–6.6 uses `org_kde_kwin_blur_manager`; KWin 6.7+ **replaced it with `ext_background_effect_manager_v1`** (`ext-background-effect-v1`) | Support both protocols gracefully on Panel popups (`PlasmaQuick.Dialog`) & floating surfaces; no legacy hard dependency |
| **Real Apple-Style Liquid Glass on Desktop** | Client widgets on Wayland cannot read arbitrary live windows behind them — only KWin can. **However**, desktop widgets sit *on the wallpaper*, and a Qt 6 `ShaderEffect` can compute real **SDF squircle bevel normals, Snell's-law rim refraction, chromatic dispersion (RGB fringing), Fresnel specular rim, and interior frost** over the desktop wallpaper texture (when readable) **or** via an optional KWin compositor effect (`liquidglass`) for live window-behind-widget refraction | **Two-tier honest strategy:** (1) Default zero-hack **Qt 6 SDF Liquid Glass `ShaderEffect`** working on *all* Plasma 6 distros without KWin API breakage; (2) Optional companion KWin effect for users wanting live refraction of arbitrary moving windows behind a floating surface |
| **Input Transparency** | Plasma retains widget bounding geometry inside `plasmashell` even when `opacity: 0` | When hidden, disable `visible` / `enabled` on interactive children, stop all timers/animations/frame ticks, and avoid `MouseArea` hover traps; keep discoverable in Plasma Edit Mode via `Plasmoid.containment.editMode` |

### B. Audit of Gapless-Enhanced (`main` @ R14, GPL-3.0)

Inspected `LYRICS-README.md`, `README.md`, `src/utils/lrc.vala`, `src/ui/lyrics-panel.vala`, `src/utils/mpris.vala`, `src/lyrics-network.c`, `src/lyrics-network.h`, `src/provider-settings.inc`, and `src/lyrics-network-test.c`:

| Capability in Gapless-Enhanced | Reuse / Upgrade Plan for LyricGlass |
| :--- | :--- |
| **Providers & exact endpoints:** `lrc.red`, `api.betterlyrics.org` (TTML + `/qq/getLyrics` QRC + `/kugou/getLyrics`), `music.163.com` (YRC/KLyric/LRC), `lyrics.kugou.com`, `lrclib.net`, `api.lyrics.ovh` | Reuse exact verified endpoints & matching rules in a C++20/Qt6 helper process (`lyricglass-helper`). Upgrade from sequential blocking requests to **bounded async concurrency** (QNetworkAccessManager pool, max 4 in-flight, per-ticket cancellation) |
| **Safe XML/TTML & QRC parsing:** rejects `<!DOCTYPE` / `<!ENTITY`, handles bare seconds, `ms`, `s`, clock forms, nested spans, `prefer_word_start` for Better Lyrics | Port to `QXmlStreamReader` with `setEntityExpansionLimit(0)` + strict DTD rejection; extend to optionally preserve `ttm:role="x-bg"` (background vocals), `x-roman`, and `x-translation` |
| **YRC/KLyric & KuGou base64 decoding** | Port exact bounds checks and strict title/artist/duration validation (`≤ 3s` delta, configurable) |
| **Recording-aware matching:** `clean_title` strips `(from ...)`, `(feat. ...)` while preserving `(Live)`, `(Remix)`, `(Acoustic)` | Extend `clean_title` to handle `Official Music Video`, `Official Audio`, `Lyric Video`, `Remastered`, `Explicit/Clean`, `4K`, Bollywood `\| Movie Name` suffixes without stripping recording-variant tags |
| **Internal word format:** `<start_ms,end_ms>text<->` + `Pango.attr_foreground_alpha_new` | Replace with structured typed `LyricLine` / `LyricWord` JSON & QML list model; render **genuine progressive sub-glyph karaoke wipe** using dual-layer clipped / linear-gradient masking that respects HarfBuzz shaping, ligatures, Devanagari, Gurmukhi, and RTL Nastaliq Urdu |
| **Loading animation:** 7-bar cosine-phase waveform | Preserve and refine with adaptive artwork color, smooth eased motion, and 300 ms display delay so cache hits never flash |
| **Credentials:** `0600` plaintext files in `~/.config/g4music/providers/` | Upgrade to **KWallet (`KF6::Wallet`)** as primary store, with clear user notification if KWallet is unavailable or locked |
| **Network isolation:** `fork()` + `socketpair` helper | Replace with standalone executable **`lyricglass-helper`** communicating over length-framed local IPC (`QLocalSocket` / stdin-stdout JSON-RPC with `QProcess`), so helper crashes or provider timeouts can **never** destabilize `plasmashell` |

### C. Provider Availability & Terms Notes

| Provider | Format | Auth / Requirements |
| :--- | :--- | :--- |
| **Local sidecar** (`.lrc`, `.elrc`, `.ttml`) | Word / Line / Plain | None — read from same basename as `file://` URL only (never scans directories) |
| **Embedded tags** | Word / Line / Plain | None — read via TagLib from local `file://` URL when available |
| **LRC.RED** (`lrc.red`) | Word/syllable TTML | Requires user-supplied contact email + app link in `User-Agent`; visible attribution link to `https://lrc.red` |
| **Better Lyrics** (`api.betterlyrics.org`) | Word/syllable TTML | Cache hits keyless; optional user `X-API-Key` header for uncached lookups |
| **QQ Music** (via Better Lyrics) | Word-level QRC | Keyless through gateway; subject to upstream availability |
| **NetEase Cloud Music** (`music.163.com`) | YRC / KLyric / LRC | Keyless public endpoints with `Referer: https://music.163.com/`; strict ≤ 3s duration check |
| **KuGou** (Better Lyrics + direct `lyrics.kugou.com`) | Line-level LRC | Keyless public search/download (base64 UTF-8); per-candidate token never persisted |
| **LRCLIB** (`lrclib.net`) | Line-level LRC / Plain | Keyless; send identifying `User-Agent` to respect updated 2026 rate limiting; honor `429 Retry-After`; consider `/api/v2/search` lightweight probe |
| **lyrics.ovh** (`api.lyrics.ovh`) | Plain text | Keyless fallback; no duration guarantee; never invent timestamps |
| **Genius** | Deferred / Optional | Excluded from default build until an authorized non-scraping lyrics endpoint is confirmed |

---

## 2. System Architecture

```mermaid
flowchart LR
    subgraph Desktop["plasmashell Process (UI — Zero Direct Internet)"]
        QML["QML Frontend<br/>PlasmoidItem + ShaderEffect<br/>+ Progressive Word Sweep"]
        Plugin["liblyricglass_plugin.so<br/>(C++20 / Qt 6 QML Module)"]
        MPRIS["MprisWatcher<br/>Event-driven D-Bus"]
        Detect["MusicClassifier<br/>Confidence Scorer"]
        Hyst["SessionSelector<br/>Hysteresis & Lock"]
        Clock["SyncClock<br/>Monotonic Interpolation"]
        Palette["ArtworkPalette<br/>Local Color Extractor"]
        Cache["LyricsCache<br/>Atomic XDG JSON"]
        Wallet["SecretStore<br/>KF6::Wallet"]

        MPRIS --> Detect --> Hyst --> Clock --> QML
        Hyst --> Palette --> QML
        Hyst --> Cache --> QML
        QML <--> Plugin
    end

    subgraph Helper["Isolated Process: lyricglass-helper"]
        IPC["Bounded JSON-RPC<br/>over stdio / QLocalSocket"]
        Sched["Async Scheduler<br/>Ticket + Cancel + Concurrency≤4"]
        Providers["Modular Provider Plugins<br/>LRC.RED · BetterLyrics · QQ<br/>NetEase · KuGou · LRCLIB · ovh"]
        Parsers["Safe Parsers<br/>TTML · QRC · YRC · eLRC · LRC"]
        IPC --> Sched --> Providers --> Parsers --> IPC
    end

    Plugin <-->|"Length-framed JSON<br/>no file paths, no audio"| IPC
    Wallet -.->|"Key/Contact passed per-lookup<br/>only to matching provider"| IPC
```

### Why This Split?
1. **Crash isolation:** A malformed XML payload, TLS hang, or parser bug inside `lyricglass-helper` restarts cleanly without taking down `plasmashell`.
2. **Strict privacy boundary:** Only `lyricglass-helper` performs HTTPS requests (TLS verified, redirects disabled, proxies ignored by default, strict domain allowlist, 512 KiB response cap, 6.5 s timeout). File paths, audio data, MPRIS URLs, and telemetry never cross IPC.
3. **Zero polling overhead:** `MprisWatcher` subscribes to `org.freedesktop.DBus.NameOwnerChanged` and `org.freedesktop.DBus.Properties.PropertiesChanged` + `Seeked`. Between D-Bus events, `SyncClock` interpolates locally using `QElapsedTimer` (monotonic clock) anchored to the player's last reported position and playback rate. When hidden or paused, the render tick stops completely.

---

## 3. Intelligent Music Detection (Confidence Model)

Each active MPRIS session receives a **score in `[0, 100]`** computed locally before any network request:

- **Player tier baseline:**
  - *Dedicated music players* (`gapless`, `g4music`, `spotify`, `elisa`, `strawberry`, `audacious`, `rhythmbox`, `clementine`, `tauon`, `deadbeef`, `amberol`, `lollypop`, `quodlibet`, `qmmp`): base `+45`
  - *General media players* (`vlc`, `mpv`, `celluloid`, `haruna`, `smplayer`): base `+15` (relies heavily on file extension / tags / audio-only indicators)
  - *Web browsers* (`chrome`, `chromium`, `brave`, `firefox`, `edge`, `vivaldi`, `zen`, `opera`): base `0` (must earn confidence from media-session origin/metadata)
- **Positive signals:**
  - Known music streaming origin in `xesam:url` (when exposed): YouTube Music, Spotify Web, Apple Music, Amazon Music, SoundCloud, JioSaavn, Gaana, Tidal, Deezer (`+45`)
  - Local audio extension (`.flac`, `.mp3`, `.m4a`, `.opus`, `.ogg`, `.wav`, `.ape`, `.wv`, `.alac`, `.aac`) (`+30`)
  - Valid non-empty `xesam:artist` + `xesam:title` (`+15`) + `xesam:album` (`+10`) + `xesam:trackNumber > 0` (`+8`) + valid 12-char ISRC (`+25`)
  - Musical genre tags (`+10`)
  - Official song markers on video titles (`Official Music Video`, `Official Audio`, `Lyric Video`, `Audio`, `VEVO`, `- Topic`) (`+25`)
  - Typical song duration 60s–600s (`+5`; never decisive alone)
- **Negative signals:**
  - Video file extensions (`.mkv`, `.mp4`, `.avi`, `.mov`, `.webm` outside audio-only players) (`-35`)
  - Spoken-word genres (`podcast`, `audiobook`, `news`, `comedy`, `lecture`, `talk`) (`-60`)
  - Title/album/artist negative patterns (`tutorial`, `how to`, `review`, `walkthrough`, `gameplay`, `episode`, `ep.`, `podcast`, `livestream`, `interview`, `keynote`, `trailer`, `unboxing`, `advertisement`, `ad`) (`-45`)
  - Duration `< 35s` (likely ad/notification) (`-50`) or `> 900s` (likely podcast/movie/mix) (`-25` unless dedicated music player or valid ISRC/album)
- **Mode thresholds:**
  - **Strict:** `≥ 75` · **Balanced (default):** `≥ 50` · **Permissive:** `≥ 30` · **Always display:** `≥ 0`
- **Honest limitations:** Browsers on Wayland often omit `xesam:url` or tab origin (e.g., Firefox/Chromium expose only title, artist, album, artUrl, and duration via MediaSession). Therefore, some YouTube music videos without `"Official"`/`artist` structure may score conservatively and stay hidden in Balanced mode — users can adjust sensitivity, use allow/blocklists, or toggle a temporary per-track manual override.

### Multi-Player Selection & Hysteresis
- Candidate ranking sorts by: `(ManualLock ? ∞ : 0) + (Playing ? 1000 : 0) + musicConfidence + (isCurrentPlayer ? 150 : 0) + userPriority`.
- **Switch hysteresis:** A new challenger player must maintain a higher score for **1500 ms** (debounce) before stealing focus from an active Playing music session, preventing ads/notifications/short clips from flickering the lyrics.
- If the active player pauses, it stays selected (dimming, then hiding after `pauseTimeoutSec`, default 10 s) rather than jumping immediately to a background muted tab.

---

## 4. Lyrics Engine & Synchronization Flow

1. **Ticketed request:** Every track change increments `m_generation` and cancels all in-flight helper tasks for older generations. Late responses whose `ticket != m_generation` are dropped unconditionally.
2. **Quality waterfall (never downgrade!):**
   - Tier 4: Local/embedded/cached **word or syllable-synced** (TTML / QRC / YRC / eLRC)
   - Tier 3: Online **word or syllable-synced** (raced across `lrc.red`, `Better Lyrics`, `QQ Music`, `NetEase`)
   - Tier 2: Local/embedded/cached **line-synced** (LRC)
   - Tier 1: Online **line-synced** (`KuGou`, `LRCLIB`)
   - Tier 0: Plain text (`embedded`, `LRCLIB`, `lyrics.ovh`)
   - *Progressive upgrade:* If a cached Tier 2 line-synced match exists, display it immediately while checking Tier 3 online in the background; upgrade smoothly in place without blanking the view.
3. **Sync clock & offsets:**
   - Authoritative anchor: `(anchorPosMs, anchorMonotonicMs, playbackRate)` refreshed on `Playing`/`Paused`/`Seeked`/`RateChanged`/track change/resume-from-sleep.
   - `effectiveMs = anchorPosMs + (nowMonotonic - anchorMonotonic) * playbackRate + globalOffsetMs + trackOffsetMs` (clamped `±10,000 ms`, 50 ms steps).
   - Zero cumulative drift; no fabricated word timestamps when only line-level timing exists.
4. **Word-by-word rendering (QML):**
   - Each line renders a **base dimmed text layer** and a **foreground bright clipped layer** (or `OpacityMask` / `ShaderEffect` gradient wipe) per visual row so HarfBuzz shaping, ligatures, Devanagari conjuncts, Gurmukhi, and RTL Urdu (`dir="rtl"`) remain pixel-perfect during continuous sweep.
   - Long wrapped TTML paragraphs track the active word's `y` offset within the paragraph so scrolling stays smooth without restarting animations on consecutive words in the same visual row.

---

## 5. Planned Repository Layout (for Phase 3+)

```text
LyricGlass/
├── CMakeLists.txt
├── COPYING                         # GPL-3.0
├── NOTICE.md                       # Attribution to Gapless-Enhanced & G4Music
├── README.md
├── package/
│   ├── metadata.json               # Plasma 6.8 JSON metadata
│   └── contents/
│       ├── config/{config.qml,main.xml}
│       └── ui/
│           ├── main.qml            # PlasmoidItem entry point
│           ├── layouts/{Floating,LiquidGlass,Compact,Expanded,Panel}.qml
│           ├── components/{LyricRow,WaveLoader,GlassSurface,HoverControls}.qml
│           ├── shaders/liquidglass.{frag,vert}  # Compiled via qsb
│           └── config/{General,Appearance,Animation,Lyrics,Privacy,Advanced}.qml
├── src/
│   ├── plugin/                     # QML module io.github.surajhelloworld.lyricglass
│   │   ├── MprisWatcher.{h,cpp}
│   │   ├── MusicClassifier.{h,cpp}
│   │   ├── SessionSelector.{h,cpp}
│   │   ├── SyncClock.{h,cpp}
│   │   ├── ArtworkPalette.{h,cpp}
│   │   ├── LyricsCache.{h,cpp}
│   │   ├── SecretStore.{h,cpp}     # KF6::Wallet
│   │   └── HelperClient.{h,cpp}
│   ├── helper/                     # Isolated executable lyricglass-helper
│   │   ├── main.cpp
│   │   ├── ProviderRegistry.{h,cpp}
│   │   ├── providers/{LrcRed,BetterLyrics,NetEase,KuGou,LrcLib,LyricsOvh}.{h,cpp}
│   │   └── parsers/{Ttml,Qrc,Yrc,Lrc,Matcher}.{h,cpp}
│   └── common/LyricsTypes.h
├── tests/                          # QtTest unit + mock MPRIS + mock HTTP tests
└── packaging/lyricglass.spec       # Fedora 45 x86_64 RPM spec
```

---

## 6. Next Step: Phase 2 Interactive Visual Prototype

Before writing any native C++/QML code, the interactive prototype will demonstrate:
- A realistic KDE Plasma 6.8 desktop canvas (selectable dark, light, vibrant, and monochrome wallpapers + Plasma top/bottom panel).
- Draggable and resizable **LyricGlass** widget with all 5 layouts (`Floating Lyrics`, `Liquid Glass`, `Compact`, `Expanded`, `KDE Panel Mode`).
- True layered liquid-glass optical treatment (Fresnel edge highlights, specular sweep, backdrop refraction simulation, adaptive artwork tint, film-grain anti-banding, shadow depth, reduced-effects fallback).
- Smooth progressive sub-glyph word-by-word highlighting across **original demonstration lyrics** — including **English**, **Hindi (Devanagari)**, and **Urdu (RTL Nastaliq)** sample tracks so shaping & RTL sweeps are showcased live!
- Simulated play/pause/seek, pause auto-hide countdown (default 10 s), track switching with smooth crossfade & palette interpolation, 7-bar loading waveform (with 300 ms delay), and an interactive **music vs. non-music detection simulator** (local FLAC, YouTube Music, YouTube tutorial, podcast, ad, multi-player hysteresis).
- Live customization drawer mirroring the planned native KDE Settings sections.
