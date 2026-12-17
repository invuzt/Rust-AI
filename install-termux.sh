#!/usr/bin/env bash
# Installer mistral.rs untuk Termux — TANPA build Rust.
# Binary diunduh dari GitHub Release repo ini (dibangun GitHub Actions untuk aarch64-linux-android),
# lalu model Qwen2.5-Coder-1.5B-Instruct GGUF Q4_K_M diunduh dari Hugging Face.
#
# Cara pakai:  bash install-termux.sh
# Script ini idempotent: aman dijalankan ulang, yang sudah ada akan dilewati.
#
# Opsional (env var):
#   RELEASE_TAG=v0.9.5-android-...   pakai release tertentu (default: release terbaru)
#   FORCE_DOWNLOAD=1                 unduh ulang binary mistralrs
#   INSTALL_DIR=~/mistralrs-termux
set -euo pipefail

INSTALL_DIR="${INSTALL_DIR:-$HOME/mistralrs-termux}"
MODEL_DIR="$INSTALL_DIR/models"
BIN_DIR="$INSTALL_DIR/bin"
STAGE_DIR="$INSTALL_DIR/.download"
MODEL_FILE_NAME="qwen2.5-coder-1.5b-instruct-q4_k_m.gguf"
MODEL_FILE="$MODEL_DIR/$MODEL_FILE_NAME"
MODEL_URL="https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/$MODEL_FILE_NAME"
MODEL_EXPECTED_SIZE=1117320768
MODEL_SHA256="cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046"

RELEASE_REPO="${RELEASE_REPO:-invuzt/Rust-AI}"
ASSET="mistralrs-aarch64-linux-android.tar.gz"
if [ -n "${RELEASE_TAG:-}" ]; then
  ASSET_BASE="https://github.com/$RELEASE_REPO/releases/download/$RELEASE_TAG"
else
  ASSET_BASE="https://github.com/$RELEASE_REPO/releases/latest/download"
fi
ASSET_URL="$ASSET_BASE/$ASSET"
ASSET_SHA_URL="$ASSET_URL.sha256"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

ARCH="$(uname -m)"
case "$ARCH" in
  aarch64|arm64) ;;
  *) die "Binary prebuilt ini hanya untuk ARM64 (aarch64). Arsitektur terdeteksi: $ARCH" ;;
esac

mkdir -p "$MODEL_DIR" "$BIN_DIR" "$STAGE_DIR"

FREE_KB="$(df -Pk "$HOME" | awk 'NR==2 {print $4}')"
MIN_FREE_KB=$((5 * 1024 * 1024))
if [ "${FREE_KB:-0}" -lt "$MIN_FREE_KB" ]; then
  log "PERINGATAN: ruang kosong tersisa kurang dari 5 GB. Unduhan model + binary bisa gagal."
fi

# ---------------------------------------------------------------- paket Termux
# Hanya paket kecil untuk unduh/ekstrak/verifikasi — tidak ada rust/clang/git.
if [ "${SKIP_PKG:-0}" != "1" ] && command -v pkg >/dev/null 2>&1; then
  log "Memperbarui index paket Termux..."
  pkg update -y
  log "Memasang paket yang dibutuhkan (curl, ca-certificates, coreutils, tar, gzip)..."
  pkg install -y curl ca-certificates coreutils tar gzip
fi

command -v curl      >/dev/null 2>&1 || die "curl tidak ditemukan. Pasang dulu: pkg install -y curl"
command -v tar       >/dev/null 2>&1 || die "tar tidak ditemukan. Pasang dulu: pkg install -y tar"
command -v sha256sum >/dev/null 2>&1 || die "sha256sum tidak ditemukan. Pasang dulu: pkg install -y coreutils"

# ------------------------------------------------------- binary mistralrs (prebuilt)
install_to_path() { # $1 = path sumber, $2 = nama di PATH
  if [ -n "${PREFIX:-}" ] && [ -d "${PREFIX}/bin" ] && [ -w "${PREFIX}/bin" ]; then
    ln -sf "$1" "${PREFIX}/bin/$2"
  fi
}

if [ "${SKIP_BINARY:-0}" = "1" ]; then
  log "SKIP_BINARY=1: melewati unduh binary mistralrs."
elif [ -x "$BIN_DIR/mistralrs" ] && [ "${FORCE_DOWNLOAD:-0}" != "1" ]; then
  log "Binary mistralrs sudah terpasang di $BIN_DIR/mistralrs (pakai FORCE_DOWNLOAD=1 untuk unduh ulang)."
