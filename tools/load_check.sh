#!/usr/bin/env bash
# Headless start-up check: load the project's main scene and autoloads, run a few frames, quit. Exits 1 on ANY
# engine error or warning in the log (parse errors, failed loads, runtime script errors, shutdown errors),
# printing them; 0 when clean. Engine end-of-process leak lines are a NOTE unless --strict-exit.
# --import first imports the project with the same Godot (writes each new script's .uid and the class cache; headless
# runs never import), failing before the check when the import does; its progress_dialog noise is not a failure.
# Godot 4.4.1 on Windows can crash (0xC0000005, 139 in Git Bash) on a checkout's first import. The class cache is
# written long before the import ends, so a 139 from an import that wrote the missing cache proves nothing: it imports
# once more, and that one must exit 0. Without the flag and with no class cache (a fresh clone) it imports too, and goes on when that import fails.
# The dev command server stays off (GODOT_CMD_PORT=off, over any port the caller set): the check never drives it, and
# a port another worktree's game or check holds would otherwise fail it on the server's "failed to listen" warning.
#   tools/load_check.sh [--import] [--strict-exit] [--windowed]
set -uo pipefail
cd "$(dirname "$0")/.."
export GODOT_CMD_PORT=off
source tools/setup/lib.sh
fe_use_python || exit $?
fe_use_godot || exit $?
command -v "$GODOT" >/dev/null || { echo "Godot binary not found (set GODOT=/path/to/Godot)" >&2; exit 2; }
HEADLESS=--headless; STRICT=; IMPORT=
for a in "$@"; do
  case "$a" in
    --windowed) HEADLESS= ;;
    --strict-exit) STRICT=--strict-exit ;;
    --import) IMPORT=1 ;;
  esac
done
out=$(mktemp -d "${TMPDIR:-/tmp}/load_check.XXXXXX")
# A fresh clone has no class cache (.godot/ is untracked): without it every script that names a class_name fails to
# parse, so import first (an import error does not fail here: the check below reports what does not load).
if [[ -z "$IMPORT" && ! -f .godot/global_script_class_cache.cfg ]]; then
  echo "importing the project (first run in this checkout)..." >&2
  "$GODOT" --headless --path . --import >"$out/import.txt" 2>&1 || true
fi
if [[ -n "$IMPORT" ]]; then
  cache=.godot/global_script_class_cache.cfg
  had_cache=; [[ -f $cache ]] && had_cache=1
  log="$out/import.txt"
  "$GODOT" --headless --path . --import >"$log" 2>&1
  imported=$?
  if [[ $imported -eq 139 && -z $had_cache && -f $cache ]]; then
    echo "NOTE: Godot crashed on the first import (exit 139); importing once more"
    log="$out/import_again.txt"
    "$GODOT" --headless --path . --import >"$log" 2>&1
    imported=$?
  fi
  if [[ $imported -ne 0 ]]; then
    tail -20 "$log"
    echo "FAIL: import failed ($GODOT --headless --path . --import; log: $log)"
    exit 1
  fi
  echo "Imported (log: $log)"
fi
"$GODOT" $HEADLESS --path . --quit-after 30 --log-file "$out/godot.log" >"$out/stdout.txt" 2>&1
code=$?
"$PYTHON" tools/scan_godot_log.py "$out/godot.log" $STRICT || code=1
[[ $code -eq 0 ]] && echo "PASS: project loads and runs with no errors or warnings" || echo "FAIL (log: $out/godot.log)"
exit $code
