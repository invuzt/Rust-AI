# Rust-AI

Build **mistral.rs** (engine inference LLM berbasis Rust) untuk **Android ARM64** lewat GitHub Actions, supaya binary-nya bisa langsung dipasang dan dijalankan di **Termux tanpa mengompilasi Rust di HP**.

## Cara kerja

1. Workflow [`.github/workflows/build-mistralrs-android.yml`](.github/workflows/build-mistralrs-android.yml) mengunduh source [EricLBuehler/mistral.rs](https://github.com/EricLBuehler/mistral.rs) (default tag `v0.9.5`).
2. Workflow melakukan cross-compile ke target `aarch64-linux-android` (CPU-only) menggunakan Rust stable + Android NDK.
3. Hasil build dipublikasikan sebagai GitHub Release asset:
   - `mistralrs-aarch64-linux-android.tar.gz`
   - `mistralrs-aarch64-linux-android.tar.gz.sha256`
4. Script [`install-termux.sh`](install-termux.sh) mengunduh binary tersebut dari Release terbaru, memverifikasi SHA-256, memasangnya, lalu mengunduh model **Qwen2.5-Coder-1.5B-Instruct (GGUF Q4_K_M, ~1,1 GB)** dari Hugging Face.

Binary sengaja dibangun untuk `aarch64-linux-android`, bukan Linux glibc biasa, karena binary Linux glibc umumnya tidak bisa langsung berjalan native di aplikasi Termux.

## Pasang di Termux

```bash
# unduh script instalasinya (atau salin file install-termux.sh ke Termux)
curl -fLO https://raw.githubusercontent.com/invuzt/Rust-AI/main/install-termux.sh
bash install-termux.sh
```

Script hanya memasang paket kecil (`curl`, `ca-certificates`, `coreutils`, `tar`, `gzip`) — **tidak ada `cargo build` di HP**.

### Setelah selesai

```bash
qwen-coder-chat              # chat interaktif lokal
qwen-coder-serve             # server lokal + web UI
mistralrs run -f ~/mistralrs-termux/models/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf -i "tulis fungsi fibonacci di Rust"
```

Server lokal: API OpenAI-compatible di `http://localhost:1234/v1`, web UI di `http://localhost:1234/ui`.

## Build ulang lewat GitHub Actions

Di tab **Actions** repo ini, jalankan workflow **“Build mistral.rs for Android ARM64 (Termux)”** secara manual. Input `mistralrs_ref` menentukan tag/branch mistral.rs yang dibangun (default `v0.9.5`). Hasilnya diperbarui ke Release yang sama (`mistralrs-aarch64-android-<ref>`).

## Catatan

- Hanya untuk HP **ARM64/aarch64**.
- Mode build bersifat CPU-only: tidak memakai GPU Android.
- Model 1.5B Q4_K_M cocok untuk coding ringan; context besar dan model ≥7B akan lambat/panas di Termux.
