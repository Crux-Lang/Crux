#!/usr/bin/env sh
set -eu

# scripts/install.sh: Fail-closed POSIX installer for Crux
# Enforces TLS 1.2+ on network fetches and mandatory SHA-256 verification against SHA256SUMS.txt.
# Supports local offline verification mode via `CRUX_LOCAL_DIR=/path/to/dist`.

CRUX_VERSION="${CRUX_VERSION:-0.1.0}"
CRUX_REPO="${CRUX_REPO:-https://github.com/crux-lang/crux/releases/download/v${CRUX_VERSION}}"
INSTALL_DIR="${CRUX_INSTALL_DIR:-${HOME}/.local/bin}"

OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64|amd64)  ARCH="x86_64" ;;
  aarch64|arm64) ARCH="aarch64" ;;
  riscv64)       ARCH="riscv64" ;;
  *) echo "error: unsupported architecture: ${ARCH}" >&2; exit 1 ;;
esac

ASSET="crux-${OS}-${ARCH}"
TOOLS_ASSET="crux-tools-${OS}-${ARCH}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

verify_sha256() {
  file_path="$1"
  sums_path="$2"
  asset_name="$3"
  expected="$(awk -v f="${asset_name}" '$2 == f || $2 == ("*" f) { print $1; exit }' "${sums_path}")"
  if [ -z "${expected}" ]; then
    echo "error: ${asset_name} missing from SHA256SUMS.txt (fail-closed)" >&2
    return 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "${file_path}" | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "${file_path}" | awk '{print $1}')"
  else
    echo "error: sha256sum or shasum required for integrity verification" >&2
    return 1
  fi
  if [ "${actual}" != "${expected}" ]; then
    echo "error: SHA-256 mismatch for ${asset_name}" >&2
    echo "  expected: ${expected}" >&2
    echo "  actual:   ${actual}" >&2
    return 1
  fi
  return 0
}

fetch_file() {
  name="$1"
  dest="$2"
  if [ -n "${CRUX_LOCAL_DIR:-}" ]; then
    cp "${CRUX_LOCAL_DIR}/${name}" "${dest}"
  else
    curl --proto '=https' --tlsv1.2 -fsSL "${CRUX_REPO}/${name}" -o "${dest}"
  fi
}

fetch_file "SHA256SUMS.txt" "${TMP_DIR}/SHA256SUMS.txt"
fetch_file "${ASSET}" "${TMP_DIR}/${ASSET}"
verify_sha256 "${TMP_DIR}/${ASSET}" "${TMP_DIR}/SHA256SUMS.txt" "${ASSET}"

mkdir -p "${INSTALL_DIR}"
install -m 0755 "${TMP_DIR}/${ASSET}" "${INSTALL_DIR}/crux"

# Optionally install verified crux-tools if listed in SHA256SUMS.txt
if grep -q " ${TOOLS_ASSET}$" "${TMP_DIR}/SHA256SUMS.txt" 2>/dev/null; then
  fetch_file "${TOOLS_ASSET}" "${TMP_DIR}/${TOOLS_ASSET}"
  verify_sha256 "${TMP_DIR}/${TOOLS_ASSET}" "${TMP_DIR}/SHA256SUMS.txt" "${TOOLS_ASSET}"
  install -m 0755 "${TMP_DIR}/${TOOLS_ASSET}" "${INSTALL_DIR}/crux-tools"
fi

echo "[PASS] Verified SHA-256 and installed crux to ${INSTALL_DIR}/crux"
