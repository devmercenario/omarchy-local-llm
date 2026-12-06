# Contributing & Engineering Guide

> Technical notes for extending or maintaining `omarchy-local-llm`.
> User-facing documentation lives in [README.md](../README.md).

## Tenets

1. **English only** — code, comments, UI strings, docs, commit messages.
2. **Never edit `/usr/share/omarchy`** — package-owned, rewritten on update.
3. **Stay unprivileged** — no `sudo`, no `pkexec`, no root units. The widget runs inside `omarchy-shell` as the current user.
4. **One active server at a time** — starting a model stops whichever local LLM server is currently running (managed or external).
5. **Pass all four Marketplace gates** — manifest validation, Qt6 `qmllint`, helper/QML tests, and the vendored Automated Security Baseline (`outcome: "passed"`).

## Layout

```text
omarchy-local-llm/
├── manifest.json             Plugin manifest (id: devmercenario.local-llm)
├── BarWidget.qml             Dynamic active-engine bar icon + IPC + Web UI open
├── Panel.qml                 Dropdown listing models with per-engine SVG icons
├── assets/                   Monochrome theme-tinted SVGs (llama, basalt, strata, generic)
├── defaults/config.json      Portable default engines + example model
├── bin/omarchy-local-llm     Unified registry, lifecycle, upgrade & doctor CLI
├── docs/                     HARDWARE.md & CONTRIBUTING.md
├── tests/                    Suites, preflight, vendored baseline scanner
├── .github/workflows/        CI
└── .githooks/pre-push        Runs tests/preflight.sh before pushing
```

## Design Notes

- **Config is data, not code.** Commands (`command[]`, `versionCommand[]`, `updateCommand[]`) are executed directly as argument vectors without shell string interpolation.
- **State lives in `$XDG_RUNTIME_DIR/omarchy-local-llm/`** (`0700`), never in shared `/tmp`.
- **Verify before signaling.** Before sending `SIGTERM`/`SIGKILL`, the helper verifies `/proc/<pid>` UID ownership and matches `/proc/<pid>/cmdline` against the stored binary name or the engine's `processMatch[]`.
- **Hardware-agnostic.** Zero hardcoded user home paths or GPU-specific flags inside the plugin code.

## Testing

```sh
bash tests/run_tests.sh      # manifest + QML + helper suites
bash tests/preflight.sh      # all four marketplace gates locally
git config core.hooksPath .githooks
```
