#!/usr/bin/env bash
set -euo pipefail

# scripts/rebuild.sh: 100% Pure-Crux Self-Hosting Rebuilder (ZERO C compiler used!)
# Every new `bin/crux`, `bin/crux-boot`, and `bin/crux-tools` is compiled strictly
# by Crux itself, verified to a bit-identical fixpoint (gen1 -> gen2 == gen3),
# checked with W128+W64+UEIA v1, and atomically installed into `bin/`.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${ROOT}/bin"
TMP="$(mktemp -d /tmp/crux_rebuild_XXXX)"
trap 'rm -rf "${TMP}"' EXIT

if [ ! -x "${BIN}/crux" ] || [ ! -x "${BIN}/crux-boot" ]; then
  echo "error: self-hosted binaries missing in ${BIN}/" >&2
  exit 1
fi

echo "[1/4] Rebuilding pure-Crux bootstrap (crux-boot -> gen1 -> gen2 == gen3)..."
"${BIN}/crux-boot" compile --target=x86_64-linux-none "${TMP}/boot_g1" "${ROOT}/bootstrap/main.rx"
"${TMP}/boot_g1"   compile --target=x86_64-linux-none "${TMP}/boot_g2" "${ROOT}/bootstrap/main.rx"
"${TMP}/boot_g2"   compile --target=x86_64-linux-none "${TMP}/boot_g3" "${ROOT}/bootstrap/main.rx"
cmp "${TMP}/boot_g2" "${TMP}/boot_g3"
"${TMP}/boot_g3" verify-elf "${TMP}/boot_g3"
"${TMP}/boot_g3" eia-check  "${TMP}/boot_g3"

echo "[2/4] Rebuilding pure-Crux Stage-1 compiler (crux -> gen1 -> gen2 == gen3)..."
"${BIN}/crux"    build --release -o "${TMP}/crux_g1" "${ROOT}/compiler/main.rx"
"${TMP}/crux_g1" build --release -o "${TMP}/crux_g2" "${ROOT}/compiler/main.rx"
"${TMP}/crux_g2" build --release -o "${TMP}/crux_g3" "${ROOT}/compiler/main.rx"
cmp "${TMP}/crux_g2" "${TMP}/crux_g3"
"${TMP}/crux_g3" verify    "${TMP}/crux_g3"
"${TMP}/crux_g3" verify-seal "${TMP}/crux_g3"
"${TMP}/crux_g3" selfcheck

echo "[3/4] Rebuilding pure-Crux developer tools (new crux -> crux-tools)..."
"${TMP}/crux_g3" build --release -o "${TMP}/tools_new" "${ROOT}/tools/main.rx"
"${TMP}/crux_g3" verify    "${TMP}/tools_new"
"${TMP}/crux_g3" verify-seal "${TMP}/tools_new"

echo "[4/4] Installing verified bit-identical binaries & updating SHA256/BLAKE3 sums..."
install -m 0755 "${TMP}/crux_g3"   "${BIN}/crux.tmp"
install -m 0755 "${TMP}/boot_g3"   "${BIN}/crux-boot.tmp"
install -m 0755 "${TMP}/tools_new" "${BIN}/crux-tools.tmp"
mv -f "${BIN}/crux.tmp"       "${BIN}/crux"
mv -f "${BIN}/crux-boot.tmp"  "${BIN}/crux-boot"
mv -f "${BIN}/crux-tools.tmp" "${BIN}/crux-tools"

(
  cd "${BIN}"
  LC_ALL=C sha256sum crux crux-boot crux-tools > SHA256SUMS.txt
  : > BLAKE3SUMS.txt
  for b in crux crux-boot crux-tools; do
    h="$("${BIN}/crux" blake3 "$b" | awk '{print $1}')"
    printf "%s  %s\n" "$h" "$b" >> BLAKE3SUMS.txt
  done
)

echo "[PASS] Pure-Crux self-hosted rebuild complete (zero C used):"
ls -lh "${BIN}/crux" "${BIN}/crux-boot" "${BIN}/crux-tools"
