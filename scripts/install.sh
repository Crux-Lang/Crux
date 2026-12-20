#!/usr/bin/env sh
set -eu

# scripts/install.sh: Fail-closed POSIX installer for Crux (Linux, macOS, and portable POSIX fallback)
# Enforces TLS 1.2+ on network fetches and mandatory SHA-256 verification against SHA256SUMS.txt.
# Supports local offline verification mode via `CRUX_LOCAL_DIR=/path/to/dist`.

CRUX_VERSION="${CRUX_VERSION:-0.1.0}"
if [ -n "${CRUX_REPO:-}" ]; then
  BASE_URL="${CRUX_REPO}"
elif [ "${CRUX_VERSION}" = "latest" ]; then
  BASE_URL="https://github.com/Crux-Lang/Crux/releases/latest/download"
else
  BASE_URL="https://github.com/Crux-Lang/Crux/releases/download/v${CRUX_VERSION}"
fi
INSTALL_DIR="${CRUX_INSTALL_DIR:-${HOME}/.local/bin}"

OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
RAW_ARCH="$(uname -m)"
case "${RAW_ARCH}" in
  x86_64|amd64)  ARCH="x86_64" ;;
  aarch64|arm64) ARCH="aarch64" ;;
  riscv64)       ARCH="riscv64" ;;
  *)             ARCH="${RAW_ARCH}" ;;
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
  elif command -v sha256 >/dev/null 2>&1; then
    actual="$(sha256 -q "${file_path}")"
  else
    echo "error: sha256sum, shasum, or sha256 required for integrity verification" >&2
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

has_asset() {
  asset_name="$1"
  awk -v f="${asset_name}" '$2 == f || $2 == ("*" f) { found = 1; exit } END { exit(found ? 0 : 1) }' "${TMP_DIR}/SHA256SUMS.txt"
}

fetch_file() {
  name="$1"
  dest="$2"
  if [ -n "${CRUX_LOCAL_DIR:-}" ]; then
    cp "${CRUX_LOCAL_DIR}/${name}" "${dest}"
  else
    curl --proto '=https' --tlsv1.2 -fsSL "${BASE_URL}/${name}" -o "${dest}"
  fi
}

pick_cc() {
  for cand in cc clang gcc; do
    if command -v "${cand}" >/dev/null 2>&1; then
      printf '%s\n' "${cand}"
      return 0
    fi
  done
  return 1
}

add_to_profile() {
  profile_file="$1"
  path_line="export PATH=\"${INSTALL_DIR}:\$PATH\""
  if [ -f "${profile_file}" ] && grep -F "${INSTALL_DIR}" "${profile_file}" >/dev/null 2>&1; then
    return 0
  fi
  printf '\n# Crux toolchain\n%s\n' "${path_line}" >> "${profile_file}"
  echo "[PASS] Added ${INSTALL_DIR} to ${profile_file}"
}

fetch_file "SHA256SUMS.txt" "${TMP_DIR}/SHA256SUMS.txt"
mkdir -p "${INSTALL_DIR}"

if has_asset "${ASSET}"; then
  fetch_file "${ASSET}" "${TMP_DIR}/${ASSET}"
  verify_sha256 "${TMP_DIR}/${ASSET}" "${TMP_DIR}/SHA256SUMS.txt" "${ASSET}"
  install -m 0755 "${TMP_DIR}/${ASSET}" "${INSTALL_DIR}/crux"

  if has_asset "${TOOLS_ASSET}"; then
    fetch_file "${TOOLS_ASSET}" "${TMP_DIR}/${TOOLS_ASSET}"
    verify_sha256 "${TMP_DIR}/${TOOLS_ASSET}" "${TMP_DIR}/SHA256SUMS.txt" "${TOOLS_ASSET}"
    install -m 0755 "${TMP_DIR}/${TOOLS_ASSET}" "${INSTALL_DIR}/crux-tools"
  fi
elif has_asset "crux-portable.c"; then
  CC_BIN="$(pick_cc || true)"
  if [ -z "${CC_BIN}" ]; then
    echo "error: no prebuilt binary for ${OS}-${ARCH} and no C99 compiler (cc/clang/gcc) found for portable build" >&2
    exit 1
  fi
  echo "No prebuilt binary for ${OS}-${ARCH}; building verified crux-portable.c with ${CC_BIN}..."
  fetch_file "crux-portable.c" "${TMP_DIR}/crux-portable.c"
  verify_sha256 "${TMP_DIR}/crux-portable.c" "${TMP_DIR}/SHA256SUMS.txt" "crux-portable.c"
  "${CC_BIN}" -std=c99 -O1 -w "${TMP_DIR}/crux-portable.c" -o "${TMP_DIR}/crux" -lm
  install -m 0755 "${TMP_DIR}/crux" "${INSTALL_DIR}/crux"

  if has_asset "crux-tools-portable.c"; then
    fetch_file "crux-tools-portable.c" "${TMP_DIR}/crux-tools-portable.c"
    verify_sha256 "${TMP_DIR}/crux-tools-portable.c" "${TMP_DIR}/SHA256SUMS.txt" "crux-tools-portable.c"
    "${CC_BIN}" -std=c99 -O1 -w "${TMP_DIR}/crux-tools-portable.c" -o "${TMP_DIR}/crux-tools" -lm
    install -m 0755 "${TMP_DIR}/crux-tools" "${INSTALL_DIR}/crux-tools"
  fi
else
  echo "error: unsupported platform ${OS}-${ARCH} (asset ${ASSET} not found in SHA256SUMS.txt)" >&2
  exit 1
fi

echo "[PASS] Verified SHA-256 and installed crux to ${INSTALL_DIR}/crux"
if [ -x "${INSTALL_DIR}/crux-tools" ]; then
  echo "[PASS] Verified SHA-256 and installed crux-tools to ${INSTALL_DIR}/crux-tools"
fi

if has_asset "crux-std.tar.gz"; then
  fetch_file "crux-std.tar.gz" "${TMP_DIR}/crux-std.tar.gz"
  verify_sha256 "${TMP_DIR}/crux-std.tar.gz" "${TMP_DIR}/SHA256SUMS.txt" "crux-std.tar.gz"
  case "${INSTALL_DIR}" in
    */bin) SHARE_DIR="$(dirname "${INSTALL_DIR}")/share/crux" ;;
    *)     SHARE_DIR="${INSTALL_DIR}/share/crux" ;;
  esac
  mkdir -p "${SHARE_DIR}"
  tar -xzf "${TMP_DIR}/crux-std.tar.gz" -C "${SHARE_DIR}"
  echo "[PASS] Verified SHA-256 and installed Crux stdlib to ${SHARE_DIR}"
fi

case ":${PATH}:" in
  *":${INSTALL_DIR}:"*) ;;
  *)
    if [ -z "${CRUX_LOCAL_DIR:-}" ] && [ -z "${CRUX_INSTALL_DIR:-}" ] && [ "${CRUX_NO_MODIFY_PATH:-0}" != "1" ]; then
      case "${SHELL:-}" in
        */zsh)  add_to_profile "${HOME}/.zshrc" ;;
        */bash) add_to_profile "${HOME}/.bashrc" ;;
        *)      add_to_profile "${HOME}/.profile" ;;
      esac
    fi
    echo "Run: export PATH=\"${INSTALL_DIR}:\$PATH\" (or open a new terminal) to use 'crux' now."
    ;;
esac

"${INSTALL_DIR}/crux" version
