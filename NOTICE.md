# Third-Party Notices & Attribution

LyricGlass is an independent open-source project licensed under the **GNU General Public License v3.0 or later (GPL-3.0-or-later)**.

## Reference & Reused Design Heritage

LyricGlass studies and adapts lyrics retrieval, parsing, recording-matching, and loading-waveform concepts from:

- **[Gapless-Enhanced](https://github.com/SurajHelloWorld/Gapless-Enhanced)** (`GPL-3.0`), by **SurajHelloWorld**
  - Reference files studied: `LYRICS-README.md`, `src/lyrics-network.c`, `src/utils/lrc.vala`, `src/ui/lyrics-panel.vala`, `src/utils/mpris.vala`, `src/provider-settings.inc`, `src/lyrics-network-test.c`.
  - Concepts carried forward: safe DTD-rejecting TTML/QRC parsing, `prefer_word_start` handling for Better Lyrics, NetEase YRC/KLyric & KuGou decoding, strict title/artist/duration recording matching preserving version tags (`Live`, `Remix`, `Acoustic`), and the 7-bar cosine-phase loading waveform.
- **[G4Music / Gapless](https://gitlab.gnome.org/neithern/g4music)** (`GPL-3.0`), by **neithern** — upstream foundation of Gapless-Enhanced.
- **[liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets)** (`GPL-3.0`), by **jaxparrow07** — multi-pass Dual Kawase / Gaussian blur pyramid (`crop.frag`, `kawase_down.frag`, `kawase_up.frag`, `blur_h.frag`, `blur_v.frag`), Snell-on-a-dome superellipse SDF `liquidglass.frag` (originally ported from **[iyinchao/liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio)**), `findRenderableSource` wallpaper capture, redraw burst gating, and `ResumeWatcher.qml`.

## Lyrics Provider Credits

No API keys, personal emails, or proprietary lyrics are bundled in this repository. Users who enable online providers agree to each provider's terms:

- **[lrc.red](https://lrc.red)** — default primary TTML provider (uses LyricGlass's identifying `User-Agent` header; optional user-supplied contact email supported).
- **[Better Lyrics](https://docs.betterlyrics.org/)** — TTML & gateway endpoints.
- **[LRCLIB](https://lrclib.net/)** — open synchronized & plain lyrics database.
- **NetEase Cloud Music**, **KuGou**, and **[lyrics.ovh](https://lyricsovh.docs.apiary.io/)** — optional public endpoints.

## Fonts

No proprietary fonts (e.g., SF Pro) are bundled. Users may select legitimately installed system fonts or freely licensed fonts such as Inter, Manrope, Noto Sans, Noto Sans Devanagari, Noto Sans Gurmukhi, and Noto Nastaliq Urdu.
