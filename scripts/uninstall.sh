#!/usr/bin/env bash
# Distro-agnostic uninstall script for LyricGlass.
set -euo pipefail

BUILD_DIR="${BUILD_DIR:-build}"
if [ ! -f "${BUILD_DIR}/install_manifest.txt" ]; then
    echo "No ${BUILD_DIR}/install_manifest.txt found. Pass BUILD_DIR=... or remove files manually."
    exit 1
fi

echo "==> Removing files listed in ${BUILD_DIR}/install_manifest.txt"
sudo xargs -r rm -v < "${BUILD_DIR}/install_manifest.txt"
echo "Removed. Run: systemctl --user restart plasma-plasmashell"
