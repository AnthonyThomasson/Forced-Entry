#!/usr/bin/env bash
# Run the game tests headless through gdUnit4's command-line tool (addons/gdUnit4/bin/GdUnitCmdTool.gd, the suites in
# tests/: one wrapper suite per folder running its catalog tests, scenes/testing/game_test_suite.gd, plus the native
# *_suite.gd ones) and exit non-zero on any failure, timeout, or engine error/warning logged ANYWHERE in the run: while
# a test is open (that test fails), between tests and at start-up (reported as "Logged outside any test"), and after
# the run has finished judging (gdUnit's own reports, engine shutdown; tools/scan_godot_log.py reads that tail of each
# process's log). The flags below reach the suites after `--` (scenes/testing/test_batch.gd); the verdict is read
# from the run's report.json, gdUnit's own exit code only telling a crash. A run whose selection holds no test at all
# (every shard together) ends on "no test matched the selection: <args>" and exits 1; a --list that lists none, and a
# --changed run with nothing mapped, exit 0.
#
# Selecting tests
#   tools/run_tests.sh                    every test (a Von test replays its recording, no server; a live-only one is skipped)
#   tools/run_tests.sh projectile         only tests matching "projectile" (id, name, domain, tag;
#                                         every word must start a word of one of those)
#   tools/run_tests.sh --domain=ai        only the tests of exactly that domain; comma list allowed
#                                         (--domain=ai,navigation). No word-prefix matching.
#   tools/run_tests.sh --id=ai/foo_bar    exactly that test id (comma list allowed)
#                                         --id, --domain and --skip-domain given again add up, as one comma list:
#                                         --id=a --id=b is --id=a,b
#   tools/run_tests.sh --skip-domain=perf leave out the tests of exactly that domain (comma list allowed); wins over
#                                         every other selection, --changed's included. The pre-commit hook skips perf:
#                                         its ms-only budgets fail on a loaded machine, so it is a separate run.
#   tools/run_tests.sh --failed           only the tests that FAILED / TIMED OUT in the previous run
#                                         of this checkout (its report is kept in $TMPDIR); none: it says so
#                                         ("nothing to rerun") and exits 0; a report it cannot read: exit 2
#   tools/run_tests.sh --changed          tests for what uncommitted changes can affect: each changed
#                                         scenes/<domain>/ plus the domains that compose it (see
#                                         `affected` below), in ONE run; main.gd, root scenes,
#                                         project.godot and any change under scenes/worldgen, art, general, audio,
#                                         lighting or testing run everything; testing adds --self-test. An edited
#                                         tests/<d>/[<topic>/]<name>_test.gd runs just that test; tests/_ai, _audio, _perf, _ui, _vehicle their users.
#                                         Nothing mapped, or only domains --skip-domain leaves out: it says which
#                                         and exits 0. It ends with a `NOTE <n> Von test(s) in the changed domains were
#                                         not run: tools/run_tests.sh --domain=<d> --require-von` when the runs skipped
#                                         live-only Von tests; a replayed test ran and is no part of it. The totals line
#                                         names them: `N skipped (V need Von, not run: --require-von)`. A Von test with no
#                                         recording is no skip: it FAILs naming `--record-von --id=`. A changed docs/*.md paragraph runs the tests its `Test:` /
#                                         `Tests:` line (or the `Tests:`-only block that directly follows a paragraph
#                                         naming none) names (tools/spec_tests.py; names resolve against the index under
#                                         --staged), --repeat=5 (a larger --repeat given wins) under `== tests named by changed
#                                         spec paragraphs ==` (--skip-domain
#                                         wins; Von tests replay), also when their domain ran above; a paragraph that names no test, or a name with no test
#                                         file, is a NOTE (never a failure).
#   tools/run_tests.sh --changed=<ref>    the same for what changed since the merge-base of <ref> and HEAD, as a
#                                         branch's whole work: its commits, the working tree and the untracked files
#                                         together (git diff --name-only <merge-base>, plus the untracked), and the
#                                         changed docs/*.md paragraphs read against that merge-base (tools/spec_tests.py
#                                         --base=). --changed=origin/main after a commit, where a bare --changed sees
#                                         nothing. Refused (exit 2, a reason line, before the lint) with --staged, with
#                                         --base and for an unknown <ref> (one that names no commit or shares no
#                                         history with HEAD).
#   tools/run_tests.sh --changed --staged the same for what is staged (git diff --cached), not the working tree, and
#                                         the lint of what the commit holds (tools/lint_staged.sh: the staged
#                                         scripts as they are on disk; the whole tree when project.godot or a gdstyle
#                                         file is staged; none when no script is), a finding in a script not staged
#                                         labelled `not in this commit: <path>`. The pre-commit hook runs it.
#   tools/run_tests.sh --base=REV --id=ai/foo
#                                         the working tree's tests against the code of REV: a temporary git worktree
#                                         of REV (in $TMPDIR) gets the working tree's tests/ (.uid files and helper
#                                         folders included), is imported, runs the selection in one process, prints
#                                         its lines under `== on base REV (<short sha>) ==` and is removed, also on ^C
#                                         or a kill of the wrapper (which ends the engines it started first). The
#                                         working tree is never written; no lint; the exit code is that run's verdict.
#                                         The flags are checked before the worktree is made. Refused (exit 2, a reason
#                                         line) with --changed (also =<ref>), --staged, --jobs above 1 and an unknown REV
#                                         (--jobs=auto and --jobs=1 are the one process). Use it to see a fixed test
#                                         still red on the old code.
#   tools/run_tests.sh --list [words]     list matching tests (id, `von:replay` / `von:live-only` / `von:unrecorded` (no recording: it FAILs)
#                                         for a Von test, tags, name) and exit
#   tools/run_tests.sh --include-von ai   run the Von tests LIVE against the decision server (real-time pace, shard 0), not
#                                         from their recordings; the live-only ones run too, skipped when no server is live
#   tools/run_tests.sh --require-von ai   the same, and a Von test FAILs instead of skipping when no server is live. A
#                                         live run never reads or writes a recording. Before any engine starts (--record-von
#                                         too) a preflight (tools/von/boot.sh --check) stops the run, exit 1 and no test run,
#                                         when the Von setup is missing or broken (no venv, its base Python gone, von-sdk or
#                                         the weights missing, `von --version` failing): it names which and prints the
#                                         bootstrap command for this OS. Not with GAME_TEST_VON_PORT (no server is started then)
#   tools/run_tests.sh --record-von --id=ai/foo_bar
#                                         run the selected Von tests live and write each one's recording beside its test
#                                         (<name>_test.von.json, whole: unused entries drop) when it passes; FAILs when no
#                                         server is live. Real-time pace, shard 0; commit the changed .von.json files
#   tools/run_tests.sh gap                the tests tagged `gap`: specs the code does not meet yet, written first and
#                                         left red; their failure is reported as GAP and does not fail the run, and one
#                                         that passes FAILs ("drop the gap tag")
#   tools/run_tests.sh --self-test        the harness's own tests (tests/_harness, hidden from normal runs)
# Speed
#   --jobs=N|auto   split the run over N parallel godot processes. Without it, a run of the whole suite uses auto and a
#                   selection (words, --id, --domain, --failed, --repeat) one process. auto = the free Godot slots (at
#                   least 1): every godot process this script starts (shards, --repeat's native reruns, --base, --list,
#                   --self-test, the first-run import) holds one slot of a machine-wide pool of half the cores (lock files in
#                   $TMPDIR/forced-entry-godot-slots, or $GAME_TEST_SLOT_DIR), freed when it exits, so runs in other
#                   worktrees and the pre-commit hook (--jobs=auto) share the CPU; a process with no free slot waits and
#                   says so once ("waiting for a Godot slot (n of n taken)"). --jobs=N keeps N shards, each waiting for
#                   its slot. GAME_TEST_JOBS=N caps the jobs of every run in a process tree (auto and --jobs=N alike).
#                   The tests are dealt out to balance the shards by the wall-clock ms measured in earlier runs (kept in
#                   $TMPDIR, falling back to the declared timeout); Von tests run live (--include-von, --require-von, --record-von) all stay in shard 0;
#                   a replayed one is dealt like any test. A test with `own_process` in its describe() (a last resort,
#                   domain-testing's runner-flags.md) is left out of every process (--skip-own-process, which the wrapper
#                   adds itself) and runs after them, --repeat times, each in an engine process of its own; a hand-given
#                   --shard and --list leave it where it is. A lone process's totals
#                   line and `Report:` path are those of every process together (its report.json holds the own-process results
#                   too). One combined
#                   summary and slowest list is printed, the totals line ending with the 1-minute load, which a line
#                   before the first test prints too; exit 1 if any shard failed. Not used with --list/--self-test.
#                   With more than one process the perf-domain tests are held back from the shards and run after every
#                   shard has ended, alone in one process (a slot), then folded into the combined summary, totals and
#                   --failed report; --repeat applies to that run too. With one process (a selection, --windowed, a
#                   selection of perf alone) nothing is held back. A selection of filter words has that run only if
#                   the batch lists a perf test for them (one --list start); none, and no perf process runs.
#   --fail-fast     stop after the first FAIL / TIMEOUT (per shard when sharded)
# Output
#   --summary       print only the non-passing tests and the totals (best for an agent or a hook)
#   --verbose       also print the game's log of what happens (shots, punches, Von decisions, PERF
#                   numbers); a run is quiet by default
#   --json          also print the full results as one `JSON: {...}` line
#   --shots         windowed run (not headless) that saves a PNG of each failed test
#   --windowed      windowed run with vsync off, in one process: a perf test's frame times then include the render
#                   (headless measures the CPU only) without being held to the display's refresh
#   --quiet[=MINUTES]  before a process that holds perf tests starts (the perf phase, the one process of a run whose
#                   selection holds perf, a --repeat rerun of a native perf suite; which: runner-flags.md of the
#                   domain-testing skill), wait until no other Godot is busy (an engine process at busy_cpu percent or over of a core across
#                   busy_sample_s seconds; an idle editor and the godot-mcp servers are not) and the 1-minute load is under
#                   max_load in tools/perf_quiet.conf (6, this box's idle baseline), printing both each minute. After MINUTES
#                   (timeout_min, 30) it runs anyway and marks that process's results `loaded` (on their verdict lines
#                   and as "loaded": true in report.json); their ms say nothing, an instruction ceiling they fail is
#                   real. A gate that fails otherwise (an unreadable conf) exits 2 before any test runs. Every PERF line
#                   (shown with --verbose) ends with `(load <x>, <n> busy Godot)`, as it passes. A process that holds perf
#                   tests and whose gate got a quiet machine is told so (FE_PERF_QUIET=1): its frame guards judge
#                   milliseconds beside the instruction counts. No other process has the variable: without --quiet, after a
#                   gate that gave up, and whatever the caller's environment holds (perf-instructions.md).
# Other
#   --repeat=5      run each test 5 times, a native suite's cases too (it runs again in 4 more processes); names
#                   FLAKY / FAILING tests. With a --shard given by hand a native suite runs once ("NOTE native suites
#                   ran once (--shard)").
#   --seed=42       pin every house() test to seed 42
#   --strict-exit   also fail on Godot's own end-of-process leak report (reported as a NOTE by default)
#   --report=FILE   also write the run's merged report (results, stray_logs) to FILE (the in-game browser's Run all)
#   --no-lint       skip the lint that runs first (tools/lint.sh, ~14 s: unused variables, integer division, shadowed
#                   names ... the warnings of the editor's Debugger > Errors tab, the project lint rules, gdstyle). Any
#                   finding fails the run before a single test starts. Not run for --list or --self-test, nor when
#                   the sources are unchanged since the last clean lint (fingerprint kept in $TMPDIR; the lint of
#                   --changed --staged never records one).
# Instruction counter (tools/frame_counter/, a Mac only): a perf frame guard is judged on main-thread instructions per
# frame (perf-instructions.md).
#   Before a headless process that holds perf tests starts (the lone run, the perf phase, a --repeat rerun of a native
#   perf suite, an own-process run, a --base run), the wrapper builds the counter (tools/frame_counter/build.sh: a no-op
#   when current) and hands the process its extension. A failed build is said on stderr, and the perf guards of that
#   process fail naming it. A run with no perf test builds nothing (filter words: a current build is handed over without
#   asking whether they list a perf test, which takes an engine start). Windowed (--windowed, --shots) and off the Mac it
#   is never built or handed over, and a guard says `no counts (<reason>)`, as in a run this wrapper did not start.
#   What the caller's environment holds for the counter reaches no engine.
# Fight fingerprint
#   GAME_TEST_FINGERPRINT_DIR=DIR   every engine process of the run (shards, --base, --repeat's reruns) writes the five
#                   match guards' fight fingerprints to DIR, `<test id with / as __>.fp` (tests/_perf/fight_fingerprint.gd;
#                   the format: perf-fingerprint.md of the domain-testing skill). Made absolute here (--base runs in another
#                   checkout) and created; unset, no guard records anything.
# Not here: --play <words> (play one test or sandbox in the runner) is the runner's own flag; this wrapper only runs
# batches, so it refuses --play and prints the command that launches the runner. Any other flag not listed above, or
# several flags quoted into one argument, exits 2 with `unknown flag: <arg>` and these usage lines.
# Every run ends with a `Slowest:` line (wall-clock ms per test).
# A failed test prints its final actor state and a `bundle:` path to a JSON with its event log,
# state and traces. Each invocation gets its own engine log, report and bundles in a fresh temp dir
# (printed as `Report:` / `bundle:`), so concurrent runs and a running game never share files. gdUnit's JUnit and
# HTML reports land in that dir too (gdunit/report_1/results.xml, index.html), and its own console, which the
# printed output leaves out, in gdunit.txt.
set -euo pipefail
TOOLS="$(cd "$(dirname "$0")" && pwd)"   # this wrapper's tools/, whichever checkout (a --base worktree) it runs in
cd "$TOOLS/.."
source "$TOOLS/setup/lib.sh"
fe_use_python || exit $?
exec 3>&2   # the run's own stderr: a shard's output is held back, but its wait for a slot is said at once (fd 3)
# Every engine process runs with the dev command server off (over any port the caller set): a test run never drives
# it, and a port another worktree's game or run holds would otherwise fail the run on its "failed to listen" warning.
export GODOT_CMD_PORT=off
# The instruction counter reaches a process from counter_handover alone (tests/_perf/instruction_counter.gd reads it),
# the word that its quiet gate got a quiet machine from perf_run alone (tests/_perf/perf_probe.gd reads it).
unset FE_FRAME_COUNTER FE_FRAME_COUNTER_FAILED FE_PERF_QUIET
# The fight fingerprint's directory (tests/_perf/fight_fingerprint.gd) reaches every engine process as an absolute path: a
# --base run's engine runs in another checkout, a relative one would land inside it.
if [[ -n "${GAME_TEST_FINGERPRINT_DIR:-}" ]]; then
  GAME_TEST_FINGERPRINT_DIR=$("$PYTHON" -c 'import os, sys; print(os.path.abspath(sys.argv[1]))' "$GAME_TEST_FINGERPRINT_DIR")
  export GAME_TEST_FINGERPRINT_DIR
  mkdir -p "$GAME_TEST_FINGERPRINT_DIR"
