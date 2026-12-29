# Contributing to LyricGlass

Thank you for helping improve **LyricGlass**! Contributions — bug reports, lyric matching edge cases, translations, shader polish, and packaging improvements — are welcome.

## Development Workflow

### Primary Edition (Pure-QML `.plasmoid`)
The KDE Store pure-QML widget lives in `plasmoid/` and requires **no C++ compilation** — only Node.js (for unit tests) and Qt 6's `qsb` shader compiler.

```bash
# 1. Run JS unit tests (Matcher, Classifier, Parsers, Providers)
node tests/test_js_modules.js

# 2. Check QML syntax across all widget & config files
qmllint --bare \
  plasmoid/contents/config/config.qml \
  plasmoid/contents/ui/main.qml \
  plasmoid/contents/ui/components/*.qml \
  plasmoid/contents/ui/config/*.qml

# 3. Build the .plasmoid archive & SHA256SUMS
./scripts/build-plasmoid.sh

# 4. Install/upgrade locally on KDE Plasma 6
kpackagetool6 --type Plasma/Applet --upgrade dist/LyricGlass-*.plasmoid
systemctl --user restart plasma-plasmashell
```

### Optional Native C++ Edition
```bash
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON
cmake --build build
QT_QPA_PLATFORM=offscreen ctest --test-dir build --output-on-failure
```

## Important Rules
- **Qt 6 `QJSEngine` compatibility:** Do not use ES2018 Unicode property regexes (`\p{L}`, `\p{N}`, `\p{M}`) in `plasmoid/contents/ui/js/` — Qt 6's JS engine fails them silently.
- **`ShaderEffectSource` visibility:** Always use `opacity: 0` (never `visible: false`) on `ShaderEffectSource` nodes so Qt 6 executes `updatePaintNode()`.
- **GLSL portability:** Keep `smoothstep(edge0, edge1, x)` bounds strictly ascending (`edge0 < edge1`) for AMD/Intel/Mesa/HLSL compatibility.
- **Privacy first:** Do not add telemetry, analytics, remote artwork downloads, update checks, or expand `ALLOWED_HOSTS` without strong justification and documentation.
- **No proprietary or private assets:** Never commit proprietary fonts (e.g., SF Pro), personal email addresses, API keys, copyrighted full lyrics, or copyrighted album posters.
- **Licensing:** All contributions are licensed under **GPL-3.0-or-later**. Preserve attributions in [`NOTICE.md`](NOTICE.md).
- **Keep edits focused:** Avoid mixing unrelated refactors with bug fixes, and add regression tests in `tests/test_js_modules.js` whenever fixing matching or parsing bugs.
