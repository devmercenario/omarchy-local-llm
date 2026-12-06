#!/usr/bin/env bash
# Unit & integration tests for bin/omarchy-local-llm using an isolated temp
# XDG environment and dummy HTTP servers (never touches real user config or GPU).
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
helper="$root/bin/omarchy-local-llm"

fail() { echo "FAIL: $*" >&2; exit 1; }

tmp=$(mktemp -d)
cleanup() {
  OMARCHY_LOCAL_LLM_CONFIG="$tmp/config/omarchy-local-llm/config.json" \
    XDG_CONFIG_HOME="$tmp/config" \
    XDG_RUNTIME_DIR="$tmp/runtime" \
    XDG_STATE_HOME="$tmp/state" \
    "$helper" stop >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT

mkdir -p "$tmp/config" "$tmp/runtime" "$tmp/state" "$tmp/bin"
chmod 700 "$tmp/runtime" "$tmp/state"

export XDG_CONFIG_HOME="$tmp/config"
export XDG_RUNTIME_DIR="$tmp/runtime"
export XDG_STATE_HOME="$tmp/state"
export OMARCHY_LOCAL_LLM_CONFIG="$tmp/config/omarchy-local-llm/config.json"

# --- Security sanity assertions on repo files ---
if grep -rnE '/home/jv\b' "$root/manifest.json" "$root/BarWidget.qml" "$root/Panel.qml" "$root/bin" "$root/defaults" "$root/README.md" 2>/dev/null; then
  fail "hardcoded personal home path found in repository"
fi

# --- 1. Bundled defaults validate & list ---
"$helper" validate >/dev/null
"$helper" list --json | jq -e '.configSource == "bundled" and (.models | length) >= 1 and (.engines | has("llama-cpp"))' >/dev/null \
  || fail "bundled defaults list failed"

# --- 2. Init & CRUD for engines and models ---
"$helper" init >/dev/null
[[ -f $OMARCHY_LOCAL_LLM_CONFIG ]] || fail "init did not create user config"
"$helper" validate >/dev/null

# Pick two free ephemeral ports
read -r PORT1 PORT2 < <(python3 -c '
import socket
s1 = socket.socket(); s1.bind(("127.0.0.1", 0))
s2 = socket.socket(); s2.bind(("127.0.0.1", 0))
print(s1.getsockname()[1], s2.getsockname()[1])
s1.close(); s2.close()
')

# Create dummy server launcher scripts and mock upgrade script
cat > "$tmp/bin/fake-llama-server" <<'SH'
#!/usr/bin/env python3
import http.server, sys
if "--version" in sys.argv:
    print("version: 9.9.9-test")
    sys.exit(0)
port = int(sys.argv[sys.argv.index("--port") + 1])
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == "/health" else 404)
        self.end_headers()
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", port), H).serve_forever()
SH
chmod +x "$tmp/bin/fake-llama-server"

cat > "$tmp/bin/fake-basalt" <<'SH'
#!/usr/bin/env python3
import http.server, sys
port = int(sys.argv[sys.argv.index("--port") + 1])
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", port), H).serve_forever()
SH
chmod +x "$tmp/bin/fake-basalt"

cat > "$tmp/bin/fake-crash" <<'SH'
#!/usr/bin/env bash
echo "CUDA error: out of memory allocating buffer" >&2
exit 1
SH
chmod +x "$tmp/bin/fake-crash"

cat > "$tmp/bin/mock-upgrade" <<SH
#!/usr/bin/env bash
echo "upgraded" > "$tmp/upgraded.flag"
SH
chmod +x "$tmp/bin/mock-upgrade"

# Engine CRUD
"$helper" engine add custom-test \
  --name "Custom Test" \
  --icon generic \
  --match "fake-llama-server" \
  --version-cmd "[\"$tmp/bin/fake-llama-server\",\"--version\"]" \
  --update-cmd "[\"$tmp/bin/mock-upgrade\"]" >/dev/null

"$helper" engine edit custom-test --name "Custom Test v2" >/dev/null
"$helper" engine list --json | jq -e 'any(.[]; .id == "custom-test" and .name == "Custom Test v2" and .hasUpdate == true and (.version | contains("9.9.9-test")))' >/dev/null \
  || fail "engine add/edit/list failed"

# Model CRUD
"$helper" model remove llama-example >/dev/null
"$helper" model add m1 \
  --name "Model One" \
  --engine custom-test \
  --host 127.0.0.1 \
  --port "$PORT1" \
  -- "$tmp/bin/fake-llama-server" --port "$PORT1" >/dev/null

"$helper" model add m2 \
  --name "Model Two" \
  --engine basalt \
  --host 127.0.0.1 \
  --port "$PORT1" \
  -- "$tmp/bin/fake-basalt" --port "$PORT1" >/dev/null

"$helper" model add m-fail \
  --name "Model Crash" \
  --engine llama-cpp \
  --host 127.0.0.1 \
  --port "$PORT2" \
  -- "$tmp/bin/fake-crash" >/dev/null

"$helper" model edit m2 --name "Basalt Model Two" >/dev/null
"$helper" validate >/dev/null

# --- 3. Lifecycle: start m1, verify status/icon, switch to m2 on same port ---
"$helper" start m1 >/dev/null
"$helper" status --json | jq -e '.state == "running" and .id == "m1" and .engine == "custom-test" and .icon == "generic"' >/dev/null \
  || fail "m1 failed to reach running state"

# Switching to m2 (shares PORT1!) must stop m1 first and expose basalt icon
"$helper" toggle m2 >/dev/null
"$helper" status --json | jq -e '.state == "running" and .id == "m2" and .engine == "basalt" and .icon == "basalt"' >/dev/null \
  || fail "toggle m2 failed to switch from m1"

"$helper" list --json | jq -e '(.models[] | select(.id == "m2") | .active) == true and (.models[] | select(.id == "m1") | .active) == false' >/dev/null \
  || fail "list --json active mismatch after switch"

# Toggle m2 again stops it
"$helper" toggle m2 >/dev/null
if "$helper" status --json >/dev/null 2>&1; then
  fail "status should exit non-zero when stopped"
fi

# --- 4. Early exit failure surfacing ---
if "$helper" start m-fail >/dev/null 2>&1; then
  fail "starting m-fail should have returned non-zero"
fi
"$helper" list --json | jq -e '(.models[] | select(.id == "m-fail") | (.failed == true and (.error | contains("out of memory"))))' >/dev/null \
  || fail "failed model error was not surfaced in list --json"

# --- 5. Upgrade hook execution ---
"$helper" upgrade custom-test >/dev/null
[[ -f "$tmp/upgraded.flag" ]] || fail "upgrade did not execute updateCommand"

# --- 6. Remove model & engine ---
"$helper" model remove m-fail >/dev/null
"$helper" model remove m1 >/dev/null
"$helper" engine remove custom-test >/dev/null

# --- 7. Doctor JSON ---
"$helper" doctor --json | jq -e '.dependencies.jq == true and .memory.totalMiB >= 0' >/dev/null \
  || fail "doctor --json output invalid"

echo "helper OK"