fi
fe_use_godot || exit $?
# --require-von and --record-von fail when no Von server is live, so a machine whose Von cannot start is told so before any
# engine starts: the boot script's own check names what is missing (no venv, its base Python gone, von-sdk or the weights
# missing, `von --version` failing) and the bootstrap command that fixes it for this OS (Windows: bootstrap.ps1, though this
# runs in Git Bash). With GAME_TEST_VON_PORT the launcher only probes that port and never starts a server: nothing to check.
if [[ -z "${GAME_TEST_VON_PORT:-}" ]]; then
  for a in "$@"; do
    case "$a" in --require-von|--record-von)
      von_cause=$(bash "$TOOLS/von/boot.sh" --check 2>&1 >/dev/null) || {
        echo "${a}: no test ran, the Von decision server cannot start on this machine." >&2
        echo "$von_cause" >&2
        exit 1
      }
      break ;;
    esac
  done
fi

# One cleanup for every way out (an exit, ^C, a kill: the signal first ends the processes this run started): this run's
# note file and, for --base, its temporary worktree.
# This run's own pid as the process table tools/godot_slot.py reads it names it: Git Bash's $$ is an MSYS pid, and the
# Windows pid (the one a child's parent pid is) is in /proc/$$/winpid. godot_slot's --ancestor wants that one, or `stop` ends
# nothing of this run and the busy count takes its own engines for another run's.
SELF_PID=$$
if [[ -r /proc/$$/winpid ]]; then SELF_PID=$(</proc/$$/winpid); fi
LIVE="$PWD"
BASE=""         # --base=REV
BASE_TREE=""    # the directory holding --base's worktree, once made
cleanup() {
  rm -f "${VON_SKIPPED:-}"
  if [[ -n "$BASE_TREE" ]]; then
    cd "$LIVE"
    git worktree remove --force "$BASE_TREE/checkout" >/dev/null 2>&1 || true
    rm -rf "$BASE_TREE"
  fi
}
trap cleanup EXIT
# A signal to this wrapper ends what it started (the shards, the engine of a foreground run, a --base run, the quiet
# gate), then exits through the cleanup above. bash runs a trap only when its foreground command ends: those are run
# through bg_wait, whose `wait` the signal interrupts at once.
interrupted() {
  "$PYTHON" "$TOOLS/godot_slot.py" stop --ancestor=$SELF_PID 2>/dev/null || true
  exit "$1"
}
trap 'interrupted 130' INT
trap 'interrupted 143' TERM
bg_wait() { "$@" & wait $!; }

