#!/usr/bin/env bash
set -euo pipefail

# scripts/package.sh: Reproducible multi-target release packager for Crux
# Packages verified Linux binaries (x86_64, aarch64, riscv64), portable C99 sources
# (for macOS, Windows, FreeBSD, OpenBSD, etc.), CycloneDX 1.5 SBOM, and SHA256/BLAKE3 sums.

VERSION="${1:-0.1.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CRUX_BIN="${CRUX_BIN:-${ROOT}/bin/crux}"
TOOLS_BIN="${TOOLS_BIN:-${ROOT}/bin/crux-tools}"
BOOT_BIN="${BOOT_BIN:-${ROOT}/bin/crux-boot}"
DIST="${DIST_DIR:-${ROOT}/dist/v${VERSION}}"

if [ ! -x "${CRUX_BIN}" ]; then
  echo "error: Stage-1 compiler binary not found at ${CRUX_BIN}; set CRUX_BIN=/path/to/crux" >&2
  exit 1
fi

rm -rf "${DIST}"
mkdir -p "${DIST}"

echo "Packaging Crux v${VERSION} into ${DIST}..."
cp "${CRUX_BIN}" "${DIST}/crux-linux-x86_64"
chmod 0755 "${DIST}/crux-linux-x86_64"

if [ -x "${TOOLS_BIN}" ]; then
  cp "${TOOLS_BIN}" "${DIST}/crux-tools-linux-x86_64"
  chmod 0755 "${DIST}/crux-tools-linux-x86_64"
fi

# Verify self-check, W128 ELF64, and UEIA v1 seal on host binary
"${DIST}/crux-linux-x86_64" selfcheck
"${DIST}/crux-linux-x86_64" verify "${DIST}/crux-linux-x86_64"
"${DIST}/crux-linux-x86_64" eia-check "${DIST}/crux-linux-x86_64"

# Cross-compile native Linux ARM64 & RISC-V 64 toolchains + portable C99 sources
(
  cd "${ROOT}"
  "${DIST}/crux-linux-x86_64" build --release --target=aarch64-linux-none -o "${DIST}/crux-linux-aarch64" compiler/main.rx
  "${DIST}/crux-linux-x86_64" build --release --target=aarch64-linux-none -o "${DIST}/crux-tools-linux-aarch64" tools/main.rx
  "${DIST}/crux-linux-x86_64" build --release --target=riscv64-linux-none -o "${DIST}/crux-linux-riscv64" compiler/main.rx
  "${DIST}/crux-linux-x86_64" build --release --target=riscv64-linux-none -o "${DIST}/crux-tools-linux-riscv64" tools/main.rx
  "${DIST}/crux-linux-x86_64" build --release --target=c99 -o "${DIST}/crux-portable.c" compiler/main.rx
  "${DIST}/crux-linux-x86_64" build --release --target=c99 -o "${DIST}/crux-tools-portable.c" tools/main.rx
)
chmod 0755 "${DIST}/crux-linux-aarch64" "${DIST}/crux-tools-linux-aarch64" \
           "${DIST}/crux-linux-riscv64" "${DIST}/crux-tools-linux-riscv64"

if [ -x "${DIST}/crux-tools-linux-x86_64" ]; then
  "${DIST}/crux-tools-linux-x86_64" sbom "@crux/toolchain" "${VERSION}" > "${DIST}/sbom.cdx.json"
fi

# Bundle zero-libc stdlib + runtime sources so `summon std/...` works from any folder
STD_STAGE="$(mktemp -d)"
mkdir -p "${STD_STAGE}/lib" "${STD_STAGE}/bootstrap/abi" "${STD_STAGE}/compiler/core"
cp -R "${ROOT}/lib/std" "${STD_STAGE}/lib/std"
cp -R "${ROOT}/lib/rt" "${STD_STAGE}/lib/rt"
cp -R "${ROOT}/bootstrap/core" "${STD_STAGE}/bootstrap/core"
cp "${ROOT}/bootstrap/abi/defs.rx" "${STD_STAGE}/bootstrap/abi/defs.rx"
cp "${ROOT}/compiler/core/softfloat.rx" "${STD_STAGE}/compiler/core/softfloat.rx"
cp "${ROOT}/compiler/core/types.rx" "${STD_STAGE}/compiler/core/types.rx"
tar -C "${STD_STAGE}" -czf "${DIST}/crux-std.tar.gz" lib bootstrap compiler
python3 -B - "${STD_STAGE}" "${DIST}/crux-std.zip" << 'PYEOF'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files):
            full = os.path.join(root, name)
            zf.write(full, os.path.relpath(full, src).replace("\\", "/"))
PYEOF
rm -rf "${STD_STAGE}"

(
  cd "${DIST}"
  LC_ALL=C sha256sum $(LC_ALL=C ls -1 | grep -v -E '^(SHA256SUMS|BLAKE3SUMS)\.txt$') > SHA256SUMS.txt
  if [ -x "${BOOT_BIN}" ]; then
    : > BLAKE3SUMS.txt
    for f in $(LC_ALL=C ls -1 | grep -v -E '^(SHA256SUMS|BLAKE3SUMS)\.txt$'); do
      h="$("${BOOT_BIN}" blake3 "$f" | awk '{print $1}')"
      printf "%s  %s\n" "$h" "$f" >> BLAKE3SUMS.txt
    done
  fi
)

echo "[PASS] Packaged Crux v${VERSION} release + SHA256SUMS.txt in ${DIST}"
