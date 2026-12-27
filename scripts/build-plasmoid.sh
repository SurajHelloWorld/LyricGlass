#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build a distro-independent, KDE Store-ready .plasmoid archive for LyricGlass.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

VERSION="$(python3 -c "import json; print(json.load(open('${ROOT_DIR}/plasmoid/metadata.json'))['KPlugin']['Version'])")"
OUT_FILE="${DIST_DIR}/LyricGlass-v${VERSION}.plasmoid"

# Locate Qt 6 qsb shader compiler across distros
QSB=""
for candidate in qsb qsb-qt6 /usr/lib/qt6/bin/qsb /usr/lib64/qt6/bin/qsb; do
    if command -v "${candidate}" >/dev/null 2>&1; then
        QSB="$(command -v "${candidate}")"
        break
    elif [[ -x "${candidate}" ]]; then
        QSB="${candidate}"
        break
    fi
done

if [[ -z "${QSB}" ]]; then
    echo "ERROR: Qt 6 'qsb' shader tool not found (install qt6-shadertools-dev / qt6-qtshadertools-devel / qt6-shadertools)." >&2
    exit 1
fi

echo "==> Copying pure-QML plasmoid tree..."
cp -a "${ROOT_DIR}/plasmoid/." "${STAGE_DIR}/"

echo "==> Baking cross-arch Qt 6 shaders (.qsb) with ${QSB}..."
"${QSB}" --batchable --glsl "100 es,120,150" --hlsl 50 --msl 12 \
    -o "${STAGE_DIR}/contents/ui/shaders/liquidglass.vert.qsb" \
    "${STAGE_DIR}/contents/ui/shaders/liquidglass.vert"
"${QSB}" --glsl "100 es,120,150" --hlsl 50 --msl 12 \
    -o "${STAGE_DIR}/contents/ui/shaders/liquidglass.frag.qsb" \
    "${STAGE_DIR}/contents/ui/shaders/liquidglass.frag"

# Include license & attribution inside the distributable package
cp "${ROOT_DIR}/COPYING" "${STAGE_DIR}/COPYING"
cp "${ROOT_DIR}/NOTICE.md" "${STAGE_DIR}/NOTICE.md"

mkdir -p "${DIST_DIR}"
rm -f "${OUT_FILE}"

echo "==> Packaging ${OUT_FILE}..."
python3 - "${STAGE_DIR}" "${OUT_FILE}" <<'PY'
import os, sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk(src):
        dirs.sort()
        for f in sorted(files):
            full = os.path.join(root, f)
            rel = os.path.relpath(full, src)
            zf.write(full, rel)
PY

(cd "${DIST_DIR}" && sha256sum "$(basename "${OUT_FILE}")" > SHA256SUMS)

echo "==> Done!"
ls -lh "${OUT_FILE}" "${DIST_DIR}/SHA256SUMS"
cat "${DIST_DIR}/SHA256SUMS"