# --base=REV: this run happens in a worktree of REV (git worktree add in $TMPDIR) whose tests/ is the working tree's, so
# a test, edited or new, runs against the code it was written for. Only the engine runs there: the working tree is
# never written, the worktree goes with the run, and the report and the measured times of the checkout are left alone.
refuse_base() { echo "--base=$BASE: $1" >&2; exit 2; }
decimal() { echo $((10#$1)); }   # the number $1 digits spell: a leading zero is no octal
BASE_GIVEN=0
for a in "$@"; do case "$a" in --base=*) BASE="${a#--base=}"; BASE_GIVEN=1 ;; esac; done
if [[ $BASE_GIVEN -eq 1 ]]; then
  [[ -n "$BASE" ]] || refuse_base "unknown revision (none given)"
  for a in "$@"; do
    case "$a" in
      --changed|--changed=*|--staged) refuse_base "--changed and --staged are refused (given $a): a run on the base runs the selection it is given" ;;
      --jobs=*) [[ "${a#--jobs=}" =~ ^[0-9]+$ && "$(decimal "${a#--jobs=}")" -gt 1 ]] && refuse_base "$a is refused: a run on the base is one process (--jobs=1 or auto)" ;;
    esac
  done
  base_sha=$(git rev-parse --verify --quiet "$BASE^{commit}") || refuse_base "unknown revision"
fi

# Per-checkout state kept in $TMPDIR: the previous run's merged report (for --failed), the measured wall-clock
# ms per test (what --shard balances the parallel processes by) and the fingerprint of the last clean lint.
KEY=$(printf %s "$LIVE" | fe_hash | cut -c1-8)
LAST="${TMPDIR:-/tmp}/example_godot_last_report_$KEY.json"
LAST_OUT="$LAST"   # where a run writes its merged report
COSTS="${TMPDIR:-/tmp}/example_godot_costs_$KEY.json"
LINT_OK="${TMPDIR:-/tmp}/example_godot_lint_ok_$KEY.txt"
VON_SKIPPED=$(mktemp "${TMPDIR:-/tmp}/game_tests_von_skipped.XXXXXX")   # this run's skipped Von tests (note_von_skips)

HEADLESS=--headless
NOVSYNC=
WINDOWED=0
STRICT=
JOBS=
CHANGED=0
STAGED=0
REF_GIVEN=0     # --changed=<ref>: the files and spec paragraphs changed since the merge-base of <ref> and HEAD
CHANGED_REF=""
CHANGED_BASE="" # that merge-base, once <ref> has passed its checks
LINT=1
SKIP=""   # --skip-domain=a,b (every one given, joined), also forwarded to the runner
QUIET_GATE=0   # --quiet[=MINUTES]: wait for a quiet machine before the perf tests' process starts
QUIET_MIN=""
LOADED_RUN=""  # 1 while the process about to start gave up waiting for a quiet machine: its results are marked loaded
# The flags forwarded to the batch as given (scenes/testing/test_batch.gd reads them; `=` ones take a value), and the
# ones the wrapper gives it itself, never from the command line. Any other `--` argument, or a `--` argument holding a
# space (two flags quoted into one), is refused: the batch would drop it and run everything.
# tools/tests/test_run_tests_flags.py checks that every flag the batch reads is in one of the two lists.
BATCH_FLAGS=(--domain= --id= --skip-domain= --repeat= --seed= --shard= --list --self-test --include-von --require-von
  --record-von --summary --verbose --json --shots --fail-fast)
WRAPPER_FLAGS=(--out= --costs= --failed= --skip-own-process)
batch_flag() {
  local f
  [[ "$1" == *[[:space:]]* ]] && return 1
  for f in "${BATCH_FLAGS[@]}"; do
    if [[ "$f" == *= ]]; then [[ "$1" == "$f"?* ]] && return 0
    else [[ "$1" == "$f" ]] && return 0; fi
  done
  return 1
}
export RUN_TESTS_REPORT_TO=""   # --report=FILE (save_reports writes the merged report there too)
args=()
for a in "$@"; do
  case "$a" in
    --shots) HEADLESS=; args+=("$a") ;;
    --windowed) HEADLESS=; NOVSYNC=--disable-vsync; WINDOWED=1 ;;
    --play)
      echo "--play is the test runner's own flag; this wrapper only runs batches (and they never see sandboxes). Launch the runner:" >&2
      echo "  \"\$GODOT\" --path . res://scenes/testing/test_runner.tscn -- --play <words>" >&2
      exit 2 ;;
    --strict-exit) STRICT=--strict-exit ;;
    --report=*) RUN_TESTS_REPORT_TO="${a#--report=}" ;;
    --base=*) LINT=0 ;;   # a run on the base: one process (jobs_for), no lint
    --jobs=*) JOBS="${a#--jobs=}" ;;
    --changed) CHANGED=1 ;;
    --changed=*) CHANGED=1; REF_GIVEN=1; CHANGED_REF="${a#--changed=}" ;;
    --staged) STAGED=1 ;;
    --no-lint) LINT=0 ;;
    --skip-domain=*) SKIP="${SKIP:+$SKIP,}${a#--skip-domain=}"; args+=("$a") ;;
    --quiet) QUIET_GATE=1 ;;
    --quiet=*)
      QUIET_MIN="${a#--quiet=}"
      [[ "$QUIET_MIN" =~ ^[0-9]+([.][0-9]+)?$ ]] || { echo "--quiet wants a number of minutes (--quiet or --quiet=MINUTES)" >&2; exit 2; }
      QUIET_GATE=1 ;;
    --failed)
      [[ -f "$LAST" ]] || { echo "No previous run of this checkout to take failures from." >&2; exit 2; }
      # 0: a failed test to rerun; 1: none; 3: the report cannot be read.
      "$PYTHON" -c 'import json, sys
try:
    results = json.load(open(sys.argv[1])).get("results", [])
except (OSError, ValueError, AttributeError):
    sys.exit(3)
sys.exit(0 if any(r.get("status") in ("FAIL", "TIMEOUT") for r in results) else 1)' "$LAST" && found=0 || found=$?
      case $found in
        0) args+=("--failed=$LAST") ;;
        1) echo "no failed test in the last report: nothing to rerun"; exit 0 ;;
        *) echo "--failed: cannot read the last report ($LAST); run the tests again to write a new one." >&2; exit 2 ;;
      esac ;;
    --*)
      batch_flag "$a" || {
        echo "unknown flag: $a" >&2
        sed -n '/^# Selecting tests/,/^# Not here:/{/^# Not here:/d;s/^# \{0,1\}//;p;}' "$TOOLS/run_tests.sh" >&2
        exit 2
      }
      args+=("$a") ;;
    *) args+=("$a") ;;
  esac
done
[[ $STAGED -eq 1 && $CHANGED -eq 0 ]] && { echo "--staged goes with --changed (--changed --staged)" >&2; exit 2; }
# --changed=<ref>: refused (exit 2, a reason line) before any lint or engine process, with --staged (the index is not a
# change since a revision) and for a <ref> that names no commit or shares no history with HEAD.
if [[ $REF_GIVEN -eq 1 ]]; then
  [[ $STAGED -eq 1 ]] && { echo "--changed=$CHANGED_REF --staged: refused, the index is no change since a revision (--changed --staged is what the commit holds)" >&2; exit 2; }
  ref_sha=$(git rev-parse --verify --quiet "$CHANGED_REF^{commit}") \
    || { echo "--changed=$CHANGED_REF: unknown revision (refused)" >&2; exit 2; }
  CHANGED_BASE=$(git merge-base "$ref_sha" HEAD 2>/dev/null) \
    || { echo "--changed=$CHANGED_REF: no common history with HEAD (refused)" >&2; exit 2; }
fi
# --jobs=N|auto is explicit; without it a run of the whole suite uses auto and a selection (words, --id,
# --domain, --failed, --repeat, --list ...) one process, since a process costs ~3 s to start and a few tests
# do not repay it. Resolved per run() call in `jobs_for`.
JOBS_EXPLICIT=0
[[ -n "$JOBS" ]] && JOBS_EXPLICIT=1
# The processes `auto` stands for: the free Godot slots (tools/godot_slot.py; the pool is half the machine's cores), at
# least one. Asked per run: the slots other runs hold change while this one goes on.
auto_jobs() {
  local free
  free=$("$PYTHON" "$TOOLS/godot_slot.py" free)
  echo $(( free < 1 ? 1 : free ))
}
if [[ $JOBS_EXPLICIT -eq 1 && "$JOBS" != "auto" ]]; then
  [[ "$JOBS" =~ ^[0-9]+$ && "$(decimal "$JOBS")" -ge 1 ]] || { echo "--jobs wants a number or auto" >&2; exit 2; }
  JOBS=$(decimal "$JOBS")
fi
# GAME_TEST_JOBS=N caps the jobs of every run in a process tree (auto and --jobs=N alike; the smaller wins), so a
# caller (an agent, a script running this one) bounds the processes below it.
if [[ -n "${GAME_TEST_JOBS:-}" ]]; then
  [[ "$GAME_TEST_JOBS" =~ ^[0-9]+$ && "$(decimal "$GAME_TEST_JOBS")" -ge 1 ]] || { echo "GAME_TEST_JOBS wants a number" >&2; exit 2; }
  GAME_TEST_JOBS=$(decimal "$GAME_TEST_JOBS")
fi

# --base: the worktree of REV, made once every flag has passed (a refused run builds and imports nothing). Its
# tests/ is the working tree's, so a test, edited or new, runs against the code it was written for.
if [[ $BASE_GIVEN -eq 1 ]]; then
  BASE_TREE=$(mktemp -d "${TMPDIR:-/tmp}/run_tests_base.XXXXXX")
  git worktree add --detach --quiet "$BASE_TREE/checkout" "$base_sha" || refuse_base "cannot make a worktree of $base_sha"
  rm -rf "$BASE_TREE/checkout/tests"
  cp -R "$LIVE/tests" "$BASE_TREE/checkout/tests"   # the .uid files and the helper folders with it
  cd "$BASE_TREE/checkout"
  echo "== on base $BASE ($(git rev-parse --short "$base_sha")) =="
  LAST_OUT="$BASE_TREE/last_report.json"   # --failed still reads the checkout's: a run on the base replaces nothing of it
  COSTS="$BASE_TREE/costs.json"
fi

# A fresh checkout has no import cache (.godot/ is untracked): without the class cache every test script
# fails to parse and the runner hangs instead of failing, so import first.
if [[ ! -f .godot/global_script_class_cache.cfg ]]; then
  echo "importing the project (first run in this checkout)..." >&2
  # --mute, not a redirect: on Windows the wait for a slot is said on stderr.
  bg_wait "$PYTHON" "$TOOLS/godot_slot.py" run --notice-fd=3 --mute -- "$GODOT" --headless --path . --import || true
fi

# The domains the selection args name with --domain (comma list, every flag joined), "" for none.
domains_of() {
  local x d=""
  for x in "$@"; do case "$x" in --domain=*) d="$d,${x#--domain=}" ;; esac; done
  echo "${d#,}"
}

