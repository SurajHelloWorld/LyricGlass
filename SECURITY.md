# Security & Privacy Policy

## Privacy Design
LyricGlass is built to make **only** lyrics requests — nothing else:

- **Zero** telemetry, analytics, advertising, crash reporting, remote configuration, or update checks.
- **Zero** audio uploads, audio fingerprinting, microphone access, screen capture, browser history collection, or library scanning.
- **Zero** remote album artwork, remote font, or remote wallpaper downloads (`file://` / absolute local paths only).
- **Strict HTTPS host allowlist** enforced in `plasmoid/contents/ui/js/Providers.js`:
  - `lrc.red`
  - `api.betterlyrics.org`
  - `music.163.com`
  - `lyrics.kugou.com`
  - `lrclib.net`
  - `api.lyrics.ovh`
- **Minimal metadata sent:** Only `title`, `artist`, `album`, and rounded `duration` for tracks classified as music. Enable **Offline-only mode** to disable all network traffic completely.
- **Input & parser safety:** Rejects XML `<!DOCTYPE` / `<!ENTITY` (XXE/DTD), validates ISRCs and optional contact emails against header injection, enforces `6.5 s` request timeouts, `512 KiB` response caps, and `5,000`-line limits, and renders lyric text with `Text.PlainText`.

## Supported Versions

| Version | Supported |
| :--- | :--- |
| `1.1.x` | Yes |
| `1.0.x` | Security fixes only |
| `< 1.0.0` | No |

## Reporting a Vulnerability
Please **do not** open a public issue for security vulnerabilities.

Instead, report privately via **[GitHub Security Advisories](https://github.com/SurajHelloWorld/LyricGlass/security/advisories/new)** with steps to reproduce and affected version/edition (pure-QML `.plasmoid` or native C++).
