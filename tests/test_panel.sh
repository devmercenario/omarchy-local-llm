#!/usr/bin/env bash
# QML checks for the bar widget and dropdown panel: syntax via Qt6 qmllint
# when available, plus structural assertions.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

fail() { echo "FAIL: $*" >&2; exit 1; }

for qml in BarWidget.qml Panel.qml; do
  [[ -f $qml ]] || fail "missing $qml"
done

lint=""
for cand in /usr/lib/qt6/bin/qmllint "$(command -v qmllint 2>/dev/null || true)"; do
  [[ -n $cand && -x $cand ]] || continue
  if "$cand" --version 2>/dev/null | grep -qE '^qmllint 6'; then lint="$cand"; break; fi
done

if [[ -n $lint ]]; then
  for qml in BarWidget.qml Panel.qml; do
    if ! "$lint" "$qml" >/tmp/omarchy-local-llm-qmllint.out 2>&1; then
      cat /tmp/omarchy-local-llm-qmllint.out >&2
      rm -f /tmp/omarchy-local-llm-qmllint.out
      fail "qmllint reported errors in $qml"
    fi
  done
  rm -f /tmp/omarchy-local-llm-qmllint.out
  echo "qmllint 6 OK"
else
  echo "note: no Qt6 qmllint found; skipped syntax check"
fi

grep -q 'moduleName: "devmercenario.local-llm"' BarWidget.qml || fail "BarWidget moduleName mismatch"
grep -q 'IpcHandler' BarWidget.qml || fail "no IpcHandler for shell IPC"
grep -q 'BarIconButton' BarWidget.qml || fail "no BarIconButton"
grep -q 'resolveIconSource' BarWidget.qml || fail "BarWidget missing dynamic resolveIconSource"
grep -q 'MultiEffect' BarWidget.qml || fail "BarWidget missing MultiEffect theme tinting"
grep -q 'statusProc' BarWidget.qml || fail "no status polling process"
grep -q 'panelLoader' BarWidget.qml || fail "no panel loader"

grep -q 'KeyboardPanel' Panel.qml || fail "panel does not use KeyboardPanel"
grep -q 'PanelKeyCatcher' Panel.qml || fail "panel does not use PanelKeyCatcher"
grep -q '"toggle", id' Panel.qml || fail "panel rows do not toggle a model"
grep -q 'ToggleSwitch' Panel.qml || fail "panel rows do not use an on/off switch"
grep -q 'Repeater' Panel.qml || fail "panel does not list models"
grep -q 'resolveIconSource' Panel.qml || fail "Panel missing per-row icon resolution"

python3 - <<'PY'
import sys
for path in ("BarWidget.qml", "Panel.qml"):
    src = open(path, encoding="utf-8").read()
    for left, right in (("{", "}"), ("(", ")"), ("[", "]")):
        if src.count(left) != src.count(right):
            print(f"{path}: unbalanced {left}{right}: {src.count(left)} vs {src.count(right)}", file=sys.stderr)
            sys.exit(1)
PY

echo "qml OK"