# The number of processes for a run() with these arguments (the selection args it was called with + the global ones),
# capped by GAME_TEST_JOBS. A selection of the perf domain alone is one process: perf runs alone, so sharding it buys nothing.
jobs_for() {
  local n d
  [[ -n "$BASE_TREE" ]] && { echo 1; return; }   # a run on the base is one process, whatever --jobs says (auto included)
  d=$(domains_of "$@")
  if [[ -n "$d" && -z "$(echo "$d" | tr ',' '\n' | grep -vx perf || true)" ]]; then echo 1; return; fi
  n=$(jobs_wanted "$@")
  if [[ -n "${GAME_TEST_JOBS:-}" && $n -gt $GAME_TEST_JOBS ]]; then n=$GAME_TEST_JOBS; fi
  echo "$n"
}
jobs_wanted() {
  local x ids="" n want
  [[ $WINDOWED -eq 1 ]] && { echo 1; return; }  # one window, and no shard competing with what it measures
  if [[ $JOBS_EXPLICIT -eq 1 ]]; then
    want=$JOBS
    [[ "$JOBS" == "auto" ]] && want=$(auto_jobs)
    # No more processes than there are tests when the selection is a list of ids (every --id given).
    for x in "$@"; do
      case "$x" in --id=*) ids="$ids,${x#--id=}" ;; esac
    done
    n=$(echo "$ids" | tr ',' '\n' | grep -c . || true)
    if [[ $n -ge 1 && $n -lt $want ]]; then echo "$n"; return; fi
    echo "$want"; return
  fi
  for x in "$@"; do
    case "$x" in
      --*) case "$x" in --id=*|--domain=*|--failed=*|--shots|--list|--self-test|--repeat=*) echo 1; return ;; esac ;;
      *) echo 1; return ;;  # a filter word
    esac
  done
  auto_jobs
}

# The suites (res:// paths) a run with these selection args can find its tests in, one per line, for gdUnit's `-a`:
# the harness suite for --self-test; else every suite in tests/ outside the helper folders, narrowed by the paths the
# selection names (--domain, --skip-domain, the folders of --id and --failed's ids). Which tests run is decided by the
# suites themselves (test_batch.gd); this only spares gdUnit loading suites that cannot hold one.
suites_for() {
  "$PYTHON" - "$@" <<'EOF'
import json, os, sys
from pathlib import Path
opts, flags = {}, set()
for a in sys.argv[1:]:
    if a.startswith("--"):
        k, eq, v = a.partition("=")
        (opts.setdefault(k, []).append(v)) if eq else flags.add(k)
def csv(k):
    return [x.strip() for v in opts.get(k, []) for x in v.split(",") if x.strip()]
def domain(path):
    parts = path.relative_to("tests").parts
    return parts[0] if len(parts) > 1 else "general"
suites = sorted(Path("tests").rglob("*_suite.gd"))
if "--self-test" in flags:
    picked = [s for s in suites if domain(s) == "_harness"]
else:
    picked = [s for s in suites if not domain(s).startswith("_") and domain(s) not in csv("--skip-domain")]
    if csv("--domain"):
        picked = [s for s in picked if domain(s) in csv("--domain")]
    ids = csv("--id")
    for report in opts.get("--failed", []):
        try:
            ids += [r["id"] for r in json.load(open(report)).get("results", []) if r.get("status") in ("FAIL", "TIMEOUT")]
        except Exception:
            pass
    if ids or "--failed" in opts:
        # A catalog test is in its folder's wrapper suite; a native suite is named by its id or one of its cases'.
        want = set()
        for i in ids:
            want.add(Path("tests", i.split("::")[0] + ".gd"))
            folder = os.path.dirname(i)
            want.add(Path("tests", folder, os.path.basename(folder) + "_suite.gd"))
        picked = [s for s in picked if s in want]
print("\n".join("res://" + s.as_posix() for s in picked))
EOF
}

# gdUnit's own console (its banner, suite and case lines, statistics: coloured with CSI codes, a multi-line message
# coloured over several lines) left out of what a run prints, so it reads as it always has: the verdict lines, the
# summary, the game's log under --verbose. Line by line, as it comes: a line in CSI colour is gdUnit's, and so is each
# line while a colour it opened is still open; what follows the last reset of a line whose coloured part is blank
# (gdUnit's console leaves a coloured blank before the next line) is ours. Plain lines gdUnit prints are named.
CONSOLE_FILTER=$(cat <<'EOF'
import re, sys
CSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
GDUNIT = re.compile(r"^(-{20,}|GdUnit4 Comandline Tool|Disabled fail fast!|Set report history count to |Set write reports to |"
                    r"Headless mode is ignored by option |Please note that tests that use UI interaction |"
                    r"Godot 'InputEvents' are not transported |have no effect in the test!|Finallize \.\. done|"
                    r"Scanning for test suites in:|No test cases found, abort test run!)")
open_colour = False
for raw in sys.stdin:
    line = raw.rstrip("\n")
    codes = list(CSI.finditer(line))
    if codes:
        open_colour = codes[-1].group() not in ("\x1b[0m", "\x1b[m")
        tail = line[codes[-1].end():]
        if open_colour or not tail.strip() or CSI.sub("", line[:codes[-1].start()]).strip():
            continue
        line = tail
    elif open_colour or not line.strip() or GDUNIT.match(line):
        continue
    print(line, flush=True)
EOF
)

# Start one gdUnit process writing its log/report/bundles to $1 (a fresh dir); the selection args follow. Its console
# goes whole to $1/gdunit.txt and, filtered (CONSOLE_FILTER), to stdout; the engine's stderr passes as it is. Its
# reports go to $1/gdunit (-rd is resolved under res://, so the dir is named relative to the project). The suites are
# the selection's (suites_for), or those ONLY_SUITES names (res:// paths, one per line: a --repeat's native reruns).
# Returns the run's verdict from $1/report.json (1 on a FAIL / TIMEOUT or a line logged outside any test), and 1 when
# gdUnit crashed (an exit code other than its 0 / 100 failures / 101 orphans).
ONLY_SUITES=""
godot_run() {
  local out="$1"; shift
  local rel suites=() s code
  rel=$("$PYTHON" -c 'import os, sys; print(os.path.relpath(sys.argv[1]))' "$out")
  while IFS= read -r s; do [[ -n "$s" ]] && suites+=(-a "$s"); done < <(
    if [[ -n "$ONLY_SUITES" ]]; then echo "$ONLY_SUITES"; else suites_for "$@"; fi)
  set +e
  "$PYTHON" "$TOOLS/godot_slot.py" run --notice-fd=3 -- "$GODOT" $HEADLESS $NOVSYNC --path . --fixed-fps 60 --log-file "$out/godot.log" \
    -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -c -rc 1 -rd "res://$rel/gdunit" \
    ${suites[@]+"${suites[@]}"} -- --out="$out" "$@" | tee "$out/gdunit.txt" | "$PYTHON" -u -c "$CONSOLE_FILTER" \
    | "$PYTHON" "$TOOLS/godot_slot.py" annotate --ancestor=$SELF_PID $(busy_args) ${LOADED_RUN:+--loaded}
  code=${PIPESTATUS[0]}
  set -e
  if [[ $code -ne 0 && $code -ne 100 && $code -ne 101 ]]; then
    echo "gdUnit exited with $code: the run crashed (its console: $out/gdunit.txt)"
    return 1
  fi
  if [[ ! -f "$out/report.json" ]] && grep -q "No test cases found" "$out/gdunit.txt"; then
    # gdUnit runs no session, so no suite and no hook, when the selection holds no test: an empty run.
    echo '{"results": [], "stray_logs": [], "log_end": 0}' > "$out/report.json"
    echo "0 passed, 0 failed, 0 timed out, 0 skipped, 0 gap" | "$PYTHON" "$TOOLS/godot_slot.py" annotate --ancestor=$SELF_PID $(busy_args)
    echo "Report: $out/report.json"
  fi
  [[ -n "$LOADED_RUN" ]] && mark_loaded "$out"
  verdict "$out"
}

# Marks every result of the report.json in dir $1 `"loaded": true`: the process ran without the quiet machine it waited for.
mark_loaded() {
  "$PYTHON" - "$1/report.json" <<'EOF'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
for r in data.get("results", []):
    r["loaded"] = True
json.dump(data, open(sys.argv[1], "w"), indent=2)
EOF
}

# The verdict of the run that wrote $1/report.json: 1 when a test FAILED or TIMED OUT or a line was logged outside
# any test, 0 otherwise (and when there is no report, which scan_log reports).
verdict() {
  "$PYTHON" - "$1/report.json" <<'EOF'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
bad = any(r.get("status") in ("FAIL", "TIMEOUT") for r in data.get("results", [])) or bool(data.get("stray_logs"))
sys.exit(1 if bad else 0)
EOF
}

# Whether the runs that wrote the dirs given held no test at all, catalog or native: every one wrote a report and none
# has a result (a single empty shard is not an empty selection; a run that wrote no report is scan_log's to fail).
no_test() {
  "$PYTHON" - "$@" <<'EOF'
import json, os, sys
try:
    sys.exit(1 if any(json.load(open(os.path.join(d, "report.json"))).get("results") for d in sys.argv[1:]) else 0)
except Exception:
    sys.exit(1)
EOF
}

# The line a run whose selection held no test ends on (it then exits 1), naming the selection: the args given.
no_test_matched() {
  echo "no test matched the selection: ${*:-the whole suite}"
}

