Name:           lyricglass
Version:        1.1.3
Release:        1%{?dist}
Summary:        Native KDE Plasma 6 synchronized lyrics widget with Liquid Glass optics

License:        GPL-3.0-or-later
URL:            https://github.com/SurajHelloWorld/LyricGlass
Source0:        https://github.com/SurajHelloWorld/LyricGlass/releases/download/v%{version}/%{name}-%{version}.tar.gz

BuildRequires:  cmake >= 3.22
BuildRequires:  gcc-c++
BuildRequires:  ninja-build
BuildRequires:  qt6-qtbase-devel >= 6.4
BuildRequires:  qt6-qtdeclarative-devel >= 6.4
BuildRequires:  qt6-qtshadertools-devel >= 6.4
BuildRequires:  pkgconfig(taglib)
BuildRequires:  cmake(KF6Wallet)

Requires:       plasma-workspace >= 6.0
Requires:       qt6-qtdeclarative >= 6.4
Requires:       kf6-kwallet

%description
LyricGlass is a standalone, open-source KDE Plasma 6 desktop widget that
displays animated, word-synchronized song lyrics from MPRIS2-compatible music
players and web browsers, with real Liquid Glass optics, intelligent music
detection, and privacy-focused network isolation.

%prep
%autosetup

%build
%cmake -G Ninja -DBUILD_TESTING=ON
%cmake_build

%check
%ctest

%install
%cmake_install

%files
%license COPYING
%doc README.md NOTICE.md CHANGELOG.md
%{_libexecdir}/lyricglass-helper
%{_libdir}/qt6/qml/io/github/surajhelloworld/lyricglass/
%{_datadir}/plasma/plasmoids/io.github.surajhelloworld.lyricglass/

%changelog
* Sat Jan 02 2027 SurajHelloWorld - 1.1.3-1
- Float hover controls as bottom overlay pill in Floating/Liquid Glass layouts
- Default When lyrics unavailable to Show title & artist and keep widget visible when idle until user enables Hide widget when no music is playing
- Add 12s lookup watchdog timer, shorter 4.5s timeouts, anti-rewind jitter damping, stabilized lyric scroll transitions, and 10ms offset steps (+160ms browser default)

* Sat Jan 02 2027 SurajHelloWorld - 1.1.2-1
- Add NetEase Cloud Music (YRC/KLyric/LRC) to pure-QML plasmoid and fix C++ helper search endpoint (/api/search/get)
- Remove dead lead-in lag in word_sweep.frag shader
- Add MPRIS D-Bus RTT/2 compensation and browser-only sync offset

* Sat Jan 02 2027 SurajHelloWorld - 1.1.1-1
- Fix browser MPRIS lyrics delay on Firefox and Chrome (staged metadata enrichment, shorter grace wait, normalized cross-player cache fallback, faster Position settle)

* Tue Dec 29 2026 SurajHelloWorld - 1.1.0-1
- Rename widget ID to io.github.surajhelloworld.lyricglass and .plasmoid archive to lyricglass-1.1.0.plasmoid
- Use full upstream release tarball URL in Source0

* Mon Dec 28 2026 SurajHelloWorld - 1.0.0-1
- First stable release: Dual Kawase / Gaussian Liquid Glass optics, LRC.RED default word-by-word TTML, GPU word_sweep shader, adaptive spring scroll, custom local TTF/OTF FontLoader, and distro-independent .plasmoid package

* Sun Dec 27 2026 SurajHelloWorld - 0.1.0-1
- Initial Phase 3 native KDE Plasma 6 widget and isolated lyrics helper
