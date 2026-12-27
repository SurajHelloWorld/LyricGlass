#!/usr/bin/env bash
# Distro-agnostic build & install script for any Linux distro running KDE Plasma 6.
set -euo pipefail

PREFIX="${PREFIX:-/usr}"
BUILD_DIR="${BUILD_DIR:-build}"

echo "==> Configuring LyricGlass (prefix=${PREFIX})"
cmake -B "${BUILD_DIR}" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="${PREFIX}" -DBUILD_TESTING=ON

echo "==> Building"
cmake --build "${BUILD_DIR}"

echo "==> Running unit tests"
ctest --test-dir "${BUILD_DIR}" --output-on-failure

echo "==> Installing (may ask for sudo if installing to ${PREFIX})"
if [ -w "${PREFIX}" ]; then
    cmake --install "${BUILD_DIR}"
else
    sudo cmake --install "${BUILD_DIR}"
fi

cat <<'EOF'

LyricGlass installed!
If plasmashell is already running, reload it to discover the widget:
  systemctl --user restart plasma-plasmashell   # (or log out and back in)

Then right-click your KDE Plasma 6 desktop -> Add Widgets... -> LyricGlass.
EOF