# `--list [words]`: the tests a run with these args would select, one line each, and nothing run
# (scenes/testing/test_list.gd); it writes no report, so its whole log is scanned.
godot_list() {
  local out="$1"; shift
  "$PYTHON" "$TOOLS/godot_slot.py" run --notice-fd=3 -- "$GODOT" --headless --path . --log-file "$out/godot.log" -s res://scenes/testing/test_list.gd -- --out="$out" "$@"
}

# Merge the report.json of each dir given into $LAST (what --failed reads) and fold each test's wall-clock ms into
# $COSTS (what --shard balances the processes by: the mean of the old and the new measurement; a skip or a timeout
# says nothing about how long a test takes). With TALLY=1 it first prints the FLAKY / FAILING lines of the merged run
# (a test that passed some of its runs / none), as each process prints its own; with SLOWEST=1 the five slowest tests.
save_reports() {
  "$PYTHON" - "$LAST_OUT" "$COSTS" "${SLOWEST:-0}" "${TALLY:-0}" "$@" <<'EOF'
import json, os, sys
last, costs_path, slowest, tally = sys.argv[1], sys.argv[2], sys.argv[3] == "1", sys.argv[4] == "1"
results, stray = [], []
for d in sys.argv[5:]:
    try:
        data = json.load(open(os.path.join(d, "report.json")))
    except Exception:
        continue
    results += data.get("results", [])
    stray += data.get("stray_logs", [])
if tally:
    runs = {}
    for r in results:
        if r.get("status") != "SKIPPED":
            runs.setdefault(r["id"], []).append(r.get("status") in ("PASS", "GAP"))
    for test_id, passes in runs.items():
        if not all(passes):
            print("%s  %d/%d passed  %s" % ("FLAKY  " if any(passes) else "FAILING", sum(passes), len(passes), test_id))
if results or stray:
    json.dump({"results": results, "stray_logs": stray}, open(last, "w"))
if os.environ.get("RUN_TESTS_REPORT_TO"):
    json.dump({"results": results, "stray_logs": stray}, open(os.environ["RUN_TESTS_REPORT_TO"], "w"))
fresh = {}
for r in results:
    if r.get("status") in ("PASS", "FAIL", "GAP") and r.get("wall_ms", 0) > 0:
        fresh.setdefault(r["id"], []).append(r["wall_ms"])
if fresh:
    try:
        costs = json.load(open(costs_path))
    except Exception:
        costs = {}
    for test_id, ms in fresh.items():
        if "::" in test_id:
            continue  # a native suite's case: it is never dealt out to a shard (they all run in the first)
        mean = sum(ms) / len(ms)
        costs[test_id] = mean if test_id not in costs else (costs[test_id] + mean) / 2
    json.dump(costs, open(costs_path + ".tmp", "w"))
    os.replace(costs_path + ".tmp", costs_path)
if slowest and len(fresh) > 1:
    top = sorted(((sum(v) / len(v), k) for k, v in fresh.items()), reverse=True)[:5]
    print("Slowest: " + ", ".join("%s %d ms" % (k, ms) for ms, k in top))
EOF
}

# Check the engine log of the process that wrote into dir $1 for errors and warnings the runner did not
# judge: from the byte offset it reports as `log_end` (shutdown), or from the start when it wrote no report
# (--list, a crash, a start-up failure). Prints what it finds; returns non-zero on any.
scan_log() {
  local dir="$1" listing="$2" from=0 bad=0
  if [[ -f "$dir/report.json" ]]; then
    from=$("$PYTHON" -c 'import json,sys; print(int(json.load(open(sys.argv[1])).get("log_end", 0)))' "$dir/report.json" 2>/dev/null || echo 0)
  elif [[ "$listing" -eq 0 ]]; then
    echo "Logged outside any test: the runner wrote no report (it crashed or stopped early) in $dir"
    bad=1
  fi
  "$PYTHON" "$TOOLS/scan_godot_log.py" "$dir/godot.log" --from="$from" $STRICT || bad=1
  return $bad
}

# Whether the report $1 (what --failed reads) holds a perf test that FAILED or TIMED OUT.
failed_perf() {
  "$PYTHON" - "$1" <<'EOF'
import json, sys
try:
    results = json.load(open(sys.argv[1])).get("results", [])
except Exception:
    sys.exit(1)
sys.exit(0 if any(r.get("id", "").startswith("perf/") and r.get("status") in ("FAIL", "TIMEOUT") for r in results) else 1)
EOF
}

# Whether a run with these selection args holds perf tests (a sharded run runs them after its shards, alone): perf is
# neither skipped nor left out of the --domain / --id / --failed selection, and tests/perf holds a test.
perf_selected() {
  local x d ids="" failed="" skip=""
  for x in "$@"; do
    case "$x" in
      --id=*) ids="$ids,${x#--id=}" ;;
      --failed=*) failed="${x#--failed=}" ;;
      --skip-domain=*) skip="$skip,${x#--skip-domain=}" ;;
      --self-test) return 1 ;;   # the harness suite holds no perf test
    esac
  done
  d=$(domains_of "$@")
  [[ ",$skip," == *",perf,"* ]] && return 1
  [[ -n "$d" && ",$d," != *",perf,"* ]] && return 1
  [[ -n "$ids" && ",$ids" != *",perf/"* ]] && return 1
  [[ -n "$failed" && -z "$ids" ]] && ! failed_perf "$failed" && return 1
  [[ -n "$(find tests/perf \( -name '*_test.gd' -o -name '*_suite.gd' \) 2>/dev/null | head -1)" ]]
}

# Whether the selection args hold a filter word (an argument that is not a flag).
has_words() {
  local x
  for x in "$@"; do [[ "$x" != --* ]] && return 0; done
  return 1
}

# Whether the batch lists a perf test for these selection args: its own `--list` over them narrowed to the perf domain
# (one engine process, a slot; the filter words are matched by the batch, which alone knows each test's name and tags).
# The answer is kept for the next call with the same args, which the perf phase and its quiet gate both make. An engine
# that does not answer counts as listing one: the perf tests are then held back and gated, never run loaded by mistake.
PROBED_FOR=""
PROBED_LISTS=0
lists_perf() {
  local x probe=() out n
  for x in "$@"; do
    case "$x" in --domain=*|--shard=*|--list) ;; *) probe+=("$x") ;; esac
  done
  probe+=(--domain=perf)
  [[ "${probe[*]}" == "$PROBED_FOR" ]] && return $((1 - PROBED_LISTS))
  out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
  bg_wait godot_list "$out" "${probe[@]}" >"$out/list.txt" 2>&1 || true
  n=$(sed -n 's/^\([0-9][0-9]*\) test(s)$/\1/p' "$out/list.txt" | tail -1)
  rm -rf "$out"
  PROBED_FOR="${probe[*]}"
  PROBED_LISTS=1
  [[ "${n:-1}" -eq 0 ]] && PROBED_LISTS=0
  return $((1 - PROBED_LISTS))
}

# Whether a run with these selection args holds perf tests that are held back and gated: the static check (perf_selected)
# and, for filter words, that the batch lists one.
selection_has_perf() {
  perf_selected "$@" || return 1
  has_words "$@" && { lists_perf "$@"; return; }
  return 0
}

# Whether the process about to start holds perf tests: a rerun of native suites (ONLY_SUITES) when one of them is in
# tests/perf, else the selection args' selection_has_perf.
holds_perf() {
  if [[ -n "$ONLY_SUITES" ]]; then [[ "$ONLY_SUITES" == *res://tests/perf/* ]]; return; fi
  selection_has_perf "$@"
}

# perf_quiet.conf's busy_cpu and busy_sample_s as godot_slot.py's --busy-cpu and --busy-sample (what makes another Godot
# busy: the PERF lines count them as the gate does). A value the conf does not give is left out, the tool's own default
# applies, so an unreadable conf never costs a run its output; the quiet gate itself passes the raw values, as max_load.
busy_args() {
  local cpu sample
  cpu=$(sed -n 's/^busy_cpu=//p' "$TOOLS/perf_quiet.conf")
  sample=$(sed -n 's/^busy_sample_s=//p' "$TOOLS/perf_quiet.conf")
  echo "${cpu:+--busy-cpu=$cpu} ${sample:+--busy-sample=$sample}"
}

# --quiet: before a process that holds perf tests starts, wait for no other busy Godot and a 1-minute load under
# perf_quiet.conf's max_load (printing both each minute); after timeout_min minutes (--quiet=MINUTES) go ahead and leave
# LOADED_RUN set, which marks that process's results `loaded`. A gate that fails otherwise (an unreadable conf) ends the run.
quiet_gate() {
  [[ $QUIET_GATE -eq 1 ]] || return 0
  local max min cpu sample rc=0
  max=$(sed -n 's/^max_load=//p' "$TOOLS/perf_quiet.conf")
  min=${QUIET_MIN:-$(sed -n 's/^timeout_min=//p' "$TOOLS/perf_quiet.conf")}
  cpu=$(sed -n 's/^busy_cpu=//p' "$TOOLS/perf_quiet.conf")
  sample=$(sed -n 's/^busy_sample_s=//p' "$TOOLS/perf_quiet.conf")
  bg_wait "$PYTHON" "$TOOLS/godot_slot.py" quiet --ancestor=$SELF_PID --max-load="$max" --timeout-min="$min" \
    --busy-cpu="$cpu" --busy-sample="$sample" || rc=$?
  case $rc in
    0) ;;
    3) LOADED_RUN=1 ;;
    *) echo "quiet gate failed (godot_slot.py quiet exited $rc; tools/perf_quiet.conf max_load='$max' timeout_min='$min' busy_cpu='$cpu' busy_sample_s='$sample'): no test was run" >&2
       exit 2 ;;
  esac
}

