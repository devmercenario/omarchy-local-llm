# Local LLM for Omarchy

[![Omarchy](https://img.shields.io/badge/Omarchy-Linux-blue.svg)](https://omarchy.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Arch%20Linux%20%7C%20Hyprland-lightgrey.svg)]()

A unified Omarchy Shell bar dropdown for managing local LLM servers (`llama.cpp`, `Basalt`, `Strata`, or any custom inference tool).

- **Dynamic active-tool icon** — displays the running engine's monochrome SVG (`llama.svg`, `basalt.svg`, `strata.svg`, or `generic.svg`) tinted to your bar theme at full opacity when active and dimmed when idle.
- **One dropdown for all tools & models** — lists every configured entry with its tool icon, port, status, and toggle switch.
- **One active server at a time** — starting any model cleanly stops whichever local server is currently running (even across different engines sharing the same port).
- **External process detection** — detects servers started outside the widget on their configured port so the bar icon and toggle stay accurate.
- **Configurable & hardware-agnostic** — add, edit, or remove engines and models via JSON or CLI; works across NVIDIA, AMD, Intel, and CPU setups.
- **Right-click Web UI** — opens `http://<host>:<port>` in your browser while a server is running.

---

## Requirements

| Dependency | Purpose | Notes |
|---|---|---|
| Omarchy 4 (Quattro) | Hosts the shell bar & plugin system | Uses `BarWidget`, `KeyboardPanel`, `MultiEffect` |
| `jq` | Reads and updates JSON registries | Required |
| `ss` (`iproute2`) | Detects listening ports and PIDs | Installed by default on Arch |
| `setsid` (`util-linux`) | Isolates server process groups | Installed by default on Arch |
| `xdg-open` (optional) | Opens the server Web UI on right click | Provided by `xdg-utils` |

---

## Install, Update & Remove

```sh
# Install and enable on the Omarchy bar
omarchy plugin add https://github.com/devmercenario/omarchy-local-llm.git --enable --yes

# Update the plugin later
omarchy plugin update devmercenario.local-llm

# Remove the plugin
omarchy plugin remove devmercenario.local-llm
```

To use the `omarchy-local-llm` CLI directly from your shell, symlink `bin/omarchy-local-llm` into `~/.local/bin/omarchy-local-llm` (optional — the bar widget invokes its bundled copy automatically).

---

## Quick Start

1. **Initialize your personal configuration** (copies the bundled template to `~/.config/omarchy-local-llm/config.json`):

   ```sh
   omarchy-local-llm init
   ```

2. **Check your hardware and detected engines:**

   ```sh
   omarchy-local-llm doctor
   ```

3. **Add or customize engines (tools) and models:**

   ```sh
   # Add a custom tool
   omarchy-local-llm engine add vllm \
     --name "vLLM" \
     --icon generic \
     --match "vllm.entrypoints" \
     --version-cmd '["vllm","--version"]'

   # Add a model entry for llama.cpp
   omarchy-local-llm model add qwen4-35b \
     --name "Qwen4 35B-A3B (UD-IQ4_XS)" \
     --engine llama-cpp \
     --host 127.0.0.1 \
     --port 8082 \
     -- llama-server -m /path/to/model.gguf -ngl 999 -fa on --port 8082

   # Edit or remove entries anytime
   omarchy-local-llm model edit qwen4-35b --port 8080
   omarchy-local-llm model remove qwen4-35b
   omarchy-local-llm engine remove vllm
   ```

4. **Keep your local engines up to date:**

   Configure an `updateCommand` argv array on any engine in `~/.config/omarchy-local-llm/config.json` (see [docs/HARDWARE.md](docs/HARDWARE.md) for examples across NVIDIA CUDA, AMD ROCm/Vulkan, Intel, and CPU builds), then run:

   ```sh
   omarchy-local-llm upgrade            # upgrades all engines with an updateCommand
   omarchy-local-llm upgrade llama-cpp  # upgrades a single engine
   ```

---

## Configuration Schema

`~/.config/omarchy-local-llm/config.json` separates **engines** from **models**:

```json
{
  "schemaVersion": 1,
  "defaultIcon": "generic",
  "engines": {
    "llama-cpp": {
      "name": "llama.cpp",
      "icon": "llama",
      "processMatch": ["llama-server", "llama serve"],
      "versionCommand": ["llama-server", "--version"],
      "updateCommand": []
    }
  },
  "models": [
    {
      "id": "llama-qwen4",
      "name": "Qwen4 35B-A3B (UD-IQ4_XS)",
      "engine": "llama-cpp",
      "host": "127.0.0.1",
      "port": 8082,
      "cwd": "",
      "command": ["llama-server", "-m", "/path/to/model.gguf", "--port", "8082"],
      "env": {}
    }
  ]
}
```

- `icon`: built-in name (`llama`, `basalt`, `strata`, `generic`) or an absolute path to a monochrome `.svg`.
- `command` and `updateCommand`: argv arrays (never passed through shell `eval`).
- `env`: optional per-model environment variables exported only to the launched child process.

For GPU-specific recommendations (NVIDIA Blackwell/Ampere, AMD ROCm/Vulkan, Intel Arc, CPU-only) and `Qwen4-35B-A3B` tuning notes, see [docs/HARDWARE.md](docs/HARDWARE.md).

---

## Security & Privacy

- Runs strictly as your user (never requests elevated privileges).
- Runtime PID, PGID, and state files live in an owner-only (`0700`) directory under `$XDG_RUNTIME_DIR/omarchy-local-llm`.
- Logs live in `$XDG_STATE_HOME/omarchy-local-llm` (`0700` dir, `0600` files).
- Verifies PID ownership (`/proc/<pid>` UID) and `/proc/<pid>/cmdline` against the engine's `processMatch` before sending termination signals.
- Contains zero hardcoded user paths, API keys, or remote install scripts.

---

## Bar Controls & IPC

- **Left click:** open or close the dropdown.
- **Right click:** open the active server's Web UI (`http://<host>:<port>`).
- **Keyboard (dropdown open):** `Up`/`Down` move selection, `Enter`/`Space` toggle, `r` refresh, `Esc` close.
- **IPC target:** `devmercenario.local-llm` (`open`, `close`, `toggle`, `refresh`).

---

## License

MIT — see [LICENSE](LICENSE).
