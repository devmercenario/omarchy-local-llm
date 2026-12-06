# Hardware & Engine Setup Guide

`omarchy-local-llm` is engine- and GPU-agnostic: it launches whatever binary and flags you configure in `~/.config/omarchy-local-llm/config.json`. This guide covers recommended backends, VRAM sizing, and engine update recipes across common hardware.

---

## 1. Check Your System

Run the built-in diagnostic check:

```sh
omarchy-local-llm doctor
```

It reports your detected GPU vendor/VRAM, total and available system RAM, required CLI tools (`jq`, `ss`, `setsid`, `xdg-open`), and detected engine versions.

---

## 2. Backend Selection by Hardware

| Hardware | Recommended `llama.cpp` Backend | Notes |
|---|---|---|
| **NVIDIA (Turing / Ada / Blackwell `sm_75`–`sm_120`)** | CUDA (`-DGGML_CUDA=ON`) | Compile with `-DCMAKE_CUDA_ARCHITECTURES=native` or your GPU's compute capability (e.g. `120` for RTX 50-series) |
| **AMD Radeon (RDNA2 / RDNA3 / RDNA4)** | Vulkan (`-DGGML_VULKAN=ON`) or ROCm (`-DGGML_HIP=ON`) | Vulkan works out of the box across most consumer Radeon GPUs; ROCm offers faster prefill on supported cards |
| **Intel Arc / Integrated Graphics** | Vulkan (`-DGGML_VULKAN=ON`) or SYCL | Vulkan requires minimal setup with standard Mesa drivers |
| **CPU-only / Low-VRAM Laptops** | Native CPU (`-march=native`) or Vulkan offload | MoE models with `--moe-cache-mib` or `-cmoe` stream cold experts from system RAM |

### Example: Building `llama.cpp` Locally (CUDA)

```sh
git clone https://github.com/ggml-org/llama.cpp.git ~/Projects/llama.cpp
cmake -S ~/Projects/llama.cpp -B ~/Projects/llama.cpp/build \
  -DGGML_CUDA=ON \
  -DCMAKE_CUDA_ARCHITECTURES=native \
  -DCMAKE_BUILD_TYPE=Release
cmake --build ~/Projects/llama.cpp/build --config Release -j "$(nproc)" \
  --target llama-server llama-cli llama-bench
```

For Vulkan (AMD / Intel / universal):

```sh
cmake -S ~/Projects/llama.cpp -B ~/Projects/llama.cpp/build \
  -DGGML_VULKAN=ON \
  -DCMAKE_BUILD_TYPE=Release
cmake --build ~/Projects/llama.cpp/build --config Release -j "$(nproc)" \
  --target llama-server llama-cli llama-bench
```

---

## 3. VRAM Sizing & `Qwen4-35B-A3B` Tuning

`Qwen4-35B-A3B` uses a hybrid linear-attention architecture (`Gated DeltaNet` + sparse attention) and a 20B n-gram **Engram** lookup table (`per_layer_token_embd`) that can live in CPU RAM / NVMe with zero VRAM cost.

| GPU VRAM | Recommended Quant | Key `llama-server` Flags |
|---|---|---|
| **8 GB** (e.g. RTX 4060 / 5060 8GB) | `UD-IQ2_XXS` | `-cmoe --moe-cache-mib 3584 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU -fa on -c 32768 -ctk q8_0 -ctv q8_0 --spec-type draft-mtp --spec-draft-n-max 1` |
| **16 GB** (e.g. RTX 5060 Ti / 4060 Ti 16GB / RX 9070 XT) | `UD-IQ4_XS` (best quality) or `UD-IQ3_XXS` | `-cmoe --moe-cache-mib 8192 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU -fa on -c 131072 -ctk q8_0 -ctv q8_0 --spec-type draft-mtp --spec-draft-n-max 1` |
| **24 GB** (e.g. RTX 3090 / 4090 / 7900 XTX) | `UD-IQ4_XS` or `UD-IQ4_NL` | `-ngl 999 -fa on -c 131072 -ctk q8_0 -ctv q8_0 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --spec-type draft-mtp --spec-draft-n-max 2` |
| **32 GB+** (e.g. RTX 5090) | `UD-IQ4_NL` or `UD-Q4_K_XL` | `-ngl 999 -fa on -c 131072 -ctk q8_0 -ctv q8_0 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --spec-type draft-mtp --spec-draft-n-max 2` |

> **Tip:** If your desktop session holds extra VRAM (browsers, games), lower `--moe-cache-mib` slightly (e.g., from `8192` to `7680` on 16 GB GPUs).

---

## 4. Configuring Engine Auto-Updates (`upgrade`)

Each entry under `.engines.<id>.updateCommand` in `~/.config/omarchy-local-llm/config.json` accepts an argv array executed directly by `omarchy-local-llm upgrade`.

### Example A: Local `llama.cpp` rebuild script

Create `~/.local/bin/update-llama-cpp.sh`:

```sh
#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/Projects/llama.cpp"
git pull --ff-only
cmake --build build --config Release -j "$(nproc)" --target llama-server llama-cli llama-bench
```

Then register it:

```sh
chmod +x ~/.local/bin/update-llama-cpp.sh
omarchy-local-llm engine edit llama-cpp \
  --update-cmd '["~/.local/bin/update-llama-cpp.sh"]'
```

### Example B: Package manager or Strata git pull

```sh
# Arch AUR package update (example)
omarchy-local-llm engine edit llama-cpp \
  --update-cmd '["paru","-S","--noconfirm","llama.cpp-cuda"]'

# Strata repo update (example)
omarchy-local-llm engine edit strata \
  --update-cmd '["git","-C","~/Projects/Strata","pull","--ff-only"]'
```

Then update all configured tools at any time with:

```sh
omarchy-local-llm upgrade
```