# Hand the instruction counter to the process about to start with these selection args (the header's "Instruction
# counter"): FE_FRAME_COUNTER, the built extension to load, or FE_FRAME_COUNTER_FAILED, why it could not be built.
# GAME_TEST_FRAME_COUNTER=<.gdextension> is the tools tests' seam: handed over in place of a build, to any headless
# process started here, one holding no perf test too (a harness probe's).
counter_handover() {
  local built said why code=0
  unset FE_FRAME_COUNTER FE_FRAME_COUNTER_FAILED
  [[ -n "$HEADLESS" ]] || return 0
  if [[ -n "${GAME_TEST_FRAME_COUNTER:-}" ]]; then export FE_FRAME_COUNTER="$GAME_TEST_FRAME_COUNTER"; return 0; fi
  [[ "$(fe_os)" == macos ]] || return 0
  if [[ -z "$ONLY_SUITES" ]] && has_words "$@"; then
    if built=$(bash "$TOOLS/frame_counter/build.sh" --check 2>/dev/null); then export FE_FRAME_COUNTER="$built"; return 0; fi
  fi
  holds_perf "$@" || return 0
  said=$(mktemp "${TMPDIR:-/tmp}/game_tests_counter.XXXXXX")
  built=$(bash "$TOOLS/frame_counter/build.sh" 2>"$said") || code=$?
  cat "$said" >&2
  if [[ $code -eq 0 ]]; then
    export FE_FRAME_COUNTER="$built"
  else
    why=$(sed -n 's/^frame_counter: //p' "$said" | tail -1)
    export FE_FRAME_COUNTER_FAILED="${why:-tools/frame_counter/build.sh exited $code}"
  fi
  rm -f "$said"
}

# One foreground process, `bg_wait "$@"` (a runner function, its output dir, its selection args), behind the quiet gate
# when --quiet is given and the process holds perf tests (the selection args are the third argument on), and handed the
# instruction counter. The gate's `loaded` mark is for that process alone, and so is FE_PERF_QUIET, exported when the gate
# got a quiet machine. GAME_TEST_PERF_QUIET is the tools tests' seam: any process started here gets it, gate or none.
perf_run() {
  local rc=0
  counter_handover "${@:3}"
  if [[ $QUIET_GATE -eq 1 ]] && holds_perf "${@:3}"; then
    quiet_gate
    [[ -n "$LOADED_RUN" ]] || export FE_PERF_QUIET=1
  fi
  if [[ -n "${GAME_TEST_PERF_QUIET:-}" ]]; then export FE_PERF_QUIET=1; fi
  bg_wait "$@" || rc=$?
  unset FE_FRAME_COUNTER FE_FRAME_COUNTER_FAILED FE_PERF_QUIET
  LOADED_RUN=""
  return $rc
}

# A process's lines left out where several processes make one run (a sharded run, a --repeat with native suites):
# its banner, totals, FLAKY / FAILING lines and slowest list, printed once for every process together instead.
QUIET='^(Godot Engine|Godot [0-9]|Running [0-9]+ test|[0-9]+ passed, |Report: |Slowest: |FLAKY |FAILING |$)'
# What a lone process holds back of its own output when its own-process tests follow it: the same but the banner lines
# (the run then ends on the totals and `Report:` of every process together).
LONE_QUIET='^([0-9]+ passed, |Report: |Slowest: |FLAKY |FAILING )'

# One gdUnit process (godot_run) in dir $1, its lines printed as they come but the QUIET ones (all of them kept in
# $1/stdout.txt), then its log's scan (scan_log); returns 1 when either fails.
live_run() {
  local out="$1" code
  set +e
  godot_run "$@" 2>&1 | tee "$out/stdout.txt" | grep --line-buffered -Ev "${LIVE_QUIET:-$QUIET}"
  code=${PIPESTATUS[0]}
  set -e
  scan_log "$out" 0 || code=1
  return $code
}

# Writes the results and stray logs of the report.json of every dir after the first into the first's report.json, so
# the `Report:` path of a run holds the results of all its processes.
merge_reports_into() {
  "$PYTHON" - "$@" <<'EOF'
import json, os, sys
first = os.path.join(sys.argv[1], "report.json")
try:
    merged = json.load(open(first))
except Exception:
    merged = {"results": [], "stray_logs": []}
for d in sys.argv[2:]:
    try:
        data = json.load(open(os.path.join(d, "report.json")))
    except Exception:
        continue
    merged.setdefault("results", []).extend(data.get("results", []))
    merged.setdefault("stray_logs", []).extend(data.get("stray_logs", []))
json.dump(merged, open(first, "w"))
EOF
}

# The native suites met by the runs that wrote the dirs given (their records' `<suite id>::<case>` ids), as res://
# paths, one per line.
native_suites_met() {
  "$PYTHON" - "$@" <<'EOF'
import json, os, sys
seen = []
for d in sys.argv[1:]:
    try:
        results = json.load(open(os.path.join(d, "report.json"))).get("results", [])
    except Exception:
        continue
    for r in results:
        suite = "res://tests/" + r["id"].split("::")[0] + ".gd"
        if "::" in r["id"] and suite not in seen:
            seen.append(suite)
print("\n".join(seen))
EOF
}

# The Von tests the runs that wrote the dirs given skipped (the records the batch marked `"von": true`, as the totals
# line counts them), appended to $VON_SKIPPED as one JSON `[domain, id]` line each for --changed's closing NOTE.
note_von_skips() {
  "$PYTHON" - "$VON_SKIPPED" "$@" <<'EOF'
import json, os, sys
with open(sys.argv[1], "a") as out:
    for d in sys.argv[2:]:
        try:
            results = json.load(open(os.path.join(d, "report.json"))).get("results", [])
        except Exception:
            continue
        for r in results:
            if r.get("status") == "SKIPPED" and r.get("von"):
                out.write(json.dumps([r.get("domain", ""), r["id"]]) + "\n")
EOF
}

# The closing NOTE of --changed: the Von tests the runs skipped (live-only: they need the server) are run by
# --require-von on their domains.
von_note() {
  "$PYTHON" - "$VON_SKIPPED" <<'EOF'
import json, sys
live = {}
for line in open(sys.argv[1]):
    domain, test_id = json.loads(line)
    live[test_id] = domain
if live:
    domains = sorted({d for d in live.values() if d})
    print("NOTE %d Von test(s) in the changed domains were not run: tools/run_tests.sh --domain=%s --require-von"
          % (len(live), ",".join(domains)))
EOF
}

# The machine's 1-minute load average (uptime's first figure). Windows has no load average and Git Bash no uptime: 0.00,
# as tools/godot_slot.py reports it there.
load_1min() {
  if command -v uptime >/dev/null 2>&1; then
    LC_ALL=C uptime | sed -E 's/.*load averages?: *([0-9.]+).*/\1/'
  else
    echo 0.00
  fi
}

# The line before a run's first test: the 1-minute load and how many of the pool's Godot slots other runs hold.
run_header() {
  local taken size
  read -r taken size < <("$PYTHON" "$TOOLS/godot_slot.py" status)
  echo "load $(load_1min), $taken of $size Godot slots taken"
}

# The one totals line of the processes whose output is in the files given: every `N passed, ...` line summed field by
# field, the skips that need Von (as each process names them) summed too, then $1
# (the shard count) and the 1-minute load.
merged_totals() {
  local shards="$1"; shift
  "$PYTHON" - "$shards" "$(load_1min)" "$@" <<'EOF'
import re, sys
LINE = re.compile(r"^(\d+) passed, (\d+) failed, (\d+) timed out, (\d+) skipped"
                  r"(?: \((\d+) need Von, not run: --require-von\))?, (\d+) gap")
total = dict.fromkeys(("passed", "failed", "timed out", "skipped", "von", "gap"), 0)
for path in sys.argv[3:]:
    for line in open(path, errors="replace"):
        m = LINE.match(line)
        if m:
            for key, value in zip(total, m.groups()):
                total[key] += int(value or 0)
need = " (%d need Von, not run: --require-von)" % total["von"] if total["von"] else ""
print("%d passed, %d failed, %d timed out, %d skipped%s, %d gap%s  load %s" % (
    total["passed"], total["failed"], total["timed out"], total["skipped"], need, total["gap"], sys.argv[1], sys.argv[2]))
EOF
}

# The ids the runs that wrote the dirs given deferred (`--skip-own-process`: the batch lists the selected `own_process`
# tests in <dir>/own_process.txt instead of running them), one per line, each once.
own_deferred() {
  local d
  for d in "$@"; do cat "$d/own_process.txt" 2>/dev/null || true; done | sort -u | grep . || true
}

# The args of a run's own-process tests: the run's, less what selects tests or repeats them (each such test is selected
# by its id, once a process), the shard, the costs and the flag that deferred them.
own_process_args() {
  local a
  for a in "$@"; do
    case "$a" in
      -*) case "$a" in
            --id=*|--domain=*|--skip-domain=*|--failed*|--repeat=*|--shard=*|--costs=*|--skip-own-process) ;;
            *) echo "$a" ;;
          esac ;;
    esac
  done
}

# Each deferred own-process test (own_deferred over the dirs given), --repeat times, in an engine process of its own
# (a fresh process plays a test as its recording was made: `own_process` of domain-testing); the report dirs they
# write are appended to OWN_DIRS (a global: bash returns no array). Returns 1 when one fails (--fail-fast stops there). $1: how many times each
# runs; the dirs after it, the main runs'; OWN_ARGS: the run's args as own_process_args made them.
OWN_ARGS=()
OWN_DIRS=()
own_process_runs() {
  local times="$1" id k out status=0
  shift
  OWN_DIRS=()
  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    for ((k = 0; k < times; k++)); do
      out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
      OWN_DIRS+=("$out")
      LIVE_QUIET="${OWN_QUIET:-$QUIET}" perf_run live_run "$out" ${OWN_ARGS[@]+"${OWN_ARGS[@]}"} "--id=$id" </dev/null || status=1
      OWN_QUIET=""   # only the first process of a lone run (when it is the run's first banner) keeps its banner
      # --fail-fast (the caller's `fail_fast`): the first failure ends every id and repeat that is left
      [[ ${fail_fast:-0} -eq 1 && $status -ne 0 ]] && break 2
    done
  done < <(own_deferred "$@")
  return $status
}