else
  log "Mengunduh mistralrs prebuilt dari GitHub Release..."
  log "URL: $ASSET_URL"
  curl -L --fail --retry 5 --retry-delay 5 -C - -o "$STAGE_DIR/$ASSET" "$ASSET_URL" \
    || die "Gagal mengunduh binary. Pastikan GitHub Action build sudah selesai dan Release-nya terbit, atau periksa koneksi internet."
  curl -L --fail --retry 5 --retry-delay 5 -o "$STAGE_DIR/$ASSET.sha256" "$ASSET_SHA_URL" \
    || die "Gagal mengunduh file checksum .sha256 release."

  log "Memverifikasi SHA256 binary..."
  (cd "$STAGE_DIR" && sha256sum -c "$ASSET.sha256") \
    || die "SHA256 binary tidak cocok. Hapus folder $STAGE_DIR lalu jalankan script ini lagi."

  log "Mengekstrak binary..."
  rm -rf "$STAGE_DIR/extract"
  mkdir -p "$STAGE_DIR/extract"
  tar -xzf "$STAGE_DIR/$ASSET" -C "$STAGE_DIR/extract"
  [ -x "$STAGE_DIR/extract/mistralrs" ] || die "File 'mistralrs' tidak ditemukan di dalam arsip release."
  cp -f "$STAGE_DIR/extract/mistralrs" "$BIN_DIR/mistralrs"
  chmod +x "$BIN_DIR/mistralrs"
  log "Binary mistralrs terpasang."
fi

if [ -x "$BIN_DIR/mistralrs" ]; then
  install_to_path "$BIN_DIR/mistralrs" mistralrs
  "$BIN_DIR/mistralrs" --help >/dev/null 2>&1 && log "Smoke-test binary mistralrs: OK" \
    || die "Binary mistralrs tidak bisa dijalankan di perangkat ini (mungkin bukan build Android ARM64 yang benar)."
else
  [ "${SKIP_BINARY:-0}" = "1" ] || die "Binary mistralrs tidak terpasang di $BIN_DIR/mistralrs"
  log "PERINGATAN: binary belum terpasang (mode SKIP_BINARY), wrapper dibuat tanpa binary."
fi

# ------------------------------------------------------------------------ model
if [ "${SKIP_MODEL:-0}" = "1" ]; then
  log "SKIP_MODEL=1: melewati unduh model."
elif [ -f "$MODEL_FILE" ] && [ "$(wc -c < "$MODEL_FILE")" = "$MODEL_EXPECTED_SIZE" ]; then
  log "Model sudah ada dengan ukuran yang benar (dilewati)."
else
  log "Mengunduh model $MODEL_FILE_NAME (~1,1 GB) dari Hugging Face..."
  curl -L --fail --retry 5 --retry-delay 5 -C - -o "$MODEL_FILE.part" "$MODEL_URL"
  mv -f "$MODEL_FILE.part" "$MODEL_FILE"
fi

if [ "${SKIP_MODEL:-0}" != "1" ]; then
  ACTUAL_SIZE="$(wc -c < "$MODEL_FILE")"
  [ "$ACTUAL_SIZE" = "$MODEL_EXPECTED_SIZE" ] || die "Ukuran model salah: $ACTUAL_SIZE byte, expected $MODEL_EXPECTED_SIZE. Hapus $MODEL_FILE lalu jalankan script ini lagi."
  ACTUAL_SHA="$(sha256sum "$MODEL_FILE" | awk '{print $1}')"
  [ "$ACTUAL_SHA" = "$MODEL_SHA256" ] || die "SHA256 model tidak cocok (file korup?). Hapus $MODEL_FILE lalu jalankan script ini lagi."
  log "Model terverifikasi: ukuran dan SHA256 cocok."
fi

# --------------------------------------------------------------------- wrapper
cat > "$BIN_DIR/qwen-coder-chat" <<EOF
#!${PREFIX:-/data/data/com.termux/files/usr}/bin/bash
export HF_HUB_OFFLINE=1
exec "$BIN_DIR/mistralrs" run -f "$MODEL_FILE" "\$@"
EOF

cat > "$BIN_DIR/qwen-coder-serve" <<EOF
#!${PREFIX:-/data/data/com.termux/files/usr}/bin/bash
export HF_HUB_OFFLINE=1
exec "$BIN_DIR/mistralrs" serve -f "$MODEL_FILE" "\$@"
EOF

chmod +x "$BIN_DIR/qwen-coder-chat" "$BIN_DIR/qwen-coder-serve"
install_to_path "$BIN_DIR/qwen-coder-chat" qwen-coder-chat
install_to_path "$BIN_DIR/qwen-coder-serve" qwen-coder-serve

cat <<SUMMARY

==================================================================
SELESAI. Instalasi ada di: $INSTALL_DIR

Pakai sekarang (dari shell Termux yang sama):
  qwen-coder-chat        # chat interaktif lokal
  qwen-coder-serve       # server lokal: API http://localhost:1234/v1 , UI http://localhost:1234/ui

  mistralrs run -f "$MODEL_FILE" -i "tulis fungsi fibonacci di Rust"

Hapus instalasi:
  rm -rf "$INSTALL_DIR"
  rm -f "\${PREFIX:-/data/data/com.termux/files/usr}/bin/mistralrs" \\
        "\${PREFIX:-/data/data/com.termux/files/usr}/bin/qwen-coder-chat" \\
        "\${PREFIX:-/data/data/com.termux/files/usr}/bin/qwen-coder-serve"
==================================================================
SUMMARY
