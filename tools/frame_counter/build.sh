#!/usr/bin/env bash
# Compile the instruction counter (fe_frame_counter.c beside this script) for this Mac and print the path of its
# .gdextension, which GDExtensionManager.load_extension takes. The one build the bootstrap's `counter` step and a test
# run use. No binary is in the repo, and nothing here is seen by the editor or the import (.gdignore).
#
#   tools/frame_counter/build.sh [--check] [--broken=MODE [--late]]
#     --check    compile nothing: exit 0 with the path when the build is current, else exit 1
#     --broken   a counter with a stand-in fault, for the tests; MODE is error, zero, stuck, implausible, once, doubled,
#                noisy or dip (what each does: fe_frame_counter.c). --late breaks it only after its load-time check has
#                passed: error, zero and stuck; once is always late
#
# A build goes to <fe home>/frame_counter/<key>/ (broken ones under frame_counter/broken/<mode>/<key>/), the key a hash
# of the source, the header, the flags and the extension file: a build whose key is there is current and nothing is
# compiled, and builds of other versions stay. Files are made in a folder of their own and renamed into place, the
# .gdextension last, so builds may run at once and a half-made one is never handed out.
# stdout is the path alone. Exit codes: 0 built or current; 1 not current (--check), or it cannot be built (no clang, a
# compile error: said on stderr); 2 a bad argument; 3 not a Mac (only macOS counts instructions).
# Environment: FORCED_ENTRY_HOME (tools/setup/lib.sh's fe_home); FE_CC, a compiler to use instead of the Xcode command
# line tools' clang.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../setup/lib.sh"

die() { echo "frame_counter: $2" >&2; exit "$1"; }
usage() { die 2 "$1 (tools/frame_counter/build.sh [--check] [--broken=MODE [--late]])"; }

CHECK=0
MODE=""
LATE=0
for a in "$@"; do
  case "$a" in
    --check) CHECK=1 ;;
    --broken=*) MODE="${a#--broken=}"; [[ -n "$MODE" ]] || usage "--broken needs a mode" ;;
    --late) LATE=1 ;;
    *) usage "unknown argument: $a" ;;
  esac
done
FLAGS=(-std=c11 -O2 -Wall -fvisibility=hidden -dynamiclib -arch arm64 -arch x86_64
  -mmacosx-version-min=11.0)
case "$MODE" in
  "") ;;
  error) FLAGS+=(-DFE_BREAK=1) ;;
  zero) FLAGS+=(-DFE_BREAK=2) ;;
  stuck) FLAGS+=(-DFE_BREAK=3) ;;
  implausible) FLAGS+=(-DFE_BREAK=4) ;;
  once) FLAGS+=(-DFE_BREAK=5); LATE=1 ;;
  doubled) FLAGS+=(-DFE_BREAK=6) ;;
  noisy) FLAGS+=(-DFE_BREAK=7) ;;
  dip) FLAGS+=(-DFE_BREAK=8) ;;
  *) usage "unknown --broken mode: $MODE" ;;
esac
if [[ $LATE -eq 1 ]]; then
  case "$MODE" in
    error | zero | stuck | once) FLAGS+=(-DFE_BREAK_LATE) ;;
    *) usage "--late goes with --broken=error|zero|stuck|once" ;;
  esac
fi
[[ "$(fe_os)" == macos ]] || die 3 "not built: only macOS counts instructions (this is $(fe_os))"

SOURCE="$HERE/fe_frame_counter.c"
LIBRARY=libfe_frame_counter.dylib
EXTENSION=fe_frame_counter.gdextension
# The library is named beside the extension file, so the pair can be renamed into any folder.
EXTENSION_TEXT="[configuration]

entry_symbol = \"fe_frame_counter_init\"
compatibility_minimum = \"4.4\"

[libraries]

macos = \"$LIBRARY\""

key="$({ cat "$SOURCE" "$HERE/gdextension_interface.h" && printf '%s\n' "${FLAGS[@]}" "$EXTENSION_TEXT"; } | fe_hash 256)" ||
  die 1 "cannot read the source in $HERE"
ROOT="$(fe_home)/frame_counter"
OUT="$ROOT${MODE:+/broken/$MODE}/${key:0:16}"

current() { [[ -s "$OUT/$LIBRARY" && -s "$OUT/$EXTENSION" ]]; }
if current; then printf '%s\n' "$OUT/$EXTENSION"; exit 0; fi
[[ $CHECK -eq 0 ]] || die 1 "not built: $OUT"

# Without the command line tools /usr/bin/clang is a stub that asks to install them in a window: look before running it.
CC="${FE_CC:-}"
if [[ -z "$CC" ]]; then
  xcode-select -p >/dev/null 2>&1 || die 1 "no clang: the Xcode command line tools are not installed (run 'xcode-select --install')"
  CC=clang
fi
command -v "$CC" >/dev/null 2>&1 || die 1 "no clang: $CC is not a program (run 'xcode-select --install')"

mkdir -p "$ROOT" || die 1 "cannot write $ROOT"
TMP="$(mktemp -d "$ROOT/.build.XXXXXX")" || die 1 "cannot write $ROOT"
trap 'rm -rf "$TMP"' EXIT
"$CC" "${FLAGS[@]}" -o "$TMP/$LIBRARY" "$SOURCE" >&2 || die 1 "the compile failed ($CC, above)"
printf '%s\n' "$EXTENSION_TEXT" > "$TMP/$EXTENSION" &&
  mkdir -p "$OUT" &&
  mv -f "$TMP/$LIBRARY" "$OUT/$LIBRARY" &&
  mv -f "$TMP/$EXTENSION" "$OUT/$EXTENSION" || die 1 "cannot write $OUT"
printf '%s\n' "$OUT/$EXTENSION"