# One run of the runner with the given selection args (all of them: `run` adds the command line's), split over several
# processes when asked (see jobs_for). With --repeat=N every selected test is listed N times in its process, but a
# native suite runs once a process: it runs N-1 times more, each in a process of its own given only the native suites the
# run met, and the FLAKY / FAILING lines and the totals are those of every process together. A --shard given by hand is
# one process: its native suites run once, and a NOTE says so.
run_with() {
  local keep=1 sharded=0 listing=0 jobs x repeat=1 once=0
  jobs=$(jobs_for "$@")
  [[ $jobs -gt 1 ]] && sharded=1
  for x in "$@"; do
    case "$x" in --repeat=*) repeat="${x#--repeat=}" ;; esac
  done
  if [[ "$repeat" =~ ^[0-9]+$ && "$(decimal "$repeat")" -gt 1 ]]; then repeat=$(decimal "$repeat"); sharded=1; else repeat=1; fi
  local own_times=$repeat   # kept: a --self-test run leaves its --repeat to the batch, an own-process test still gets a process each
  for x in "$@"; do
    case "$x" in --shard=*) [[ $repeat -gt 1 ]] && once=1 ;; esac
    case "$x" in --list|--self-test|--shard=*) sharded=0; repeat=1 ;; esac
    case "$x" in --list|--self-test) keep=0 ;; esac
    case "$x" in --list) listing=1 ;; esac
  done
  [[ $listing -eq 0 ]] && run_header
  local out a own=1 shown=("$@")
  for x in "$@"; do
    case "$x" in --list|--shard=*) own=0 ;; esac
  done
  if [[ $own -eq 1 ]]; then
    # An `own_process` test is left to a process of its own, run after the others (own_process_runs), and the run
    # ends with its processes' reports and totals together.
    OWN_ARGS=()
    while IFS= read -r a; do [[ -n "$a" ]] && OWN_ARGS+=("$a"); done < <(own_process_args "$@")
    set -- "$@" --skip-own-process
  fi
  if [[ $sharded -eq 0 ]]; then
    out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
    local code=0
    if [[ $listing -eq 1 ]]; then
      bg_wait godot_list "$out" "$@" || code=$?
    elif [[ $own -eq 1 ]]; then
      # Its totals and `Report:` lines are held back (live_run): the run prints them once, for every process together.
      LIVE_QUIET="$LONE_QUIET" perf_run live_run "$out" "$@" || code=$?
    else
      perf_run godot_run "$out" "$@" || code=$?
    fi
    if [[ $own -eq 1 && $listing -eq 0 ]]; then
      local own_dirs=() fail_fast=0 files=() d show_slowest=1
      for x in "$@"; do
        [[ "$x" == "--fail-fast" ]] && fail_fast=1
        [[ "$x" == "--summary" ]] && show_slowest=0
      done
      if ! [[ $fail_fast -eq 1 && $code -ne 0 ]]; then
        # The own-process tests it deferred run after it, each in a process of its own.
        # when the lone process ran no test, the first own-process run's banner is the run's
        OWN_QUIET=""
        grep -q '^Running ' "$out/stdout.txt" 2>/dev/null || OWN_QUIET="$LONE_QUIET"
        own_process_runs "$own_times" "$out" || code=1
        OWN_QUIET=""
        own_dirs=(${OWN_DIRS[@]+"${OWN_DIRS[@]}"})
      fi
      for d in "$out" ${own_dirs[@]+"${own_dirs[@]}"}; do files+=("$d/stdout.txt"); done
      [[ ${#own_dirs[@]} -gt 0 ]] && merge_reports_into "$out" "${own_dirs[@]}"
      [[ $keep -eq 1 ]] && { SLOWEST=$show_slowest save_reports "$out"; note_von_skips "$out"; }
      merged_totals "" "${files[@]}"
      [[ -f "$out/report.json" ]] && echo "Report: $out/report.json"
      if no_test "$out"; then no_test_matched ${shown[@]+"${shown[@]}"}; code=1; fi
      return $code
    fi
    [[ $keep -eq 1 ]] && { save_reports "$out"; note_von_skips "$out"; }
    scan_log "$out" $listing || code=1
    if [[ $once -eq 1 && -n "$(native_suites_met "$out")" ]]; then
      echo "NOTE native suites ran once (--shard)"
    fi
    if [[ $listing -eq 0 ]] && no_test "$out"; then
      no_test_matched ${shown[@]+"${shown[@]}"}
      code=1
    fi
    return $code
  fi

  local costs_args=() shard_args=()
  local dirs=() pids=() i status=0 pid fail_fast=0 perf_phase=0
  for x in "$@"; do [[ "$x" == "--fail-fast" ]] && fail_fast=1; done
  if [[ $jobs -gt 1 ]]; then
    # Every shard reads the same costs snapshot (the file is only rewritten once they have all finished), so they
    # all compute the same split. Each one's output is printed once they have all finished.
    [[ -f "$COSTS" ]] && costs_args=("--costs=$COSTS")
    # The perf tests' single-frame maxima miss from the load of parallel shards: they are left out of the shards and
    # run alone once every shard has ended (below).
    selection_has_perf "$@" && perf_phase=1
    for ((i = 0; i < jobs; i++)); do
      out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
      dirs+=("$out")
      shard_args=("--shard=$i/$jobs")
      [[ $perf_phase -eq 1 ]] && shard_args+=("--skip-domain=perf")
      godot_run "$out" "$@" ${costs_args[@]+"${costs_args[@]}"} "${shard_args[@]}" \
        >"$out/stdout.txt" 2>&1 &
      pids+=($!)
    done
    for pid in "${pids[@]}"; do wait "$pid" || status=1; done
    for out in "${dirs[@]}"; do
      scan_log "$out" 0 >>"$out/stdout.txt" 2>&1 || status=1
      grep -Ev "$QUIET" "$out/stdout.txt" || true
    done
  else
    out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
    dirs+=("$out")
    perf_run live_run "$out" "$@" || status=1
  fi
  if [[ $perf_phase -eq 1 ]] && ! [[ $fail_fast -eq 1 && $status -ne 0 ]]; then
    # The selection's perf tests (its other --domain flags dropped: they would add domains, not narrow to perf), in one
    # process with the machine to itself, --repeat and the rest of the selection as given.
    local phase=() y
    for y in "$@"; do
      case "$y" in --domain=*) ;; *) phase+=("$y") ;; esac
    done
    out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
    dirs+=("$out")
    perf_run live_run "$out" ${phase[@]+"${phase[@]}"} --domain=perf || status=1
  fi
  if [[ $own -eq 1 ]] && ! [[ $fail_fast -eq 1 && $status -ne 0 ]]; then
    own_process_runs "$own_times" "${dirs[@]}" || status=1
    dirs+=(${OWN_DIRS[@]+"${OWN_DIRS[@]}"})
  fi
  if [[ $repeat -gt 1 ]] && ! [[ $fail_fast -eq 1 && $status -ne 0 ]]; then
    # The native suites the run met, each run again in N-1 processes, one after another (a suite's own files are
    # never shared by two processes at once).
    ONLY_SUITES=$(native_suites_met "${dirs[@]}")
    if [[ -n "$ONLY_SUITES" ]]; then
      for ((i = 1; i < repeat; i++)); do
        out=$(mktemp -d "${TMPDIR:-/tmp}/game_tests.XXXXXX")
        dirs+=("$out")
        perf_run live_run "$out" "$@" || status=1
        [[ $fail_fast -eq 1 && $status -ne 0 ]] && break
      done
    fi
    ONLY_SUITES=""
  fi
  # Then the FLAKY / FAILING lines of every process together (with --repeat), one combined slowest list (not with
  # --summary, like the runner) and one combined total.
  local files=() show_slowest=1 tally=0 shards=""
  for out in "${dirs[@]}"; do files+=("$out/stdout.txt"); done
  for x in "$@"; do [[ "$x" == "--summary" ]] && show_slowest=0; done
  [[ $repeat -gt 1 ]] && tally=1
  [[ $jobs -gt 1 ]] && shards="  ($jobs shards)"
  TALLY=$tally SLOWEST=$show_slowest save_reports "${dirs[@]}"
  note_von_skips "${dirs[@]}"
  merged_totals "$shards" "${files[@]}"
  if no_test "${dirs[@]}"; then
    no_test_matched ${shown[@]+"${shown[@]}"}
    status=1
  fi
  return $status
}

# A run of the selection args given and the flags of the command line.
run() { run_with "$@" ${args[@]+"${args[@]}"}; }

# Which test domains a change to scenes/<domain>/ can break: the domain itself plus everything that
# composes it (from the architecture skill's dependency graph). "all" = the whole suite.
affected() {
  case "$1" in
    ai) echo ai perf ;;
    navigation) echo navigation ai perf ;;
    interaction) echo interaction character ai ;;
    items) echo items projectile character ai perf ;;
    projectile) echo projectile physics objects character items ai perf ;;
    physics) echo physics objects projectile character items ai perf ;;
    objects) echo objects physics projectile character items interaction navigation ai perf ;;
    character) echo character items interaction projectile physics objects ai perf ;;
    # The character composes the vehicle's CharacterVehicleUse; the camera (general) and Sound (audio) read the vehicle.
    vehicle) echo vehicle character items interaction projectile physics objects ai perf audio general ;;
    ui) echo ui ;;
    # audio: the Sound autoload runs in every test; lighting: the 3D lights read every test world (WorldLighting3D).
    # vision: Main's match and every world with the switch on carries a view.
    worldgen|art|general|testing|audio|lighting|vision) echo all ;;
    *) echo all ;;  # anything unknown is treated as risky
  esac
}

