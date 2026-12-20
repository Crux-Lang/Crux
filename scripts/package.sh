#!/usr/bin/env bash
set -euo pipefail

# scripts/package.sh: Reproducible multi-target release packager for Crux
# Packages verified `crux` + `crux-tools`, 7 target samples (including C99),
# CycloneDX 1.5 SBOM, and SHA256SUMS.txt / BLAKE3SUMS.txt.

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

echo "Packaging Crux Stage-1 v${VERSION} into ${DIST}..."
cp "${CRUX_BIN}" "${DIST}/crux-linux-x86_64"
chmod 0755 "${DIST}/crux-linux-x86_64"

if [ -x "${TOOLS_BIN}" ]; then
  cp "${TOOLS_BIN}" "${DIST}/crux-tools-linux-x86_64"
  chmod 0755 "${DIST}/crux-tools-linux-x86_64"
fi

# Verify self-check, W128 ELF64, and UEIA v1 seal on packaged binaries
"${DIST}/crux-linux-x86_64" selfcheck
"${DIST}/crux-linux-x86_64" verify "${DIST}/crux-linux-x86_64"
"${DIST}/crux-linux-x86_64" eia-check "${DIST}/crux-linux-x86_64"

# Emit minimal portable smoke sample for cross-target release verification
TMP_SAMPLE="$(mktemp /tmp/crux_pkg_sample_XXXXXX.rx)"
trap 'rm -f "${TMP_SAMPLE}"' EXIT
cat > "${TMP_SAMPLE}" << 'RXEOF'
fn fib(n: i64) -> i64 {
    if n <= 1 { return n }
    return fib(n - 1) + fib(n - 2)
}
fn main() -> i64 { return fib(10) }
RXEOF

"${DIST}/crux-linux-x86_64" build --release --target=x86_64-linux-none  -o "${DIST}/sample-linux-x86_64"        "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=aarch64-linux-none -o "${DIST}/sample-linux-aarch64"       "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=riscv64-linux-none -o "${DIST}/sample-linux-riscv64"       "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=x86_64-windows-none -o "${DIST}/sample-windows-x86_64.exe" "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=aarch64-darwin-none -o "${DIST}/sample-macos-arm64"        "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=wasm32-wasi        -o "${DIST}/sample-wasi.wasm"           "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" build --release --target=c99                -o "${DIST}/sample-wheeler-ddc.c"       "${TMP_SAMPLE}"
"${DIST}/crux-linux-x86_64" dwo   "${TMP_SAMPLE}" "${DIST}/sample-debug.dwo"

if [ -x "${DIST}/crux-tools-linux-x86_64" ]; then
  "${DIST}/crux-tools-linux-x86_64" sbom "@crux/toolchain" "${VERSION}" > "${DIST}/sbom.cdx.json"
fi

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
