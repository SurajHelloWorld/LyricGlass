Name:           lyricglass
Version:        0.1.0
Release:        1%{?dist}
Summary:        Native KDE Plasma 6 synchronized lyrics widget with Liquid Glass optics

License:        GPL-3.0-or-later
URL:            https://github.com/SurajHelloWorld/LyricGlass
Source0:        %{name}-%{version}.tar.gz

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
players and web browsers, with real SDF Liquid Glass optics, intelligent music
detection, and privacy-focused out-of-process network isolation.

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
%doc README.md NOTICE.md
%{_libexecdir}/lyricglass-helper
%{_libdir}/qt6/qml/io/github/SurajHelloWorld/LyricGlass/
%{_datadir}/plasma/plasmoids/io.github.SurajHelloWorld.LyricGlass/

%changelog
* Sun Dec 27 2026 SurajHelloWorld - 0.1.0-1
- Initial Phase 3 native KDE Plasma 6 widget and isolated lyrics helper