# The lint comes first: it takes seconds, and a script the analyzer complains about is not worth a test run.
for x in ${args[@]+"${args[@]}"}; do
  case "$x" in --list|--self-test) LINT=0 ;; esac
done
# The same sources lint the same: the fingerprint of the last clean lint (HEAD plus every uncommitted change,
# the way tools/stop_hook_checks.sh fingerprints) is kept in $LINT_OK, and a run on an identical tree skips the
# ~14 s. It spans the whole checkout, so it covers everything the lint reads: the scripts the engine pass compiles,
# the rules in tools/lint_rules/ and what they scan (scenes/, tests/, addons/, project.godot). Any edit, new file or
# new commit changes it, so the lint still runs before every first test run.
lint_fingerprint() {
  { git rev-parse HEAD; git diff HEAD; git ls-files --others --exclude-standard | while read -r f; do echo "$f"; fe_hash < "$f"; done; } \
    | fe_hash
}
# With --changed --staged the lint covers what the commit holds (tools/lint_staged.sh: the staged scripts, or the
# whole tree when a file that governs every script is staged). It may say nothing of the rest of the tree, so it never
# records the clean-lint fingerprint.
if [[ $LINT -eq 1 ]]; then
  fingerprint=$(lint_fingerprint)
  if [[ -f "$LINT_OK" && "$(cat "$LINT_OK")" == "$fingerprint" ]]; then
    echo "lint skipped: the sources are unchanged since the last clean lint" >&2
  else
    lint=("$TOOLS/lint.sh")
    [[ $STAGED -eq 1 ]] && lint=("$TOOLS/lint_staged.sh")
    if ! lint_out=$("${lint[@]}" 2>&1); then
      echo "$lint_out"
      echo "GDScript lint failed: no tests were run (--no-lint skips it)." >&2
      exit 1
    fi
    [[ $STAGED -eq 0 ]] && echo "$fingerprint" > "$LINT_OK"
  fi
fi

if [[ $CHANGED -eq 1 ]]; then
  # GAME_TEST_CHANGED_FILES (newline-separated paths) stands in for git's view of the changes: tools/test_log_gate.py
  # uses it to test the mapping below without crafting a working tree.
  if [[ -n "${GAME_TEST_CHANGED_FILES:-}" ]]; then
    files="$GAME_TEST_CHANGED_FILES"
  elif [[ $STAGED -eq 1 ]]; then
    files=$(git -c core.quotePath=false diff --cached --name-only)   # what the commit holds, not the working tree
  elif [[ -n "$CHANGED_BASE" ]]; then
    # Since the merge-base: committed work, the working tree (staged or not) and untracked files together.
    files=$( { git -c core.quotePath=false diff --name-only "$CHANGED_BASE"; git ls-files --others --exclude-standard; } | sort -u )
  else
    files=$( { git diff --name-only HEAD; git ls-files --others --exclude-standard; } | sort -u )
  fi
  domains=""   # domains a changed scene can break, with the ones that compose it (see `affected`)
  exact=""     # domains whose own tests a changed test helper feeds, and nothing beyond them
  ids=""       # test ids of changed test files: an edited test can only change its own result
  perf=0       # the shared perf helper changed: every test of the perf domain
  self_test=0
  for f in $files; do
    case "$f" in
      scenes/testing/*|scenes/ai/decision/decision_stub.gd|scenes/ai/decision/decision_client.gd) self_test=1 ;;
    esac
    case "$f" in
      tests/_harness/*) self_test=1 ;;
      tests/_ai/*) exact="$exact ai" ;;
      tests/_audio/*) exact="$exact audio" ;;
      tests/_lighting/*) exact="$exact lighting" ;;
      tests/_ui/*) exact="$exact ui" ;;
      tests/_vision/*) exact="$exact vision" ;;
      tests/_vehicle/*) exact="$exact vehicle audio general" ;;   # also feeds audio/vehicle_sounds and the general vehicle tests
      tests/_perf/*) perf=1 ;;
      tests/_*/*) domains="$domains all" ;;    # an unknown helper folder: assume the worst
      tests/*/*.uid) ;;                        # generated next to a script
      tests/*/*_test.gd) [[ -f "$f" ]] && { id="${f#tests/}"; ids="$ids ${id%_test.gd}"; } ;;
      tests/*/*_suite.gd) exact="$exact $(echo "$f" | cut -d/ -f2)" ;;   # a gdUnit suite: its domain's tests
      tests/*/*) exact="$exact $(echo "$f" | cut -d/ -f2)" ;;   # some other file in a domain's test folder
      scenes/*/*) domains="$domains $(affected "$(echo "$f" | cut -d/ -f2)")" ;;
      scenes/*|project.godot) domains="$domains all" ;;   # main.gd, root scenes, autoload wiring
    esac
  done
  domains=$(echo $domains | tr ' ' '\n' | sort -u | tr '\n' ' ')
  domains="${domains% }"
  status=0
  skipped=""   # the domains a changed file maps to that --skip-domain leaves out
  ran=0
  if [[ " $domains " == *" all "* ]]; then
    ran=1
    echo "== all tests (a changed file can affect every domain) =="
    run || status=1
  else
    # A domain or test --skip-domain leaves out maps to nothing (the hook's perf): a run of only those would be empty.
    existing=""
    kept=0
    for d in $domains $exact; do
      [[ -d "tests/$d" && ",$existing," != *",$d,"* ]] && existing="$existing,$d"
      [[ -d "tests/$d" && ",$SKIP," != *",$d,"* ]] && kept=1
      [[ -d "tests/$d" && ",$SKIP," == *",$d,"* && ",$skipped," != *",$d,"* ]] && skipped="$skipped,$d"
    done
    if [[ $kept -eq 1 ]]; then
      ran=1
      echo "== ${existing#,} =="
      run "--domain=${existing#,}" || status=1
    fi
    # Changed test files whose domain is not already running above.
    only_ids=""
    for id in $ids; do
      d="${id%%/*}"
      [[ ",$SKIP," == *",$d,"* && ",$skipped," != *",$d,"* ]] && skipped="$skipped,$d"
      [[ ",$existing," == *",$d,"* || ",$SKIP," == *",$d,"* ]] || only_ids="$only_ids,$id"
    done
    if [[ -n "$only_ids" ]]; then
      ran=1
      echo "== ${only_ids#,} =="
      run "--id=${only_ids#,}" || status=1
    fi
    [[ $perf -eq 1 && ",$SKIP," == *",perf,"* && ",$skipped," != *",perf,"* ]] && skipped="$skipped,perf"
    if [[ $perf -eq 1 && ",$SKIP," != *",perf,"* ]]; then
      ran=1
      echo "== perf tests (tests/_perf changed) =="
      run --domain=perf || status=1
    fi
  fi
  # The tests the changed docs/*.md paragraphs name (tools/spec_tests.py), each five times, also when their domain ran
  # above: a spec rewrite is the change a timing-sensitive test is most likely to break on. GAME_TEST_CHANGED_FILES
  # stands in for git's view of the files, not of the docs, so it leaves them out. --skip-domain wins.
  if [[ -z "${GAME_TEST_CHANGED_FILES:-}" ]]; then
    spec_ids=""
    while IFS= read -r line; do
      case "$line" in
        "ID "*)
          id="${line#ID }"
          if [[ ",$SKIP," == *",${id%%/*},"* ]]; then
            [[ ",$skipped," != *",${id%%/*},"* ]] && skipped="$skipped,${id%%/*}"
          else
            spec_ids="$spec_ids,$id"
          fi ;;
        NOTE*) echo "$line" ;;
      esac
    done < <("$PYTHON" "$TOOLS/spec_tests.py" $([[ $STAGED -eq 1 ]] && echo --staged) $([[ -n "$CHANGED_BASE" ]] && echo "--base=$CHANGED_BASE"))
    if [[ -n "$spec_ids" ]]; then
      ran=1
      echo "== tests named by changed spec paragraphs =="
      # --repeat=5, or the user's own when it is larger. The user's flag is not passed on: the batch gets one.
      spec_repeat=5
      others=()
      for x in ${args[@]+"${args[@]}"}; do
        case "$x" in
          --repeat=*)
            if [[ "${x#--repeat=}" =~ ^[0-9]+$ ]]; then
              [[ "$(decimal "${x#--repeat=}")" -gt $spec_repeat ]] && spec_repeat=$(decimal "${x#--repeat=}")
            else
              others+=("$x")   # not a number: the batch refuses it
            fi ;;
          *) others+=("$x") ;;
        esac
      done
      run_with "--id=${spec_ids#,}" "--repeat=$spec_repeat" ${others[@]+"${others[@]}"} || status=1
    fi
  fi
  if [[ $self_test -eq 1 ]]; then
    ran=1
    echo "== harness self-tests =="
    run --self-test || status=1
  fi
  if [[ $ran -eq 0 && -n "$skipped" ]]; then
    echo "No test to run: the changed files map only to skipped domains (${skipped#,})."
  elif [[ $ran -eq 0 ]]; then
    echo "No changed file maps to any tests (affected: ${domains:-none})."
  fi
  von_note
  exit $status
fi

run
