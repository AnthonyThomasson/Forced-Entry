#!/usr/bin/env python3
"""Tests for the gate that fails a test run on any engine error or warning.

  python3 tools/test_log_gate.py            scanner + wrapper (fake Godot) + the real engine, headless
  python3 tools/test_log_gate.py --headed   also the real engine WITH a window (batch --shots and the in-game runner)

(The GDScript lint that runs first has its own tests at the end: lint_report.py on crafted logs, run_tests.sh
aborting on a lint failure, the clean-lint fingerprint in a throwaway repo, the real engine through tools/lint.sh, and
gdstyle in tools/lint.sh on probe scripts, a probe per quality/* rule of gdstyle.toml on or off by decision among them,
each written into a copy of the checkout.)

Three layers, because the gate has three parts:
  1. tools/scan_godot_log.py on crafted logs (what counts as an error, the shutdown leak NOTE, --from offsets).
  2. tools/run_tests.sh against a fake `godot` that writes the log / report we choose, so every way a run can end
     (error after the runner stopped judging, no report, a shard failing, --list) is checked without an engine.
  3. The real engine: tests/_harness/log_gate_probe_test.gd logs an error / warning on purpose (GAME_TEST_PROBE) and
     the run must FAIL in batch and in the in-game runner (`-- --play`), headless and (with --headed) windowed.
Layer 3 is skipped when no Godot binary is found.

InstructionCounterTests checks, on the real engine, a perf frame guard's main-thread instructions: the lines, no counts
and broken counters through tests/_harness/instructions_probe_test.gd, and the verdicts through
tests/_harness/instruction_ceilings_probe_test.gd (each figure against its own ceiling, the milliseconds judged only
without counts or in a quiet run, a missing ceiling, a failed premise, a join's own frames).

The run goes through gdUnit4 underneath (issue #70): GdUnitCommandLineTests checks, around a fake Godot, how
run_tests.sh starts gdUnit's command-line tool (headless, `--fixed-fps 60`, a log of its own per process), and
GdUnitEngineTests checks, on the real engine through the harness probes in tests/_harness/, that the verdicts, lines,
summary, report.json and bundles keep their shape, that gdUnit's JUnit and HTML reports land in the run's out dir with
the same verdicts (a GAP skipped, "gap: expected to fail"), that a logged warning ends its test at once, that a
requires_von test with no server is skipped (FAIL under --require-von), and that the flags still work: --id, --domain
and --skip-domain given twice add up (in a --list and in a run of native suites), --repeat reruns a native suite and
names its flaky case (a probe suite in a copy of the checkout), and a selection that holds no test fails ("no test
matched") while a --list that lists none passes.
InstructionCounterTests checks a frame guard's main-thread instruction lines through the real runner (the harness probe
_harness/instructions_probe): three lines with a counter, `no counts` without one, a FAIL naming it with a broken one.
FreshUserDirTests runs one native suite in a copy of the checkout whose user:// holds no logs/godot.log (a fresh
clone, CI): gdUnit's own log monitor reads the run's log, nothing is logged outside a test, project.godot is untouched.
"""
import http.server
import json
import os
import re
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
import tomllib
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))  # run as a script: the repo root, for tools.setup
from tools.coverage.tests.support import copy_setup  # noqa: E402
from tools.setup import fe_env, pidalive  # noqa: E402
SCAN = ROOT / "tools" / "scan_godot_log.py"
RUN = ROOT / "tools" / "run_tests.sh"
WINDOWS = sys.platform == "win32"
HEADED = "--headed" in sys.argv
# A fake engine loads nothing, so no wrapper run here may build the real instruction counter into the person's per-user
# folder: while this module's tests run, the runner's test seam stands in for the build (InstructionCounterTests and
# GdUnitEngineTests drop it), and no later module of a discovery inherits it.
NO_BUILD = mock.patch.dict(os.environ, GAME_TEST_FRAME_COUNTER="unbuilt.gdextension")


def setUpModule():
    NO_BUILD.start()


def tearDownModule():
    NO_BUILD.stop()


def native(text: str) -> Path:
    """A path the bash wrapper printed, as this Python opens it: Git Bash prints /tmp/x for the folder Windows calls
    C:\\Users\\...\\Temp, and Path("/tmp/x") would be a folder on the current drive's root."""
    if WINDOWS and text.startswith("/"):
        shown = subprocess.run([fe_env.find_bash() or "bash", "-c", 'cygpath -w "$1"', "native", text], capture_output=True,
                               text=True).stdout.strip()
        if shown:
            return Path(shown)
    return Path(text)


def godot_binary():
    """The Godot binary, found as the scripts find it (tools/setup/fe_env.py)."""
    return fe_env.find_godot()


def copy_checkout(dest: Path) -> Path:
    """A copy of this checkout at `dest` (its tracked and untracked files, not the ignored ones nor artifacts/, and its
    .godot import cache), for a run whose suites or settings must not appear in the live tree. It has no .git, so the
    wrapper's clean-lint fingerprint cannot be taken there: run it with --no-lint."""
    listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=ROOT,
                            check=True, capture_output=True).stdout.decode()
    for rel in sorted({p for p in listed.split("\0") if p}):
        src = ROOT / rel
        if rel.startswith("artifacts/") or not src.is_file():
            continue
        (dest / rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dest / rel)
    if (ROOT / ".godot").is_dir():
        shutil.copytree(ROOT / ".godot", dest / ".godot", symlinks=True)
    return dest


def scan(text: str, *flags: str):
    with tempfile.NamedTemporaryFile("w", suffix=".log", delete=False) as f:
        f.write(text)
    try:
        r = subprocess.run([sys.executable, "-I", str(SCAN), f.name, *flags], capture_output=True, text=True)
    finally:
        os.unlink(f.name)
    return r.returncode, r.stdout


class ScannerTests(unittest.TestCase):
    def test_clean_log_passes(self):
        self.assertEqual(scan("Godot Engine v4.4\nsome print\n")[0], 0)

    def test_every_error_and_warning_header_fails(self):
        for line in ("ERROR: x", "WARNING: x", "SCRIPT ERROR: Parse Error: x", "USER SCRIPT ERROR: x",
                     "USER ERROR: x", "SHADER ERROR: x", "USER WARNING: x", "SCRIPT WARNING: x"):
            code, out = scan(line + "\n   at: f (a.gd:1)\n")
            self.assertEqual(code, 1, line)
            self.assertIn("Logged outside any test", out)

    def test_colour_codes_do_not_hide_an_error(self):
        self.assertEqual(scan("\x1b[1;31mERROR:\x1b[0;91m boom\n")[0], 1)

    def test_von_launcher_diagnostics_are_allowed(self):
        self.assertEqual(scan("WARNING: [von] server not found\n")[0], 0)

    def test_jolt_job_pool_warning_is_allowed_and_no_other_jolt_warning(self):
        pool = ("WARNING: Jolt Physics job system exceeded the maximum number of jobs. This should not happen. "
                "Please report this. Waiting for jobs to become available...\n   at: CreateJob (a.cpp:125)\n")
        self.assertEqual(scan(pool)[0], 0)
        cache = "WARNING: Jolt Physics manifold cache exceeded capacity and contacts were ignored.\n   at: step (b.cpp:1)\n"
        self.assertEqual(scan(cache)[0], 1)

    def test_from_offset_skips_what_was_already_judged(self):
        head = "ERROR: judged by the runner\n"
        self.assertEqual(scan(head + "all quiet\n", f"--from={len(head)}")[0], 0)
        self.assertEqual(scan(head + "ERROR: after\n", f"--from={len(head)}")[0], 1)

    def test_missing_log_fails(self):
        r = subprocess.run([sys.executable, "-I", str(SCAN), "/nonexistent/godot.log"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)

    LEAK = ("ERROR: Condition \"p_elem->_root != this\" is true.\n   at: remove (./core/templates/self_list.h:80)\n"
            "ERROR: 12 RID allocations of type 'X' were leaked at exit.\n"
            "WARNING: ObjectDB instances leaked at exit (run with --verbose for details).\n"
            "ERROR: 76 resources still in use at exit (run with --verbose for details).\n")

    def test_engine_shutdown_leak_report_is_a_note_unless_strict(self):
        code, out = scan(self.LEAK)
        self.assertEqual(code, 0)
        self.assertIn("NOTE", out)
        self.assertEqual(scan(self.LEAK, "--strict-exit")[0], 1)

    def test_a_real_error_next_to_the_leak_report_still_fails(self):
        self.assertEqual(scan(self.LEAK + "ERROR: something real\n")[0], 1)


FAKE_GODOT = r"""#!/usr/bin/env bash
# Stands in for Godot: writes the engine log and runner report that $FAKE_SCENARIO describes; started on the
# lint scene it prints the lint protocol with (FAKE_LINT=dirty) or without a warning instead.
for a in "$@"; do
  if [ "$a" = "res://tools/lint_scripts.tscn" ]; then
    echo "LINT-PASS2"; echo "LINT> res://scenes/x.gd"
    [ "$FAKE_LINT" = "dirty" ] && echo "ERROR: 'The local variable \"a\" is declared but never used in the block.'"
    echo "LINT-DONE 1"; exit 0
  fi
done
log=""; out=""; costs=""; selection=""
while [ $# -gt 0 ]; do
  case "$1" in
    --log-file) log="$2"; shift ;;
    --out=*) out="${1#--out=}" ;;
    --shard=*) shard="${1#--shard=}" ;;
    --costs=*) costs="${1#--costs=}" ;;
    --id=*|--domain=*|--skip-domain=*|--repeat=*|--include-von|--require-von|--record-von) selection="$selection $1" ;;
  esac
  shift
done
head='Godot Engine v4.4'
judged='ERROR: a test provoked this (the runner already failed that test)'
echo "$head" > "$log"
# A report of one passing test; `empty` one of no test at all (a selection that matched nothing).
report() { printf '{"results": [{"id": "a/x", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"; }
empty() { printf '{"results": [], "stray_logs": [], "log_end": %s}' "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"; }
# A report of one passing case of a native suite (`<suite id>::<case>`).
native() { printf '{"results": [{"id": "a/n_suite::test_x", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"; }
# A report of a passing test, a Von test skipped for want of a server (and one plain skip), with the totals line
# the batch prints for them: the batch marks a Von skip `"von": true` in its record.
von_skips() {
  printf '{"results": [{"id": "a/x", "status": "PASS", "domain": "a"}, {"id": "ai/v1", "status": "SKIPPED", "domain": "ai", "reason": "needs the Von decision server (pass --include-von)", "von": true}, {"id": "a/s", "status": "SKIPPED", "domain": "a", "reason": "no reason", "von": false}], "stray_logs": [], "log_end": %s}' \
    "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
  echo "1 passed, 0 failed, 0 timed out, 2 skipped (1 need Von, not run: --require-von), 0 gap"
}
# A Von skip whose record names no domain, and a plain skip whose own reason talks about the Von decision server.
von_odd_records() {
  printf '{"results": [{"id": "ai/v1", "status": "SKIPPED", "domain": "ai", "reason": "gone", "von": true}, {"id": "nodomain/v2", "status": "SKIPPED", "reason": "gone", "von": true}, {"id": "a/decoy", "status": "SKIPPED", "domain": "a", "reason": "skipped by its test: the Von decision server is not what it checks", "von": false}], "stray_logs": [], "log_end": %s}' \
    "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
  echo "0 passed, 0 failed, 0 timed out, 3 skipped (2 need Von, not run: --require-von), 0 gap"
}
timed() {
  printf '{"results": [{"id": "a/x", "status": "PASS", "wall_ms": 120}, {"id": "a/z", "status": "PASS", "wall_ms": 80}, {"id": "a/s", "status": "SKIPPED", "wall_ms": 5}], "stray_logs": [], "log_end": %s}' \
    "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
  echo "Slowest: a/x 120 ms, a/z 80 ms"
}
[ -n "$costs" ] && echo "costs-arg $costs"
[ -n "$selection" ] && echo "selection:$selection"
echo "0 passed, 0 failed, 0 timed out, 0 skipped, 0 gap"
case "$FAKE_SCENARIO" in
  clean) report ;;
  empty) empty ;;
  native) native ;;
  shard1_empty) if [ "$shard" = "1/2" ]; then empty; else report; fi ;;
  timed) timed ;;
  von_skips) von_skips ;;
  von_odd_records) von_odd_records ;;
  judged_error) echo "$judged" >> "$log"; report ;;
  shutdown_error) report; echo "ERROR: engine complained while quitting" >> "$log" ;;
  shutdown_warning) report; echo "WARNING: engine muttered while quitting" >> "$log" ;;
  shutdown_leak) report; printf 'WARNING: ObjectDB instances leaked at exit\nERROR: 3 resources still in use at exit\n' >> "$log" ;;
  no_report) echo "SCRIPT ERROR: Parse Error: broken script" >> "$log" ;;
  no_report_clean) ;;
  listing_error) echo "ERROR: while listing" >> "$log" ;;
  listing_clean) ;;
  shard1_error) report; [ "$shard" = "1/2" ] && echo "ERROR: only shard 1" >> "$log" ;;
esac
exit 0
"""


class WrapperTests(unittest.TestCase):
    """tools/run_tests.sh around a fake Godot: how a run can end, and whether the wrapper fails it."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="log_gate_"))
        cls.fake = cls.tmp / "fakegodot"
        cls.fake.write_text(FAKE_GODOT)
        cls.fake.chmod(cls.fake.stat().st_mode | stat.S_IEXEC)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    @staticmethod
    def as_shown(path):
        """The tail of `path` as the bash wrapper prints it on every OS: its folder and file name with a slash between
        (on Windows the wrapper shows /tmp/... or C:/..., never the backslash form str(Path) has; the folder is per test)."""
        return f"{path.parent.name}/{path.name}"

    def run_wrapper(self, scenario, *args, lint=None, state=None, **extra_env):
        """`lint` = None skips the lint (these tests are about the log gate); "clean" / "dirty" runs it on the fake.
        A lint run keeps its state (the fingerprint of the last clean lint) in `state`, a fresh directory unless the
        caller passes one, so one test's clean lint never makes the next test skip its lint."""
        if lint and state is None:
            state = Path(tempfile.mkdtemp(dir=self.tmp))
        env = dict(os.environ, GODOT=str(self.fake), FAKE_SCENARIO=scenario, FAKE_LINT=lint or "",
                   TMPDIR=str(state or self.tmp), **extra_env)
        flags = list(args) + ([] if lint else ["--no-lint"])
        r = subprocess.run(["bash", str(RUN), *flags], cwd=ROOT, env=env, capture_output=True, text=True)
        return r.returncode, r.stdout + r.stderr

    def test_clean_run_passes(self):
        self.assertEqual(self.run_wrapper("clean")[0], 0)

    def test_error_the_runner_already_judged_does_not_fail_twice(self):
        self.assertEqual(self.run_wrapper("judged_error")[0], 0)

    def test_error_logged_while_the_engine_shuts_down_fails(self):
        code, out = self.run_wrapper("shutdown_error")
        self.assertEqual(code, 1)
        self.assertIn("Logged outside any test", out)
        self.assertIn("engine complained while quitting", out)

    def test_warning_logged_while_the_engine_shuts_down_fails(self):
        self.assertEqual(self.run_wrapper("shutdown_warning")[0], 1)

    def test_engine_leak_report_is_a_note_and_strict_exit_fails_it(self):
        code, out = self.run_wrapper("shutdown_leak")
        self.assertEqual(code, 0)
        self.assertIn("NOTE", out)
        self.assertEqual(self.run_wrapper("shutdown_leak", "--strict-exit")[0], 1)

    def test_run_that_wrote_no_report_fails_and_shows_why(self):
        code, out = self.run_wrapper("no_report")
        self.assertEqual(code, 1)
        self.assertIn("wrote no report", out)
        self.assertIn("broken script", out)
        self.assertEqual(self.run_wrapper("no_report_clean")[0], 1)

    def test_record_von_is_a_flag_the_batch_is_given(self):
        for flag in ("--record-von", "--require-von", "--include-von"):
            with self.subTest(flag=flag):
                # A port is named so the wrapper's Von preflight (tools/von/boot.sh --check, covered by
                # test_run_tests_von_preflight.py) has nothing to check: this test is about the flag reaching the batch.
                code, out = self.run_wrapper("clean", flag, "--id=a/x", GAME_TEST_VON_PORT="1")
                self.assertEqual(code, 0, out)
                self.assertIn(f"selection: {flag} --id=a/x", out)

    def test_list_run_is_scanned_from_the_start(self):
        self.assertEqual(self.run_wrapper("listing_error", "--list")[0], 1)
        self.assertEqual(self.run_wrapper("listing_clean", "--list")[0], 0)

    def test_a_lint_warning_fails_the_run_before_any_test_starts(self):
        code, out = self.run_wrapper("clean", lint="dirty")
        self.assertEqual(code, 1)
        self.assertIn("declared but never used", out)
        self.assertIn("no tests were run", out)
        self.assertNotIn("passed,", out)

    def test_a_clean_lint_lets_the_tests_run(self):
        code, out = self.run_wrapper("clean", lint="clean")
        self.assertEqual(code, 0)
        self.assertIn("passed,", out)

    def test_no_lint_flag_and_listing_skip_the_lint(self):
        self.assertEqual(self.run_wrapper("clean", "--no-lint", lint="dirty")[0], 0)
        self.assertEqual(self.run_wrapper("listing_clean", "--list", lint="dirty")[0], 0)

    def test_play_is_refused_with_the_command_that_launches_the_runner(self):
        code, out = self.run_wrapper("clean", "--play", "some", "sandbox")
        self.assertEqual(code, 2)
        self.assertIn("test_runner.tscn -- --play <words>", out)
        self.assertNotIn("passed,", out)

    def test_an_unknown_flag_is_refused_with_the_usage(self):
        # A mistyped flag, and two flags quoted into one argument (zsh does not split "$sel"), would otherwise reach
        # the batch, which drops them, and run the whole suite in place of the narrow run asked for.
        for arg in ("--domian=ai", "--self-test --id=_harness/nope"):
            code, out = self.run_wrapper("clean", arg)
            self.assertEqual(code, 2, out)
            self.assertIn(f"unknown flag: {arg}", out)
            self.assertIn("Selecting tests", out, "the usage lines of the header follow")
            self.assertNotIn("passed,", out)

    def test_a_selection_that_holds_no_test_fails_but_an_empty_shard_does_not(self):
        code, out = self.run_wrapper("empty", "--id=a/nope")
        self.assertEqual(code, 1, out)
        self.assertIn("no test matched", out)
        self.assertIn("--id=a/nope", out, "the message names the selection it was given")
        code, out = self.run_wrapper("shard1_empty", "--jobs=2")
        self.assertEqual(code, 0, out)
        self.assertNotIn("no test matched", out)

    def test_failed_after_a_clean_run_has_nothing_to_rerun(self):
        state = Path(tempfile.mkdtemp(dir=self.tmp))
        code, out = self.run_wrapper("failed", "--failed", state=state)
        self.assertEqual(code, 2, "no previous run of this checkout: " + out)
        self.assertEqual(self.run_wrapper("clean", state=state)[0], 0)
        code, out = self.run_wrapper("clean", "--failed", state=state)
        self.assertEqual(code, 0, out)
        self.assertIn("no failed test in the last report: nothing to rerun", out)
        self.assertNotIn("passed,", out, "nothing is run")

    def test_failed_over_an_unreadable_last_report_is_refused_not_passed(self):
        state = Path(tempfile.mkdtemp(dir=self.tmp))
        self.assertEqual(self.run_wrapper("clean", state=state)[0], 0)
        (last,) = state.glob("example_godot_last_report_*.json")
        last.write_text("{ not json")
        code, out = self.run_wrapper("clean", "--failed", state=state)
        self.assertEqual(code, 2, out)
        self.assertIn("cannot read the last report", out)
        self.assertIn(self.as_shown(last), out, "it names the file")
        self.assertNotIn("nothing to rerun", out)

    def test_an_explicit_shard_runs_native_suites_once_and_says_so(self):
        # The native reruns of --repeat are the wrapper's own processes, which a --shard given by hand never gets.
        code, out = self.run_wrapper("native", "--repeat=3", "--shard=0/1")
        self.assertEqual(code, 0, out)
        self.assertIn("NOTE native suites ran once (--shard)", out)
        for scenario, args in (("native", ["--repeat=3"]), ("native", ["--shard=0/1"]),
                               ("clean", ["--repeat=3", "--shard=0/1"])):
            with self.subTest(scenario=scenario, args=args):
                code, out = self.run_wrapper(scenario, *args)
                self.assertEqual(code, 0, out)
                self.assertNotIn("native suites ran once", out)

    def test_one_failing_shard_fails_the_whole_run(self):
        self.assertEqual(self.run_wrapper("shard1_error", "--jobs=2")[0], 1)
        self.assertEqual(self.run_wrapper("clean", "--jobs=2")[0], 0)

    def test_measured_times_are_kept_and_the_next_sharded_run_balances_by_them(self):
        state = Path(tempfile.mkdtemp(dir=self.tmp))
        code, out = self.run_wrapper("timed", "--jobs=2", state=state)
        self.assertEqual(code, 0)
        self.assertNotIn("costs-arg", out)  # nothing was measured yet
        costs = json.loads(next(state.glob("example_godot_costs_*.json")).read_text())
        self.assertEqual(costs, {"a/x": 120, "a/z": 80})  # the skipped test says nothing about how long a test takes
        code, out = self.run_wrapper("timed", "--jobs=2", state=state)
        self.assertEqual(out.count("costs-arg"), 2)  # every shard gets the same file
        self.assertIn(self.as_shown(next(state.glob("example_godot_costs_*.json"))), out)

    def test_a_sharded_run_prints_one_combined_slowest_list(self):
        out = self.run_wrapper("timed", "--jobs=2")[1]
        self.assertEqual(out.count("Slowest:"), 1)
        self.assertIn("Slowest: a/x 120 ms, a/z 80 ms", out)
        self.assertNotIn("Slowest:", self.run_wrapper("timed", "--jobs=2", "--summary")[1])

    @staticmethod
    def shards(out):
        """How many processes a run was split over: the wrapper's combined total says so, a single process says nothing."""
        m = re.search(r"\((\d+) shards\)", out)
        return int(m.group(1)) if m else 1

    def test_the_merged_totals_line_names_the_unrun_von_tests_apart(self):
        code, out = self.run_wrapper("von_skips", "--jobs=2", "--domain=ai,physics")  # no perf phase: two processes
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"(?m)^2 passed, 0 failed, 0 timed out, 4 skipped \(2 need Von, not run: --require-von\), 0 gap  \(2 shards\)  load [0-9.]+$")
        out = self.run_wrapper("clean", "--jobs=2", "--domain=ai,physics")[1]
        self.assertRegex(out, r"(?m)^0 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  \(2 shards\)  load [0-9.]+$")

    def test_the_jobs_default_is_the_free_slots_for_the_whole_suite_and_one_for_a_selection(self):
        self.assertGreater(self.shards(self.run_wrapper("clean")[1]), 1)
        self.assertEqual(self.shards(self.run_wrapper("clean", "--id=a/x")[1]), 1)
        self.assertEqual(self.shards(self.run_wrapper("clean", "--domain=ai")[1]), 1)
        self.assertEqual(self.shards(self.run_wrapper("clean", "pistol")[1]), 1)
        self.assertEqual(self.shards(self.run_wrapper("clean", "--jobs=3", "--id=a/x,b/y")[1]), 2)  # never more than the ids

    def changed(self, files, scenario="clean", *extra):
        """What `--changed` runs when git reports exactly `files` as changed: the selection lines the fake prints, and
        the wrapper's own `== ` headers and `No …` lines."""
        env = dict(os.environ, GODOT=str(self.fake), FAKE_SCENARIO=scenario, TMPDIR=str(self.tmp),
                   GAME_TEST_CHANGED_FILES="\n".join(files))
        r = subprocess.run(["bash", str(RUN), "--changed", "--no-lint", "--jobs=1", *extra], cwd=ROOT, env=env, capture_output=True, text=True)
        return r.returncode, [ln for ln in (r.stdout + r.stderr).splitlines() if ln.startswith(("selection:", "== ", "No "))]

    def changed_output(self, files, scenario="clean", *extra):
        """The whole output of a `--changed` run when git reports exactly `files` as changed."""
        env = dict(os.environ, GODOT=str(self.fake), FAKE_SCENARIO=scenario, TMPDIR=str(self.tmp),
                   GAME_TEST_CHANGED_FILES="\n".join(files))
        r = subprocess.run(["bash", str(RUN), "--changed", "--no-lint", "--jobs=1", *extra], cwd=ROOT, env=env, capture_output=True, text=True)
        return r.returncode, r.stdout + r.stderr

    def test_changed_ends_with_a_note_naming_the_command_that_runs_the_live_only_von_tests(self):
        live = "NOTE 1 Von test(s) in the changed domains were not run: tools/run_tests.sh --domain=ai --require-von"
        code, out = self.changed_output(["scenes/ai/behavior/behavior.gd"], "von_skips")
        self.assertEqual(code, 0, out)
        self.assertEqual(out.splitlines()[-1], live, out)
        self.assertNotIn("no recording", out)
        # Nothing skipped for want of Von: no NOTE.
        code, out = self.changed_output(["scenes/ai/behavior/behavior.gd"], "clean")
        self.assertNotIn("Von test(s)", out)

    def test_the_von_note_counts_the_records_the_batch_marked_von_and_no_other_skip(self):
        # Not by the words of the skip reason; and a record with no domain does not end the run.
        note = "NOTE 2 Von test(s) in the changed domains were not run: tools/run_tests.sh --domain=ai --require-von"
        code, out = self.changed_output(["scenes/ai/behavior/behavior.gd"], "von_odd_records")
        self.assertEqual(code, 0, out)
        self.assertEqual(out.splitlines()[-1], note, out)

    def test_changed_runs_only_an_edited_test_not_the_domains_that_compose_its_code(self):
        code, lines = self.changed(["tests/projectile/pistol_shot_wounds_test.gd"])
        self.assertEqual(code, 0)
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --id=projectile/pistol_shot_wounds"])

    def test_changed_maps_scene_edits_to_the_domains_that_compose_them_and_helpers_to_their_users(self):
        _, lines = self.changed(["scenes/ai/behavior/behavior.gd"])
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --domain=ai,perf"])
        _, lines = self.changed(["tests/_ai/flank_probe.gd"])
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --domain=ai"])
        _, lines = self.changed(["tests/_perf/perf_probe.gd"])
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --domain=perf"])

    def test_changed_runs_the_domain_of_an_edited_gdunit_suite(self):
        # A native suite holds several cases, none of them a catalog id: its whole domain runs, the suite with it.
        _, lines = self.changed(["tests/general/weighted_pick_suite.gd"])
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --domain=general"])

    def test_skip_domain_reaches_the_runner_and_stops_the_perf_helper_run(self):
        _, lines = self.changed(["scenes/ai/behavior/behavior.gd"], "clean", "--skip-domain=perf")
        self.assertEqual([l for l in lines if l.startswith("selection:")], ["selection: --domain=ai,perf --skip-domain=perf"])
        code, lines = self.changed(["tests/_perf/perf_probe.gd"], "clean", "--skip-domain=perf")
        self.assertEqual(code, 0)
        self.assertEqual([l for l in lines if l.startswith("selection:")], [])

    def test_repeated_skip_domain_flags_add_up_in_the_wrapper(self):
        code, lines = self.changed(["tests/_perf/perf_probe.gd"], "clean", "--skip-domain=perf", "--skip-domain=ai")
        self.assertEqual(code, 0)
        self.assertEqual([l for l in lines if l.startswith("selection:")], [], "perf is skipped by the first flag")

    def test_repeated_id_flags_count_together_against_the_jobs(self):
        self.assertEqual(self.shards(self.run_wrapper("clean", "--jobs=3", "--id=a/x", "--id=b/y")[1]), 2)

    def test_changed_with_nothing_mapped_or_only_skipped_still_passes_and_says_which(self):
        cases = ((["docs/hearing.md"], "No changed file maps to any tests (affected: none)."),
                 # A perf test or suite under the hook's --skip-domain=perf: mapped, then left out.
                 (["tests/perf/match_5v5_stress_test.gd"], "No test to run: the changed files map only to skipped domains (perf)."),
                 (["tests/perf/perf_suite.gd"], "No test to run: the changed files map only to skipped domains (perf)."))
        for files, says in cases:
            with self.subTest(files=files):
                code, lines = self.changed(files, "empty", "--skip-domain=perf")
                self.assertEqual(code, 0, lines)
                self.assertEqual([l for l in lines if l.startswith("selection:")], [])
                self.assertTrue(any(says in l for l in lines), lines)

    def test_changed_does_not_repeat_a_test_whose_domain_already_runs(self):
        _, lines = self.changed(["scenes/ai/behavior/behavior.gd", "tests/ai/decision/goal_names_the_gun_test.gd",
                                 "tests/audio/bank_test.gd", "tests/audio/bank_test.gd.uid"])
        self.assertEqual([l for l in lines if l.startswith("selection:")],
                         ["selection: --domain=ai,perf", "selection: --id=audio/bank"])


FAKE_LINT = r"""#!/usr/bin/env bash
# Stands in for tools/lint.sh: a warning and exit 1 with FAKE_LINT=dirty, clean otherwise.
if [ "$FAKE_LINT" = "dirty" ]; then
  echo "ERROR: 'The local variable \"a\" is declared but never used in the block.'"
  exit 1
fi
exit 0
"""


class LintFingerprintTests(unittest.TestCase):
    """The clean-lint fingerprint (HEAD plus every uncommitted change) through git: a throwaway repo holding a copy of
    run_tests.sh (with scan_godot_log.py) and a fake lint, so the untracked file that changes the fingerprint is
    written there, not in this checkout."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="lint_fingerprint_"))
        self.repo = self.tmp / "repo"
        self.state = self.tmp / "state"
        self.state.mkdir()
        tools = self.repo / "tools"
        tools.mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        copy_setup(self.repo)
        (tools / "lint.sh").write_text(FAKE_LINT)
        (tools / "lint.sh").chmod(0o755)
        self.fake = self.tmp / "fakegodot"
        self.fake.write_text(FAKE_GODOT)
        self.fake.chmod(0o755)
        for rel, text in {".gitignore": ".godot/\n__pycache__/\n", ".godot/global_script_class_cache.cfg": "",
                          "scenes/a.gd": "extends Node\n"}.items():
            (self.repo / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / rel).write_text(text)
        env = StagedChangedTests.env()
        for args in (["init", "-q"], ["add", "-A"],
                     ["-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "base"]):
            subprocess.run(["git", *args], cwd=self.repo, env=env, check=True, capture_output=True)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_wrapper(self, lint):
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--jobs=1"], cwd=self.repo,
                           capture_output=True, text=True, timeout=120,
                           env=StagedChangedTests.env(GODOT=str(self.fake), FAKE_SCENARIO="clean", FAKE_LINT=lint,
                                                      TMPDIR=str(self.state)))
        return r.returncode, r.stdout + r.stderr

    def test_a_clean_lint_is_not_repeated_on_an_unchanged_tree_but_any_change_runs_it_again(self):
        self.assertEqual(self.run_wrapper("clean")[0], 0)
        # Same sources: the lint is skipped, so a lint that would now fail does not stop the run.
        code, out = self.run_wrapper("dirty")
        self.assertEqual(code, 0, out)
        self.assertIn("lint skipped", out)
        # A new untracked file changes the fingerprint: the lint runs again and fails.
        probe = self.repo / "zz_lint_skip_probe.tmp"
        probe.write_text("changed")
        code, out = self.run_wrapper("dirty")
        self.assertEqual(code, 1, out)
        self.assertIn("no tests were run", out)
        # The failed lint recorded nothing, and with the probe gone the tree is the one the clean lint saw: skipped again.
        probe.unlink()
        self.assertEqual(self.run_wrapper("dirty")[0], 0)


FAKE_STAGED_LINT = r"""#!/usr/bin/env bash
# Stands in for tools/lint.sh: logs its arguments; with FAKE_LINT_FOREIGN=<path> reports a finding in that script.
echo "lint $*" >> "$LINT_LOG"
if [ -n "${FAKE_LINT_FOREIGN:-}" ]; then
  echo "== GDScript analyzer (engine) =="
  echo "res://$FAKE_LINT_FOREIGN  (1)"
  exit 1
fi
exit 0
"""


class StagedChangedTests(unittest.TestCase):
    """`--changed --staged` through git: a throwaway repo holding a copy of run_tests.sh (with scan_godot_log.py,
    lint_staged.sh and lint_label.py) and a fake lint, with one scene edit staged, one left unstaged and one untracked
    script. It maps only the staged file, lints only the staged script (labelling a finding elsewhere `not in this commit`), and never
    records the whole-tree clean-lint fingerprint."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="staged_changed_"))
        self.repo = self.tmp / "repo"
        self.state = self.tmp / "state"
        self.state.mkdir()
        tools = self.repo / "tools"
        tools.mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py", "lint_staged.sh", "lint_label.py"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        copy_setup(self.repo)
        (tools / "lint.sh").write_text(FAKE_STAGED_LINT)
        (tools / "lint.sh").chmod(0o755)
        self.fake = self.tmp / "fakegodot"
        self.fake.write_text(FAKE_GODOT)
        self.fake.chmod(0o755)
        files = {".gitignore": ".godot/\n__pycache__/\n", ".godot/global_script_class_cache.cfg": "", "tests/ai/x_test.gd": "",
                 "tests/ui/y_test.gd": "", "tests/physics/z_test.gd": "", "scenes/ai/a.gd": "extends Node\n",
                 "scenes/ui/u.gd": "extends Node\n", "scenes/ui/u.tscn": "[gd_scene]\n"}
        for rel, text in files.items():
            (self.repo / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / rel).write_text(text)
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "base")
        with open(self.repo / "scenes/ai/a.gd", "a") as f:
            f.write("# staged\n")
        self.git("add", "scenes/ai/a.gd")
        with open(self.repo / "scenes/ui/u.gd", "a") as f:
            f.write("# not staged\n")
        (self.repo / "scenes/physics").mkdir()
        (self.repo / "scenes/physics/p.gd").write_text("extends Node\n")  # untracked

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    @staticmethod
    def env(**extra):
        """Without git's GIT_* variables (a run from inside a hook would act on this checkout)."""
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") and k != "GAME_TEST_CHANGED_FILES"}
        env.update(extra)
        return env

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, env=self.env(), check=True, capture_output=True)

    def run_changed(self, *args, **env):
        lint_log = self.tmp / "lint.log"
        lint_log.write_text("")
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--changed", "--jobs=1", *args],
                           cwd=self.repo, capture_output=True, text=True, timeout=120,
                           env=self.env(GODOT=str(self.fake), FAKE_SCENARIO="clean", TMPDIR=str(self.state),
                                        LINT_LOG=str(lint_log), **env))
        out = r.stdout + r.stderr
        return r.returncode, out, [ln for ln in out.splitlines() if ln.startswith("selection:")], lint_log.read_text()

    def test_it_maps_only_the_staged_files(self):
        code, out, selection, _ = self.run_changed("--staged")
        self.assertEqual(code, 0, out)
        self.assertEqual(selection, ["selection: --domain=ai"], "not ui (unstaged) nor physics (untracked)\n" + out)
        code, out, selection, _ = self.run_changed()
        self.assertNotEqual(selection, ["selection: --domain=ai"], "without --staged the working tree counts\n" + out)

    def test_its_lint_covers_only_the_staged_scripts_and_records_no_clean_lint(self):
        code, out, _, lint = self.run_changed("--staged")
        self.assertEqual(code, 0, out)
        self.assertEqual(lint.splitlines(), ["lint scenes/ai/a.gd"], out)
        self.assertEqual(list(self.state.glob("example_godot_lint_ok_*")), [], "a scoped lint is no whole-tree lint")

    def test_a_staged_scene_alone_leaves_the_lint_nothing_to_check(self):
        self.git("reset", "-q", "scenes/ai/a.gd")
        with open(self.repo / "scenes/ui/u.tscn", "a") as f:
            f.write("; staged\n")
        self.git("add", "scenes/ui/u.tscn")
        code, out, selection, lint = self.run_changed("--staged")
        self.assertEqual(code, 0, out)
        self.assertEqual(selection, ["selection: --domain=ui"], out)
        self.assertEqual(lint, "", "no staged script: no lint\n" + out)

    def test_a_lint_finding_in_a_script_not_staged_is_labelled(self):
        code, out, _, _ = self.run_changed("--staged", FAKE_LINT_FOREIGN="scenes/ui/u.gd")
        self.assertEqual(code, 1, out)
        self.assertIn("not in this commit: scenes/ui/u.gd", out)


SPEC_DOC = """# Spec

**S1. First rule.** Prose of the first rule.
Tests: `alpha_one`, `beta_two`.

**S2. Second rule.** Prose that names nothing.

**S3. Third rule.** Prose of the third.
Test: `no_such_test`.
"""


class SpecNamedTestsTests(unittest.TestCase):
    """`--changed` and the tests a changed spec paragraph names: a throwaway repo holding a copy of run_tests.sh (with
    spec_tests.py and the staged lint's helpers), a doc and its tests, a fake Godot recording each run's selection."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="spec_named_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.repo = self.tmp / "repo"
        self.state = self.tmp / "state"
        self.state.mkdir()
        tools = self.repo / "tools"
        tools.mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py", "spec_tests.py", "lint_staged.sh", "lint_label.py"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        copy_setup(self.repo)
        self.fake = self.tmp / "fakegodot"
        self.fake.write_text(FAKE_GODOT)
        self.fake.chmod(0o755)
        files = {".gitignore": ".godot/\n__pycache__/\n", ".godot/global_script_class_cache.cfg": "", "docs/spec.md": SPEC_DOC,
                 "tests/ai/alpha_one_test.gd": "", "tests/physics/beta_two_test.gd": "", "scenes/ai/a.gd": "extends Node\n"}
        for rel, text in files.items():
            (self.repo / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / rel).write_text(text)
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "base")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, env=StagedChangedTests.env(), check=True, capture_output=True)

    def edit(self, path, old, new):
        f = self.repo / path
        f.write_text(f.read_text().replace(old, new))

    def run_changed(self, *args, **env):
        """The wrapper's selection and header lines; no Von server unless `GAME_TEST_VON_PORT` names a port that listens."""
        env = {"GAME_TEST_VON_PORT": str(free_port()), **env}
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--changed", "--no-lint", "--jobs=1", *args],
                           cwd=self.repo, capture_output=True, text=True, timeout=120,
                           env=StagedChangedTests.env(GODOT=str(self.fake), FAKE_SCENARIO="clean", TMPDIR=str(self.state), **env))
        out = r.stdout + r.stderr
        self.assertEqual(r.returncode, 0, out)
        return [ln for ln in out.splitlines() if ln.startswith(("selection:", "== ", "No ", "NOTE "))]

    HEADER = "== tests named by changed spec paragraphs =="

    def test_a_changed_paragraph_runs_the_tests_it_names_five_times_under_its_own_header(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.assertEqual(self.run_changed(), [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=5"])

    def test_a_repeat_the_user_gave_is_the_larger_of_it_and_five_and_given_once(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.assertEqual(self.run_changed("--repeat=2"), [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=5"])
        self.assertEqual(self.run_changed("--repeat=9"), [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=9"])

    def test_a_repeat_that_is_not_a_number_is_left_for_the_batch_to_refuse(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.assertEqual(self.run_changed("--repeat=many"),
                         [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=5 --repeat=many"])

    def test_they_run_also_when_their_domain_already_ran(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.edit("scenes/ai/a.gd", "Node", "Node2D")
        self.assertEqual(self.run_changed(), ["== ai ==", "selection: --domain=ai", self.HEADER,
                                              "selection: --id=ai/alpha_one,physics/beta_two --repeat=5"])

    def test_skip_domain_still_wins(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.assertEqual(self.run_changed("--skip-domain=physics"),
                         [self.HEADER, "selection: --id=ai/alpha_one --repeat=5 --skip-domain=physics"])
        lines = self.run_changed("--skip-domain=physics,ai")
        self.assertEqual(lines, ["No test to run: the changed files map only to skipped domains (ai,physics)."])

    def test_von_ones_replay_their_recordings_whether_or_not_a_server_is_live(self):
        # --include-von would run them live, paced and in shard 0: a changed spec's tests replay instead.
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        with socket.socket() as server:
            server.bind(("127.0.0.1", 0))
            server.listen()
            live = self.run_changed(GAME_TEST_VON_PORT=str(server.getsockname()[1]))
        self.assertNotIn("--include-von", live[-1])
        self.assertNotIn("--include-von", self.run_changed(GAME_TEST_VON_PORT=str(free_port()))[-1])

    def test_a_paragraph_naming_no_test_and_an_unknown_name_are_notes_that_do_not_fail_the_run(self):
        self.edit("docs/spec.md", "Prose that names nothing.", "Prose that names nothing, reworded.")
        self.edit("docs/spec.md", "Prose of the third.", "Prose of the third, reworded.")
        self.assertEqual(self.run_changed(), ["NOTE docs/spec.md:6: changed paragraph names no test",
                                              "NOTE unknown test name in docs/spec.md:9: no_such_test",
                                              "No changed file maps to any tests (affected: none)."])

    def test_staged_reads_the_doc_the_commit_holds(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.git("add", "docs/spec.md")
        self.edit("docs/spec.md", "Prose that names nothing.", "Prose that names nothing, reworded.")
        self.assertEqual(self.run_changed("--staged"),
                         [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=5"])

    def test_a_doc_alone_with_no_named_test_still_says_nothing_maps(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.git("checkout", "-q", "--", "docs")
        self.assertEqual(self.run_changed(), ["No changed file maps to any tests (affected: none)."])


class ChangedSinceRefTests(unittest.TestCase):
    """`--changed=<ref>`: the files changed since the merge-base of <ref> and HEAD (commits, the working tree and
    untracked files together), and the spec paragraphs changed since it. A throwaway repo with main, a feature branch
    cut from it, and main moved on afterwards (what main gained is not this branch's change), a copy of run_tests.sh
    and a fake Godot recording each run's selection."""

    HEADER = SpecNamedTestsTests.HEADER

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="changed_ref_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.repo = self.tmp / "repo"
        self.state = self.tmp / "state"
        self.state.mkdir()
        tools = self.repo / "tools"
        tools.mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py", "spec_tests.py", "lint_staged.sh", "lint_label.py"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        copy_setup(self.repo)
        self.fake = self.tmp / "fakegodot"
        self.fake.write_text(FAKE_GODOT)
        self.fake.chmod(0o755)
        files = {".gitignore": ".godot/\n__pycache__/\n", ".godot/global_script_class_cache.cfg": "", "docs/spec.md": SPEC_DOC,
                 "tests/ai/alpha_one_test.gd": "", "tests/physics/beta_two_test.gd": "", "tests/ai/x_test.gd": "",
                 "tests/ui/u_test.gd": "", "scenes/ui/u.gd": "extends Node\n", "scenes/navigation/n.gd": "extends Node\n"}
        for rel, text in files.items():
            (self.repo / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / rel).write_text(text)
        self.git("init", "-q", "-b", "main")
        self.commit("base")
        self.git("checkout", "-q", "-b", "feature")

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args], cwd=self.repo,
                       env=StagedChangedTests.env(), check=True, capture_output=True)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def edit(self, path, old, new):
        f = self.repo / path
        f.write_text(f.read_text().replace(old, new))

    def main_moves_on(self):
        """A commit on main after the branch was cut: it touches a navigation scene and the doc's first rule."""
        self.git("checkout", "-q", "main")
        self.edit("scenes/navigation/n.gd", "Node", "Node2D")
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, as main has it.")
        self.commit("main moves on")
        self.git("checkout", "-q", "feature")

    def run_wrapper(self, *args, **env):
        env = {"GAME_TEST_VON_PORT": str(free_port()), **env}
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--no-lint", "--jobs=1", *args], cwd=self.repo,
                           capture_output=True, text=True, timeout=120,
                           env=StagedChangedTests.env(GODOT=str(self.fake), FAKE_SCENARIO="clean", TMPDIR=str(self.state), **env))
        return r.returncode, r.stdout + r.stderr

    def lines(self, *args, **env):
        code, out = self.run_wrapper(*args, **env)
        self.assertEqual(code, 0, out)
        return [ln for ln in out.splitlines() if ln.startswith(("selection:", "== ", "No ", "NOTE "))]

    def test_it_maps_the_committed_the_uncommitted_and_the_untracked_files_since_the_merge_base(self):
        self.edit("scenes/ui/u.gd", "Node", "Control")
        self.commit("a committed scene edit")
        with open(self.repo / "tests/ai/x_test.gd", "w") as f:
            f.write("# uncommitted\n")
        (self.repo / "tests/audio").mkdir()
        (self.repo / "tests/audio/y_test.gd").write_text("")  # untracked
        self.assertEqual(self.lines("--changed=main"),
                         ["== ui ==", "selection: --domain=ui", "== ai/x,audio/y ==", "selection: --id=ai/x,audio/y"])

    def test_what_main_gained_after_the_branch_was_cut_is_not_the_branchs_change(self):
        self.edit("scenes/ui/u.gd", "Node", "Control")
        self.commit("a committed scene edit")
        self.main_moves_on()
        self.assertEqual(self.lines("--changed=main"), ["== ui ==", "selection: --domain=ui"],
                         "not navigation (main's commit), whose diff against main's tip would show it")

    def test_a_ref_on_the_branch_itself_has_nothing_committed_to_map(self):
        self.edit("scenes/ui/u.gd", "Node", "Control")
        self.commit("a committed scene edit")
        self.assertEqual(self.lines("--changed=HEAD"), ["No changed file maps to any tests (affected: none)."])

    def test_a_spec_paragraph_changed_in_a_commit_runs_the_tests_it_names(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.commit("reword the first rule")
        self.assertEqual(self.lines("--changed=main"),
                         [self.HEADER, "selection: --id=ai/alpha_one,physics/beta_two --repeat=5"])
        self.assertEqual(self.lines("--changed"), ["No changed file maps to any tests (affected: none)."],
                         "a bare --changed reads the uncommitted change only")

    def test_a_spec_paragraph_changed_on_main_only_runs_nothing_and_an_uncommitted_one_does(self):
        self.main_moves_on()
        self.assertEqual(self.lines("--changed=main"), ["No changed file maps to any tests (affected: none)."])
        self.edit("docs/spec.md", "Prose that names nothing.", "Prose that names nothing, reworded.")
        self.edit("docs/spec.md", "Prose of the third.", "Prose of the third, reworded.")
        self.assertEqual(self.lines("--changed=main"), ["NOTE docs/spec.md:6: changed paragraph names no test",
                                                        "NOTE unknown test name in docs/spec.md:9: no_such_test",
                                                        "No changed file maps to any tests (affected: none)."])

    def test_skip_domain_and_repeat_work_as_for_a_bare_changed(self):
        self.edit("docs/spec.md", "Prose of the first rule.", "Prose of the first rule, reworded.")
        self.commit("reword the first rule")
        self.assertEqual(self.lines("--changed=main", "--skip-domain=physics", "--repeat=9"),
                         [self.HEADER, "selection: --id=ai/alpha_one --repeat=9 --skip-domain=physics"])

    def test_staged_with_a_ref_is_refused_with_a_reason_and_nothing_runs(self):
        code, out = self.run_wrapper("--changed=main", "--staged")
        self.assertEqual(code, 2, out)
        self.assertIn("--changed=main --staged", out)
        self.assertIn("refused", out)
        self.assertNotIn("selection:", out)
        self.assertEqual(self.run_wrapper("--staged", "--changed=main")[0], 2, "in either order")

    def test_an_unknown_ref_is_refused_with_a_reason_and_nothing_runs(self):
        for ref in ("no-such-ref", ""):
            with self.subTest(ref=ref):
                code, out = self.run_wrapper(f"--changed={ref}")
                self.assertEqual(code, 2, out)
                self.assertIn(f"--changed={ref}: unknown revision", out)
                self.assertNotIn("selection:", out)

    def test_a_ref_with_no_common_history_is_refused_with_a_reason_before_the_lint_and_nothing_runs(self):
        self.git("checkout", "-q", "--orphan", "unrelated")
        self.git("commit", "-q", "--allow-empty", "-m", "a root of its own")
        self.git("checkout", "-q", "-f", "feature")
        # This repo has no tools/lint.sh: a lint that ran would fail the run (exit 1), not refuse it (2).
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--changed=unrelated"], cwd=self.repo,
                           capture_output=True, text=True, timeout=120,
                           env=StagedChangedTests.env(GODOT=str(self.fake), TMPDIR=str(self.state)))
        out = r.stdout + r.stderr
        self.assertEqual(r.returncode, 2, out)
        self.assertIn("--changed=unrelated: no common history with HEAD (refused)", out)
        self.assertNotIn("selection:", out)

    def test_a_ref_is_refused_before_the_lint_runs(self):
        # This repo has no tools/lint.sh: a lint that ran would fail the run (exit 1), not refuse it (2).
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--changed=nope"], cwd=self.repo,
                           capture_output=True, text=True, timeout=120,
                           env=StagedChangedTests.env(GODOT=str(self.fake), TMPDIR=str(self.state)))
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("--changed=nope: unknown revision", r.stdout + r.stderr)

    def test_a_ref_with_base_is_refused(self):
        code, out = self.run_wrapper("--changed=main", "--base=main", "--id=ai/x")
        self.assertEqual(code, 2, out)
        self.assertIn("--base=main", out)

    def test_a_bare_changed_and_changed_staged_read_head_and_the_index_as_before(self):
        self.edit("scenes/ui/u.gd", "Node", "Control")
        self.commit("a committed scene edit")
        with open(self.repo / "tests/ai/x_test.gd", "w") as f:
            f.write("# staged\n")
        self.git("add", "tests/ai/x_test.gd")
        with open(self.repo / "tests/physics/beta_two_test.gd", "w") as f:
            f.write("# not staged\n")
        self.assertEqual(self.lines("--changed"), ["== ai/x,physics/beta_two ==", "selection: --id=ai/x,physics/beta_two"],
                         "the committed ui edit is no uncommitted change")
        self.assertEqual(self.lines("--changed", "--staged"), ["== ai/x ==", "selection: --id=ai/x"])


FAKE_CONCURRENT_GODOT = r"""#!/usr/bin/env bash
# Stands in for Godot: records how many fake engines run at once (a file per running one in $FAKE_CONC_DIR, counted
# after it exists), stays alive $FAKE_SLEEP seconds, then writes a passing report (with FAKE_EMPTY, none: no test found).
for a in "$@"; do [ "$a" = "--import" ] && exit 0; done
log=""; out=""
while [ $# -gt 0 ]; do
  case "$1" in --log-file) log="$2"; shift ;; --out=*) out="${1#--out=}" ;; esac
  shift
done
echo "Godot Engine v4.4" > "$log"
# gdUnit with a selection that holds no test: it says so and writes no report.
if [ -n "$FAKE_EMPTY" ]; then echo "No test cases found, abort test run!"; exit 0; fi
touch "$FAKE_CONC_DIR/running.$$"
ls "$FAKE_CONC_DIR" | grep -c '^running\.' >> "$FAKE_CONC_DIR/counts"
sleep "${FAKE_SLEEP:-1}"
rm -f "$FAKE_CONC_DIR/running.$$"
printf '{"results": [{"id": "a/x", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
echo "1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap"
exit 0
"""

SLOT_TOOL = ROOT / "tools" / "godot_slot.py"
SLOT_LOCK_AT = 1 << 20  # godot_slot.LOCK_AT: Windows locks this one byte, far past the pid text a slot file holds
# A process that holds a slot as godot_slot does: the slot file's lock (flock on a POSIX system, the byte-range lock on
# Windows), then the pid it is given in the file, then it sleeps. The lock line is the only part that differs.
if sys.platform == "win32":
    HOLDER_LOCK = ("import msvcrt\n"
                   "fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT | os.O_BINARY, 0o644)\n"
                   f"os.lseek(fd, {SLOT_LOCK_AT}, os.SEEK_SET)\n"
                   "msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)\n"
                   "os.lseek(fd, 0, os.SEEK_SET)\n")
else:
    HOLDER_LOCK = ("import fcntl\n"
                   "fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o644)\n"
                   "fcntl.flock(fd, fcntl.LOCK_EX)\n")
HOLDER = (
    "import os, sys, time\n"
    + HOLDER_LOCK
    + "os.ftruncate(fd, 0)\n"  # as godot_slot.take: an older, longer pid leaves no digits behind
    + "os.write(fd, sys.argv[2].encode())\n"
    "print('held', flush=True)\n"
    "sys.stdin.buffer.read()\n"  # holds until the test lets go (it kills it, or ends and the pipe closes), not on a timer
)


def pool_size():
    """The pool's size: half the cores, at least one."""
    return max(1, (os.cpu_count() or 2) // 2)


def dead_pid():
    """The pid of a process that has ended."""
    p = subprocess.Popen([sys.executable, "-c", "pass"])
    p.wait()
    return p.pid


class Watched:
    """A wrapper process whose output is read as it comes, so a test can wait until the run has said what it is doing
    (a run_tests.sh takes seconds to reach its first line on Windows: a fixed sleep proves nothing about where it is)."""

    def __init__(self, proc):
        self.proc = proc
        self.lines = []
        self.reader = threading.Thread(target=self.read, daemon=True)
        self.reader.start()

    def read(self):
        for line in self.proc.stdout:
            self.lines.append(line)

    def text(self):
        return "".join(self.lines)

    def wait_for(self, text, timeout=120):
        """Whether `text` has been printed, waiting for it while the process runs."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if text in self.text():
                return True
            if self.proc.poll() is not None:
                self.reader.join(10)
                return text in self.text()
            time.sleep(0.05)
        return False

    def finish(self, timeout=60):
        self.proc.wait(timeout)
        self.reader.join(10)
        self.proc.stdout.close()
        return self.text()


class SlotPoolTests(unittest.TestCase):
    """The machine-wide pool of Godot slots (tools/godot_slot.py, GAME_TEST_SLOT_DIR) around a fake Godot that
    records how many engines run at once, and a fake `uptime` on PATH."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="slot_pool_"))
        cls.fake = cls.tmp / "fakegodot"
        cls.fake.write_text(FAKE_CONCURRENT_GODOT)
        cls.fake.chmod(0o755)
        cls.bin = cls.tmp / "bin"
        cls.bin.mkdir()
        (cls.bin / "uptime").write_text('#!/bin/sh\necho " 0:31  up 5 days,  6:20, 22 users, load averages: 7.77 13.70 13.61"\n')
        (cls.bin / "uptime").chmod(0o755)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        self.work = Path(tempfile.mkdtemp(dir=self.tmp))
        self.slots = self.work / "slots"
        self.slots.mkdir()
        self.conc = self.work / "conc"
        self.conc.mkdir()
        self.holders = []
        self.addCleanup(self.release_holders)

    HOLDER_END_SECONDS = 30  # what a killed holder gets to end

    def release_holders(self):
        """Kill and reap every holder, going on past an error so one bad holder does not keep the others, then check
        that every holder's pid has ended: one still running is killed by its pid and fails the test. Errors are raised
        last."""
        holders, self.holders = self.holders, []  # each is checked once: a released pid may be another process's later
        errors = []
        for h in holders:
            for step in (h.kill, lambda: h.wait(timeout=self.HOLDER_END_SECONDS), h.stdout.close, h.stdin.close):
                try:
                    step()
                except Exception as err:
                    errors.append(err)
        for h in holders:
            h.poll()  # reaps an ended holder: a zombie counts as alive
        left = [h for h in holders if pidalive.alive(h.pid)]
        for h in left:
            try:
                os.kill(h.pid, getattr(signal, "SIGKILL", signal.SIGTERM))  # on Windows either is TerminateProcess
                h.wait(timeout=self.HOLDER_END_SECONDS)
            except (OSError, subprocess.TimeoutExpired) as err:
                errors.append(err)
        if left:
            self.fail(f"holder pids {[h.pid for h in left]} outlived their release (killed by pid); errors: {errors}")
        if errors:
            raise errors[0] if len(errors) == 1 else ExceptionGroup("release_holders", errors)

    def env(self, **extra):
        env = {k: v for k, v in os.environ.items() if k not in ("GAME_TEST_JOBS", "GAME_TEST_CHANGED_FILES")}
        return dict(env, GODOT=str(self.fake), TMPDIR=str(self.work), GAME_TEST_SLOT_DIR=str(self.slots),
                    GAME_TEST_SLOT_POLL="0.05", FAKE_CONC_DIR=str(self.conc), PATH=f"{self.bin}{os.pathsep}{os.environ['PATH']}",
                    **{"FAKE_SLEEP": "1", **extra})

    def wrapper(self, *args, **env):
        """A run_tests.sh process (not yet waited for)."""
        return subprocess.Popen(["bash", str(RUN), "--no-lint", *args], cwd=ROOT, env=self.env(**env),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def run_wrapper(self, *args, timeout=60, **env):
        out, _ = self.wrapper(*args, **env).communicate(timeout=timeout)
        return out

    # How long a fake engine stays up: long enough for every other one to start (a process takes a second or two to start
    # on Windows, so all the slots are taken at one moment only when each engine outlasts the starting of the rest).
    DWELL = "15" if WINDOWS else "1"

    def peak(self):
        counts = (self.conc / "counts").read_text().split()
        return max(int(c) for c in counts)

    def hold(self, index, pid):
        """A live process holding slot `index` whose lock file names `pid`."""
        proc = subprocess.Popen([sys.executable, "-c", HOLDER, str(self.slots / f"slot{index}.lock"), str(pid)],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.holders.append(proc)
        self.assertEqual(proc.stdout.readline().strip(), "held")
        return proc

    def slot_tool(self, *args):
        r = subprocess.run([sys.executable, "-I", str(SLOT_TOOL), *args], env=self.env(), capture_output=True,
                           text=True, timeout=30)
        return r.returncode, r.stdout.strip()

    def ids(self, n):
        return "--id=" + ",".join(f"a/t{i}" for i in range(n))

    def test_a_holder_names_only_its_own_pid_over_an_older_longer_one(self):
        (self.slots / "slot0.lock").write_text("9" * 9)  # a dead pid with more digits than any live one here
        self.hold(0, os.getpid())
        self.assertEqual(self.slot_tool("status"), (0, f"1 {pool_size()}"), "the slot a live holder holds counts as taken")

    def test_two_concurrent_runs_never_hold_more_godot_processes_than_the_pool(self):
        size = pool_size()
        runs = [self.wrapper(f"--jobs={size}", self.ids(size), FAKE_SLEEP=self.DWELL) for _ in range(2)]
        outs = [r.communicate(timeout=300)[0] for r in runs]
        self.assertEqual([r.returncode for r in runs], [0, 0], outs)
        self.assertEqual(self.peak(), size, "the pool is used up and never passed")
        self.assertTrue(any("waiting for a Godot slot" in o for o in outs), "the run that had to wait says so\n" + "\n".join(outs))

    def test_a_muted_run_still_says_it_waits_when_the_notice_fd_does_not_reach_it(self):
        """The first-run import's call: the engine's output is dropped, the wait is not, also when the notice fd is not
        open in godot_slot.py (Windows: Git Bash's fd 3 does not reach it, so the notice goes to its stderr)."""
        size = pool_size()
        for i in range(size):
            self.hold(i, os.getpid())
        noisy = "import sys; print('engine out'); print('engine err', file=sys.stderr)"
        run = Watched(subprocess.Popen(
            [sys.executable, "-I", str(SLOT_TOOL), "run", "--notice-fd=99", "--mute", "--", sys.executable, "-c", noisy],
            env=self.env(), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True))
        self.assertTrue(run.wait_for("waiting for a Godot slot"), "no slot is free: it says it waits\n" + run.text())
        self.release_holders()
        out = run.finish()
        self.assertEqual((run.proc.returncode, out), (0, f"waiting for a Godot slot ({size} of {size} taken)\n"))

    def test_the_first_run_import_says_it_waits_and_shows_nothing_of_the_engine(self):
        """A fresh checkout (no .godot/) imports first, behind a slot. Run with fd 3 closed, so that the notice fd does
        not reach godot_slot.py on any system, as Git Bash's does not on Windows."""
        repo = self.work / "fresh"
        tools = repo / "tools"
        tools.mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        copy_setup(repo)
        script = (tools / "run_tests.sh").read_text(encoding="utf-8")
        self.assertEqual(script.count("\nexec 3>&2 "), 1, "premise: the one line that opens fd 3")
        (tools / "run_tests.sh").write_text(script.replace("\nexec 3>&2 ", "\nexec 3>&- "), encoding="utf-8", newline="\n")
        imported = self.work / "imported"
        fake = self.work / "noisy_godot"
        fake.write_text(FAKE_CONCURRENT_GODOT.replace(
            '[ "$a" = "--import" ] && exit 0;',
            f'[ "$a" = "--import" ] && {{ echo engine-out; echo engine-err >&2; touch "{imported.as_posix()}"; exit 0; }};'),
            newline="\n")
        fake.chmod(0o755)
        size = pool_size()
        for i in range(size):
            self.hold(i, os.getpid())
        run = Watched(subprocess.Popen(["bash", str(tools / "run_tests.sh"), "--no-lint", "--list"], cwd=repo,
                                       env=dict(self.env(), GODOT=str(fake)), stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True))
        waiting = run.wait_for("waiting for a Godot slot", timeout=60)
        early = imported.exists()  # the list waits too: an import that took no slot has run by now
        self.release_holders()
        out = run.finish()
        self.assertTrue(waiting, "no slot is free: the import says it waits\n" + out)
        self.assertFalse(early, "the import waits behind the slot\n" + out)
        self.assertIn("importing the project", out)
        self.assertTrue(imported.exists(), "premise: the import ran\n" + out)
        self.assertNotRegex(out, "engine-(out|err)", "the import's own output is not shown")

    def test_a_process_waiting_for_a_slot_says_how_many_are_taken_once(self):
        size = pool_size()
        for i in range(size):
            self.hold(i, os.getpid())
        run = Watched(self.wrapper("--jobs=1", self.ids(1)))
        self.assertTrue(run.wait_for("waiting for a Godot slot"), "no slot is free: it waits\n" + run.text())
        self.assertIsNone(run.proc.poll(), "no slot is free: it waits")
        self.release_holders()
        out = run.finish()
        self.assertEqual(run.proc.returncode, 0, out)
        self.assertEqual(out.count("waiting for a Godot slot"), 1, out)
        self.assertIn(f"waiting for a Godot slot ({size} of {size} taken)", out)

    def test_a_listing_takes_a_slot_too(self):
        size = pool_size()
        for i in range(size):
            self.hold(i, os.getpid())
        run = Watched(self.wrapper("--list"))
        self.assertTrue(run.wait_for("waiting for a Godot slot"), "--list is an engine process: it waits for a slot\n" + run.text())
        self.assertIsNone(run.proc.poll(), "--list is an engine process: it waits for a slot")
        self.release_holders()
        run.finish()

    def test_game_test_jobs_caps_auto_and_an_explicit_count(self):
        size = pool_size()
        many = self.ids(size + 4)  # more tests than slots, or the shard count is capped by the tests, not the pool
        cases = (("auto", "2", min(2, size)), ("auto", "100", size), ("5", "2", 2), ("2", "5", 2))
        for jobs, cap, expected in cases:
            with self.subTest(jobs=jobs, cap=cap):
                out = self.run_wrapper(f"--jobs={jobs}", many, GAME_TEST_JOBS=cap, FAKE_SLEEP="0")
                self.assertEqual(WrapperTests.shards(out), expected, out)
        out = self.run_wrapper(GAME_TEST_JOBS="1", FAKE_SLEEP="0")
        self.assertEqual(WrapperTests.shards(out), 1, "a whole-suite run's default is capped too\n" + out)
        self.assertEqual(self.run_wrapper("--jobs=2", many, GAME_TEST_JOBS="zero", timeout=30).count("passed,"), 0)

    def test_auto_takes_the_free_slots_and_at_least_one(self):
        size = pool_size()
        self.assertEqual(self.slot_tool("free"), (0, str(size)))
        for i in range(size - 1):
            self.hold(i, os.getpid())
        self.assertEqual(self.slot_tool("free"), (0, "1"))
        out = self.run_wrapper("--jobs=auto", self.ids(size + 4), FAKE_SLEEP="0")
        self.assertEqual(WrapperTests.shards(out), 1, "one slot is free: one shard\n" + out)
        self.hold(size - 1, os.getpid())
        self.assertEqual(self.slot_tool("free"), (0, "0"))
        self.release_holders()
        out = self.run_wrapper("--jobs=auto", self.ids(size + 4), FAKE_SLEEP="0")
        self.assertEqual(WrapperTests.shards(out), size if size > 1 else 1, out)

    @unittest.skipIf(WINDOWS, "Windows: the slot's lock is held by godot_slot's own `run` process, which never lets an engine "
                              "inherit it, so no live lock can name a dead pid (and a file open elsewhere cannot be replaced)")
    def test_a_lock_file_left_by_a_dead_pid_is_reclaimed(self):
        size = pool_size()
        gone = dead_pid()
        for i in range(size):  # held by an orphan that outlived the engine whose pid the file names
            self.hold(i, gone)
        self.assertEqual(self.slot_tool("free"), (0, str(size)), "every slot names a dead pid: all are free")
        out = self.run_wrapper("--jobs=1", self.ids(1), FAKE_SLEEP="0", timeout=30)
        self.assertNotIn("waiting for a Godot slot", out)
        self.assertIn("1 passed", out)

    def test_a_slot_just_locked_whose_file_still_names_the_previous_dead_pid_is_not_reclaimed(self):
        # The winner of a slot holds the lock a moment before it writes its pid: a probe must not take that for an orphan's.
        size = pool_size()
        gone = dead_pid()
        slow = (HOLDER.replace("os.write(fd, sys.argv[2].encode())\n",
                               "os.write(fd, sys.argv[2].encode())\nprint('held', flush=True)\ntime.sleep(0.03)\n"
                               "os.ftruncate(fd, 0)\nos.lseek(fd, 0, os.SEEK_SET)\nos.write(fd, str(os.getpid()).encode())\n").replace("print('held', flush=True)\nsys.stdin.buffer.read()", "sys.stdin.buffer.read()"))
        for i in range(size):
            proc = subprocess.Popen([sys.executable, "-c", slow, str(self.slots / f"slot{i}.lock"), str(gone)],
                                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
            self.holders.append(proc)
            self.assertEqual(proc.stdout.readline().strip(), "held")
        self.assertEqual(self.slot_tool("free"), (0, "0"), "every slot is held by a process that is alive")

    def test_the_header_and_the_merged_totals_print_the_one_minute_load(self):
        out = self.run_wrapper("--jobs=2", self.ids(2), FAKE_SLEEP="0")
        lines = out.splitlines()
        header = next((l for l in lines if l.startswith("load ")), None)
        self.assertIsNotNone(header, out)
        self.assertTrue(header.startswith("load 7.77"), header)
        self.assertLess(lines.index(header), next(i for i, l in enumerate(lines) if "passed," in l), "before the tests")
        totals = next(l for l in lines if re.match(r"^\d+ passed, ", l))
        self.assertRegex(totals, r"  load 7\.77$")

    def end_for_certain(self, proc):
        """Ends a deliberately broken holder at cleanup, whatever the test stubbed on it and the check missed."""
        self.addCleanup(subprocess.Popen.wait, proc, 30)
        self.addCleanup(subprocess.Popen.kill, proc)

    def test_a_holder_that_outlives_its_release_fails_the_test_and_is_ended(self):
        # The leak: a "holder" that does not end when its pipes close, and a kill that does nothing.
        leaker = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"], stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, text=True)
        self.end_for_certain(leaker)
        leaker.kill = lambda: None
        self.holders.append(leaker)
        self.HOLDER_END_SECONDS = 1
        with self.assertRaisesRegex(AssertionError, rf"{leaker.pid}.*outlived their release"):
            self.release_holders()
        self.assertFalse(pidalive.alive(leaker.pid), "the check ends what it found")

    def test_one_holder_that_errors_does_not_keep_the_others(self):
        bad = self.hold(0, os.getpid())
        good = self.hold(1, os.getpid())
        self.end_for_certain(bad)
        self.end_for_certain(good)

        def kill_then_raise():
            subprocess.Popen.kill(bad)
            raise OSError("this holder's kill is broken")

        bad.kill = kill_then_raise
        with self.assertRaisesRegex(OSError, "this holder's kill is broken"):
            self.release_holders()
        self.assertIsNotNone(good.poll(), "the holder after the bad one is released")

    def running_engines(self):
        return [int(f.name.split(".")[1]) for f in self.conc.glob("running.*")]

    @unittest.skipIf(WINDOWS, "Windows: there is no SIGTERM to catch (os.kill ends the wrapper with TerminateProcess, no trap "
                              "runs) and the fake engine's $$ is an MSYS pid, not the Windows pid the test looks for")
    def test_a_terminated_wrapper_stops_the_engines_of_its_shards(self):
        # SIGTERM to the wrapper's pid alone: the shards are its background jobs, their engines grandchildren.
        run = self.wrapper("--jobs=2", self.ids(2), FAKE_SLEEP="600")
        self.addCleanup(lambda: [os.kill(p, 9) for p in self.running_engines() if SlotPoolTests.alive(p)])
        self.addCleanup(lambda: run.poll() is None and run.kill())
        deadline = time.monotonic() + 120
        while len(self.running_engines()) < min(2, pool_size()) and time.monotonic() < deadline:
            time.sleep(0.1)
        engines = self.running_engines()
        self.assertEqual(len(engines), min(2, pool_size()), "premise: the shards' engines run")
        os.kill(run.pid, signal.SIGTERM)
        deadline = time.monotonic() + 120
        while time.monotonic() < deadline and (run.poll() is None or any(self.alive(p) for p in engines)):
            time.sleep(0.1)
        self.assertEqual(run.returncode, 143, "the wrapper ended")
        self.assertEqual([p for p in engines if self.alive(p)], [], "no shard engine is left")

    @staticmethod
    def alive(pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        return True

    def test_a_single_process_runs_totals_line_prints_the_load_too(self):
        for args in (["--jobs=1", self.ids(1)], ["--id=a/x"], ["--jobs=1", "--repeat=1", "--id=a/x"]):
            with self.subTest(args=args):
                out = self.run_wrapper(*args, FAKE_SLEEP="0")
                totals = [l for l in out.splitlines() if re.match(r"^\d+ passed, ", l)]
                self.assertEqual(len(totals), 1, out)
                self.assertRegex(totals[0], r"^1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  load 7\.77$")

    def test_a_run_with_no_test_prints_the_load_on_its_totals_line_too(self):
        out = self.run_wrapper("--jobs=1", "--id=a/x", FAKE_SLEEP="0", FAKE_EMPTY="1")
        self.assertRegex(out, r"(?m)^0 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  load 7\.77$")


FAKE_PHASES_GODOT = r"""#!/usr/bin/env bash
# Stands in for Godot: logs `start <selection args>` and, after $FAKE_SLEEP seconds, `end <selection args>` to $FAKE_LOG, and
# writes a report of one passing test: perf/p for a run of the perf domain alone, a/s<shard> for a shard.
for a in "$@"; do [ "$a" = "--import" ] && exit 0; done
log=""; out=""; sel=""; id="a/whole"
while [ $# -gt 0 ]; do
  case "$1" in
    --log-file) log="$2"; shift ;;
    --out=*) out="${1#--out=}" ;;
    --shard=*) sel="$sel $1"; id="a/s${1#--shard=}" ;;
    --domain=perf) sel="$sel $1"; id="perf/p" ;;
    --id=*|--domain=*|--skip-domain=*|--repeat=*) sel="$sel $1" ;;
  esac
  shift
done
echo "Godot Engine v4.4" > "$log"
echo "start$sel" >> "$FAKE_LOG"
sleep "${FAKE_SLEEP:-0.5}"
echo "end$sel" >> "$FAKE_LOG"
printf '{"results": [{"id": "%s", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$id" "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
echo "1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap"
exit 0
"""


class PerfPhaseTests(unittest.TestCase):
    """Perf tests are held back from the shards and run after every shard has ended, alone in one process."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="perf_phase_"))
        cls.fake = cls.tmp / "fakegodot"
        cls.fake.write_text(FAKE_PHASES_GODOT)
        cls.fake.chmod(0o755)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        self.work = Path(tempfile.mkdtemp(dir=self.tmp))
        self.log = self.work / "log.txt"

    def run_wrapper(self, *args):
        """(output, the fake engine's log lines, the merged report written for --failed)."""
        env = dict(os.environ, GODOT=str(self.fake), TMPDIR=str(self.work), FAKE_LOG=str(self.log),
                   GAME_TEST_SLOT_DIR=str(self.work / "slots"), GAME_TEST_SLOT_POLL="0.05")
        env.pop("GAME_TEST_JOBS", None)
        r = subprocess.run(["bash", str(RUN), "--no-lint", *args], cwd=ROOT, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        report = next(self.work.glob("example_godot_last_report_*.json"), None)
        lines = self.log.read_text().splitlines() if self.log.exists() else []
        return r.stdout + r.stderr, lines, json.loads(report.read_text()) if report else None

    def test_with_shards_perf_runs_after_every_shard_alone_in_one_process(self):
        out, lines, report = self.run_wrapper("--jobs=2")
        starts = [l for l in lines if l.startswith("start")]
        self.assertEqual(sorted(starts[:2]), ["start --shard=0/2 --skip-domain=perf", "start --shard=1/2 --skip-domain=perf"],
                         "the shards leave perf out\n" + "\n".join(lines))
        self.assertEqual(starts[2:], ["start --domain=perf"], "then one process of the perf tests alone")
        perf_start = lines.index("start --domain=perf")
        self.assertEqual(sorted(lines[:perf_start].count(f"end --shard={i}/2 --skip-domain=perf") for i in (0, 1)), [1, 1],
                         "both shards have ended before it starts")
        self.assertRegex(out, r"(?m)^3 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  \(2 shards\)  load [0-9.]+$")
        self.assertEqual(sorted(r["id"] for r in report["results"]), ["a/s0/2", "a/s1/2", "perf/p"],
                         "the perf result is in the merged report --failed reads")

    def test_repeat_applies_to_the_perf_phase_too(self):
        _, lines, _ = self.run_wrapper("--jobs=2", "--repeat=3")
        self.assertIn("start --repeat=3 --domain=perf", lines)

    def test_nothing_is_held_back_with_one_process_or_a_selection_without_perf(self):
        for args in (["--jobs=1"], ["--id=a/x,b/y", "--jobs=1"], ["--domain=perf", "--jobs=2"], ["--id=perf/p", "--jobs=2"]):
            with self.subTest(args=args):
                self.log.unlink(missing_ok=True)
                _, lines, _ = self.run_wrapper(*args)
                self.assertEqual(len([l for l in lines if l.startswith("start")]), 1, lines)
                self.assertNotIn("--skip-domain=perf", " ".join(lines))
        self.log.unlink(missing_ok=True)
        _, lines, _ = self.run_wrapper("--domain=ai,physics", "--jobs=2")
        self.assertEqual(len([l for l in lines if l.startswith("start")]), 2, "no perf phase when perf is not selected")

    def test_failed_starts_a_perf_phase_only_when_a_perf_test_failed(self):
        self.run_wrapper("--id=a/x")  # leaves the checkout's last report in the temp dir
        report = next(self.work.glob("example_godot_last_report_*.json"))
        for status, phases in (("PASS", 0), ("FAIL", 1)):
            with self.subTest(perf_record=status):
                self.log.unlink(missing_ok=True)
                report.write_text(json.dumps({"results": [{"id": "ai/x", "status": "FAIL"}, {"id": "perf/p", "status": status}]}))
                _, lines, _ = self.run_wrapper("--jobs=2", "--failed")
                self.assertEqual(sum(1 for l in lines if l.startswith("start") and "--shard" not in l), phases, lines)

    def test_the_perf_phase_runs_the_perf_part_of_a_mixed_selection(self):
        _, lines, _ = self.run_wrapper("--domain=ai,perf", "--jobs=2")
        starts = [l for l in lines if l.startswith("start")]
        self.assertEqual(starts[-1], "start --domain=perf", "the domains are narrowed to perf, not added to")
        self.assertTrue(all("--skip-domain=perf" in l for l in starts[:-1]))


FAKE_PERF_GODOT = r"""#!/usr/bin/env bash
# Stands in for Godot: notes its pid in $FAKE_SELF_PIDS (the fake ps lists it as a busy engine, as the real one lists
# every engine), prints a PERF line and a perf test's verdict line, and writes a report of that one passing test (perf/p for
# a run of the perf domain, a/s<shard> otherwise); with FAKE_JSON set, the `JSON:` line the batch prints under --json.
for a in "$@"; do [ "$a" = "--import" ] && exit 0; done
log=""; out=""; id="a/whole"; shard=""
while [ $# -gt 0 ]; do
  case "$1" in
    --log-file) log="$2"; shift ;;
    --out=*) out="${1#--out=}" ;;
    --shard=*) shard="${1#--shard=}"; id="a/s$shard" ;;
    --domain=perf|--id=perf/*) id="perf/p" ;;
  esac
  shift
done
echo "Godot Engine v4.4" > "$log"
echo $$ >> "$FAKE_SELF_PIDS"
echo "start $id" >> "$FAKE_LOG"
sleep "${FAKE_SLEEP:-0.3}"
echo "PERF $id frame 3.20 (budget 8.00)"
echo "PASS    $id  (1.0s sim, 20 ms)"
printf '{"results": [{"id": "%s", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$id" "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
echo "1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap"
[ -n "$FAKE_JSON" ] && echo "JSON: {\"results\":[{\"id\":\"$id\",\"status\":\"PASS\"}],\"stray_logs\":[]}"
exit 0
"""

# The machine's processes: the real `ps` without the real engines, plus the run's own engines (those in $FAKE_SELF_PIDS
# that live, busy) and the others $FAKE_OTHERS lists, one per line: `<pid>` a busy engine, `<pid> idle` an idle editor (it burns 22 percent of a core, as one does),
# `<pid> mcp` a busy godot-mcp server (a node process). A busy one burns a core: its cpu time is the clock's.
FAKE_PS = r"""#!/usr/bin/env python3
import os, subprocess, sys, time
if os.environ.get("FAKE_PS_FAIL") and any(a in ("comm=", "ucomm=") for a in sys.argv):
    sys.exit(1)
real = subprocess.run(["/bin/ps"] + sys.argv[1:], capture_output=True, text=True).stdout.splitlines()
if not any(a in ("comm=", "ucomm=") for a in sys.argv):
    print("\n".join(real))
    sys.exit(0)
def clock(seconds):
    return "%d:%02d:%05.2f" % (seconds // 3600, seconds % 3600 // 60, seconds % 60)
rows = [l for l in real if not l.split(None, 3)[-1].lower().startswith("godot")]
parents = {l.split()[0]: l.split()[1] for l in real}
def read(path):
    try:
        return open(path).read().split("\n")
    except OSError:
        return []
for pid in read(os.environ["FAKE_SELF_PIDS"]):
    if pid and pid in parents:
        rows.append("%s %s %s Godot" % (pid, parents[pid], clock(time.time())))
for line in read(os.environ["FAKE_OTHERS"]):
    pid, _, kind = line.partition(" ")
    if pid:
        name = "node" if kind == "mcp" else "Godot"
        rows.append("%s 1 %s %s" % (pid, clock(0.22 * time.time() if kind == "idle" else time.time()), name))
print("\n".join(rows))
"""


# The Windows busy count reads the real process table (a Toolhelp snapshot, each engine's cpu time), not a `ps` on PATH.
FAKE_PS_SKIP = ("these tests fake the POSIX `ps` command, which the Windows busy count does not run: covered by "
                "test_godot_slot (an injected snapshot)")


class QuietGateTests(unittest.TestCase):
    """`--quiet`: the perf tests wait for a quiet machine (a fake `uptime` and `ps` on PATH, a minute scaled down),
    run anyway on the timeout with their results marked `loaded`; every PERF line carries the load and the busy other
    Godot processes."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="quiet_gate_"))
        cls.fake = cls.tmp / "fakegodot"
        cls.fake.write_text(FAKE_PERF_GODOT)
        cls.fake.chmod(0o755)
        cls.bin = cls.tmp / "bin"
        cls.bin.mkdir()
        (cls.bin / "uptime").write_text('#!/bin/sh\necho " 0:31  up 5 days, 22 users, load averages: $(cat "$FAKE_LOAD") 13.70 13.61"\n')
        (cls.bin / "ps").write_text(FAKE_PS)
        for f in ("uptime", "ps"):
            (cls.bin / f).chmod(0o755)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        self.work = Path(tempfile.mkdtemp(dir=self.tmp))
        self.load, self.others = self.work / "load", self.work / "others"
        self.log = self.work / "log"
        self.set_machine(load="9.00", others=[4000001, 4000002])

    def set_machine(self, load, others):
        self.load.write_text(load)
        self.others.write_text("".join(f"{p}\n" for p in others))

    # Windows reads the process table through Win32 calls that take seconds on a loaded machine (a look at the busy engines
    # reads it twice, and the wrapper takes as long to start), so whatever waits for a run waits several times as long there.
    SLOW = 5 if WINDOWS else 1

    def start(self, *args, **given):
        env = dict({k: v for k, v in os.environ.items() if k != "GAME_TEST_JOBS"}, GODOT=str(self.fake), TMPDIR=str(self.work),
                   FAKE_LOAD=str(self.load), FAKE_OTHERS=str(self.others), FAKE_SELF_PIDS=str(self.work / "self"),
                   FAKE_LOG=str(self.log), GAME_TEST_SLOT_DIR=str(self.work / "slots"), PATH=f"{self.bin}{os.pathsep}{os.environ['PATH']}",
                   GAME_TEST_QUIET_MINUTE="0.3", GAME_TEST_QUIET_POLL="0.05", GAME_TEST_SLOT_POLL="0.05",
                   GAME_TEST_BUSY_SAMPLE="0.1")
        env.update(given)
        return subprocess.Popen(["bash", str(RUN), "--no-lint", *args], cwd=ROOT, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True)

    def finish(self, proc, timeout=60):
        out = proc.communicate(timeout=timeout * self.SLOW)[0]
        report = json.loads(next(self.work.glob("example_godot_last_report_*.json")).read_text())
        return out, {r["id"]: r for r in report["results"]}

    def test_the_conf_holds_the_threshold_the_timeout_and_what_makes_a_godot_busy(self):
        conf = dict(l.split("=") for l in (ROOT / "tools" / "perf_quiet.conf").read_text().splitlines()
                    if "=" in l and not l.startswith("#"))
        self.assertEqual(conf, {"max_load": "6", "timeout_min": "30", "busy_cpu": "50", "busy_sample_s": "2"})

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_it_waits_for_no_other_busy_godot_and_a_load_under_the_threshold_and_says_so_each_minute(self):
        proc = self.start("--domain=perf", "--quiet")
        time.sleep(1.0)
        self.assertIsNone(proc.poll(), "load 9 and two busy Godot: it waits")
        self.assertFalse(self.log.exists(), "the perf process has not started")
        self.set_machine(load="1.00", others=[4000001])
        time.sleep(0.6)
        self.assertIsNone(proc.poll(), "the load is low but another Godot is busy: still waits")
        self.set_machine(load="5.90", others=[])
        out, results = self.finish(proc)
        self.assertEqual(proc.returncode, 0, out)
        waits = [l for l in out.splitlines() if "waiting for a quiet machine" in l]
        self.assertGreaterEqual(len(waits), 3, "the load and the count again each minute\n" + out)
        self.assertRegex(waits[0], r"load 9\.00.* 2 busy Godot")
        self.assertRegex(waits[-1], r"load 1\.00.* 1 busy Godot")
        self.assertNotIn("loaded", out.replace("waiting", ""), "a quiet machine at last: nothing is marked")
        self.assertNotIn("loaded", results["perf/p"])

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_an_idle_editor_and_a_godot_mcp_server_do_not_hold_the_gate(self):
        self.set_machine(load="1.00", others=["4000001 idle", "4000002 mcp"])
        proc = self.start("--domain=perf", "--quiet=1")
        out, results = self.finish(proc)
        self.assertEqual(proc.returncode, 0, out)
        self.assertNotIn("waiting for a quiet machine", out, "nothing busy runs: the gate clears at once")
        self.assertNotIn("loaded", results["perf/p"])

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_another_worktrees_busy_run_holds_the_gate_beside_an_idle_editor(self):
        self.set_machine(load="1.00", others=["4000001 idle", "4000002 mcp", "4000003"])
        proc = self.start("--domain=perf", "--quiet=1")
        out, results = self.finish(proc)
        self.assertRegex(out, r"waiting for a quiet machine: load 1\.00.* 1 busy Godot")
        self.assertTrue(results["perf/p"]["loaded"], "the busy run never went away: the gate timed out\n" + out)

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_a_machine_whose_processes_cannot_be_read_is_no_quiet_machine(self):
        self.set_machine(load="1.00", others=[])
        proc = self.start("--domain=perf", "--quiet=1", FAKE_PS_FAIL="1")
        out = proc.communicate(timeout=60)[0]
        self.assertEqual(proc.returncode, 2, out)
        self.assertIn("quiet gate failed", out)
        self.assertFalse(self.log.exists(), "no perf test started on a gate that could not look\n" + out)

    def test_a_load_at_the_threshold_is_not_quiet(self):
        self.set_machine(load="6.00", others=[])
        proc = self.start("--domain=perf", "--quiet=1")
        out, results = self.finish(proc)
        self.assertTrue(results["perf/p"]["loaded"], "6 is not under max_load 6: it timed out\n" + out)

    def test_on_the_timeout_it_runs_anyway_and_marks_the_results_loaded(self):
        proc = self.start("--domain=perf", "--quiet=2")
        out, results = self.finish(proc)
        self.assertEqual(proc.returncode, 0, out)
        self.assertIn("quiet gate timed out after 2 min", out)
        self.assertRegex(out, r"(?m)^PASS    perf/p  \(1\.0s sim, 20 ms\)  loaded$")
        self.assertIs(results["perf/p"].get("loaded"), True)

    def test_the_json_line_carries_loaded_where_the_results_are_marked(self):
        out, _ = self.finish(self.start("--domain=perf", "--quiet=1", "--json", FAKE_JSON="1"))
        line = next(l for l in out.splitlines() if l.startswith("JSON: "))
        self.assertEqual([r.get("loaded") for r in json.loads(line[len("JSON: "):])["results"]], [True])
        self.set_machine(load="1.00", others=[])
        out, _ = self.finish(self.start("--domain=perf", "--quiet=1", "--json", FAKE_JSON="1"))
        line = next(l for l in out.splitlines() if l.startswith("JSON: "))
        self.assertEqual([r.get("loaded") for r in json.loads(line[len("JSON: "):])["results"]], [None], "a quiet machine: not marked")

    def test_only_the_perf_process_of_a_sharded_run_waits_and_is_marked(self):
        proc = self.start("--jobs=2", "--quiet=1")
        out, results = self.finish(proc)
        self.assertEqual(proc.returncode, 0, out)
        self.assertEqual(sorted(results), ["a/s0/2", "a/s1/2", "perf/p"])
        self.assertTrue(results["perf/p"].get("loaded"))
        self.assertNotIn("loaded", results["a/s0/2"])
        self.assertNotIn("loaded", results["a/s1/2"])
        self.assertEqual(out.count("quiet gate timed out"), 1, out)
        starts = self.log.read_text().split()
        self.assertEqual(starts[-2:], ["start", "perf/p"], "the shards did not wait for the machine to go quiet")

    def test_a_mixed_single_process_waits_for_the_machine_and_is_marked_too(self):
        # Perf shares the process with other tests when the run is one process: GAME_TEST_JOBS=1, --jobs=1, a list of ids.
        cases = ((["--quiet=1"], {"GAME_TEST_JOBS": "1"}, "a/whole"), (["--jobs=1", "--quiet=1"], {}, "a/whole"),
                 (["--id=perf/p,ai/y", "--quiet=1"], {}, "perf/p"))
        for args, env, result in cases:
            with self.subTest(args=args, env=env):
                out, results = self.finish(self.start(*args, **env))
                self.assertEqual(out.count("quiet gate timed out"), 1, out)
                self.assertTrue(results[result].get("loaded"), out)

    def test_the_minutes_waited_are_printed_to_one_decimal(self):
        minute = "30" if WINDOWS else "0.3"  # a look at the machine takes seconds on Windows, and the first line says it
        out, _ = self.finish(self.start("--domain=perf", "--quiet=2", GAME_TEST_QUIET_MINUTE=minute), timeout=60)
        waits = [l for l in out.splitlines() if "waiting for a quiet machine" in l]
        self.assertTrue(waits, out)
        for line in waits:
            self.assertRegex(line, r"\(none wanted\), \d+\.\d of 2 min$")

    def test_the_harness_self_test_holds_no_perf_test_and_does_not_wait(self):
        out = self.start("--self-test", "--quiet").communicate(timeout=20 * self.SLOW)[0]
        self.assertNotIn("waiting for a quiet machine", out)
        self.assertNotIn("quiet gate timed out", out)

    def test_a_selection_without_perf_does_not_wait(self):
        proc = self.start("--domain=ai", "--quiet")
        out, _ = self.finish(proc, timeout=20)
        self.assertEqual(proc.returncode, 0, out)
        self.assertNotIn("waiting for a quiet machine", out)

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_a_perf_line_carries_the_load_and_the_busy_other_godot_processes(self):
        self.set_machine(load="9.00", others=[4000001, "4000002 idle", "4000003 mcp", 4000004])
        out, _ = self.finish(self.start("--domain=perf"))
        self.assertIn("PERF perf/p frame 3.20 (budget 8.00) (load 9.00, 2 busy Godot)", out.splitlines())
        self.assertIn("PASS    perf/p  (1.0s sim, 20 ms)", out.splitlines(), "the verdict line is as it was")
        self.set_machine(load="0.50", others=[])
        out, _ = self.finish(self.start("--domain=perf"))
        self.assertIn("PERF perf/p frame 3.20 (budget 8.00) (load 0.50, 0 busy Godot)", out.splitlines(),
                      "the run's own engine is not another Godot")

    @unittest.skipIf(WINDOWS, FAKE_PS_SKIP)
    def test_a_shards_perf_line_is_annotated_when_it_is_produced(self):
        out, _ = self.finish(self.start("--jobs=2", "--id=a/x,b/y"))
        self.assertIn("PERF a/s0/2 frame 3.20 (budget 8.00) (load 9.00, 2 busy Godot)", out.splitlines())

    def test_a_bad_quiet_count_is_refused(self):
        proc = self.start("--domain=perf", "--quiet=soon")
        out = proc.communicate(timeout=20 * self.SLOW)[0]
        self.assertEqual(proc.returncode, 2, out)
        self.assertIn("--quiet", out)


class LintReportTests(unittest.TestCase):
    """tools/lint_report.py on crafted logs of the lint scene."""

    def report(self, text, *flags):
        with tempfile.NamedTemporaryFile("w", suffix=".log", delete=False) as f:
            f.write(text)
        try:
            env = {k: v for k, v in os.environ.items() if k != "GODOT"}  # no engine: lines stay candidates
            r = subprocess.run([sys.executable, "-I", str(ROOT / "tools" / "lint_report.py"), f.name, *flags],
                               capture_output=True, text=True, env=env)
        finally:
            os.unlink(f.name)
        return r.returncode, r.stdout

    CLEAN = "Godot Engine\nLINT-PASS2\nLINT> res://a.gd\nLINT> res://b.gd\nLINT-DONE 2\nERROR: leaked at exit\n"

    def test_clean_run_passes_and_ignores_what_the_engine_prints_at_exit(self):
        self.assertEqual(self.report(self.CLEAN)[0], 0)

    def test_quiet_prints_nothing_when_clean(self):
        self.assertEqual(self.report(self.CLEAN, "--quiet"), (0, ""))

    def test_a_warning_is_attributed_to_the_script_printed_before_it(self):
        code, out = self.report("LINT-PASS2\nLINT> res://a.gd\nLINT> res://b.gd\n\x1b[1;31mERROR: 'Integer division, decimal part will be discarded.'\nLINT-DONE 2\n")
        self.assertEqual(code, 1)
        self.assertIn("res://b.gd  (1)", out)
        self.assertNotIn("res://a.gd", out)

    def test_a_parse_error_fails(self):
        code, out = self.report("LINT-PASS2\nLINT> res://a.gd\nSCRIPT ERROR: Parse Error: broken\nLINT-DONE 1\n")
        self.assertEqual(code, 1)
        self.assertIn("broken", out)

    def test_a_lint_that_never_finished_fails(self):
        self.assertEqual(self.report("LINT-PASS2\nLINT> res://a.gd\n")[0], 1)


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class LintEngineTests(unittest.TestCase):
    """The real engine: the project lints clean, and a script with warnings is caught with its exact lines (written
    into a copy of the checkout, so no other run in this worktree sees it)."""

    PROBE = "tests/_harness/zz_lint_probe.gd"

    def lint(self, *args, root=ROOT):
        env = dict(os.environ, GODOT=godot_binary())
        r = subprocess.run(["bash", str(root / "tools" / "lint.sh"), *args], cwd=root, env=env, capture_output=True, text=True, timeout=300)
        return r.returncode, r.stdout + r.stderr

    def test_the_project_is_clean(self):
        code, out = self.lint()
        self.assertEqual(code, 0, out)

    def test_a_script_with_a_parse_error_ends_the_lint_and_leaves_no_engine_running(self):
        # Godot 4.4.1 on Windows broke at a parse error in the `--debug` engine pass again and again, for ever: lint.sh
        # never returned and the engine stayed (tools/lint_engine.py now bounds the pass).
        with tempfile.TemporaryDirectory(prefix="lint_probe_") as tmp:
            copy = copy_checkout(Path(tmp))
            (copy / self.PROBE).write_text("extends Node\n\n\nfunc f() -> void:\n\tprint(\n")
            code, out = self.lint(self.PROBE, root=copy)
            left = subprocess.run([sys.executable, "-I", str(ROOT / "tools" / "proctree.py"), "matching", "--project",
                                   str(copy), "--name", "godot"], capture_output=True, text=True, timeout=300).stdout
        self.assertEqual(code, 1, out)
        self.assertEqual(left.strip(), "", "an engine of the lint is still running:\n" + left)

    def test_warnings_are_found_per_file_with_the_division_pinpointed(self):
        with tempfile.TemporaryDirectory(prefix="lint_probe_") as tmp:
            copy = copy_checkout(Path(tmp))
            (copy / self.PROBE).write_text("extends RefCounted\n\n\nfunc f(wrap: bool) -> int:\n\tvar unused := 1\n\treturn 5 / 2\n")
            code, out = self.lint(self.PROBE, root=copy)
        self.assertEqual(code, 1, out)
        self.assertIn("res://tests/_harness/zz_lint_probe.gd  (4)", out)
        self.assertIn("declared but never used", out)
        self.assertIn("same name as a built-in function", out)
        self.assertIn("[line:col 6:11]", out)


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class GdStyleLintTests(unittest.TestCase):
    """tools/lint.sh runs gdstyle (v0.4.0, fetched by tools/gdstyle.sh): a script `gdstyle fmt --check` would change
    fails it, and so does a line over 100 columns the formatter leaves alone; a formatted script passes.

    gdstyle's quality/* rules (issue #76) are each in exactly one of two tables, read against gdstyle.toml: a rule on
    has a probe that breaks it alone, which tools/lint.sh fails naming the rule; a rule off by decision (its reason
    beside it in gdstyle.toml) has a probe that breaks it, which tools/lint.sh passes."""

    CLEAN = "extends RefCounted\n\n\nfunc total() -> int:\n\tvar a := 1 + 2\n\treturn a\n"
    UNFORMATTED = "extends RefCounted\n\n\nfunc total()->int:\n\tvar a:=1+2\n\treturn a\n"  # no spaces round '+'
    LONG_LINE = "extends RefCounted\n\nconst MESSAGE := \"%s\"\n" % ("a long line only a person can shorten, never the formatter, " * 2)

    QUALITY_ON = {
        "quality/unnecessary-pass": "extends RefCounted\n\n\nfunc f(a: Array) -> void:\n\ta.clear()\n\tpass\n",
        "quality/self-comparison": "extends RefCounted\n\n\nfunc f(a: int) -> bool:\n\treturn a == a\n",
        # A key only known at run time: the same literal key twice is the engine's own parse error.
        "quality/duplicate-dict-key": "extends RefCounted\n\n\nfunc f(key: String) -> Dictionary:\n\treturn { key: 1, key: 2 }\n",
        "quality/duplicated-load": "extends RefCounted\n\n\nfunc f() -> Array:\n"
                                   "\treturn [load(\"res://tools/lint_scripts.gd\"), load(\"res://tools/lint_scripts.gd\")]\n",
        "quality/max-inner-classes": "extends RefCounted\n" + "".join(f"\n\nclass {c}:\n\tvar a := 0\n" for c in "ABCDEF"),
        "quality/no-self-assign": "extends RefCounted\n\nvar count := 0\n\n\nfunc f() -> void:\n\tcount = count\n",
        # After a `break`: the engine's own analyzer warns of a statement after a `return`.
        "quality/unreachable-code": "extends RefCounted\n\n\nfunc f(a: Array) -> int:\n\tfor x: int in a:\n\t\tif x > 0:\n"
                                    "\t\t\tbreak\n\t\t\treturn x\n\treturn 0\n",
        "quality/no-else-return": "extends RefCounted\n\n\nfunc f(a: bool) -> int:\n\tif a:\n\t\treturn 1\n\telse:\n\t\treturn 2\n",
        # The function-level rules, each one past gdstyle's default: 50 lines (header included), 5 parameters, 10
        # locals, nesting 4, 8 branches, 6 returns.
        "quality/max-function-length": "extends RefCounted\n\n\nfunc f() -> int:\n\tvar total := 0\n" + "\ttotal += 1\n" * 50
                                       + "\treturn total\n",
        "quality/max-parameters": "extends RefCounted\n\n\nfunc f(a: int, b: int, c: int, d: int, e: int, g: int) -> int:\n"
                                  "\treturn a + b + c + d + e + g\n",
        "quality/type-hint": "extends RefCounted\n\n\nfunc f(a) -> int:\n\treturn a + 1\n",
        "quality/max-nesting-depth": "extends RefCounted\n\n\nfunc f(a: int) -> int:\n"
                                     + "".join("\t" * (i + 1) + f"if a > {i}:\n" for i in range(5)) + "\t" * 6 + "return 1\n"
                                     + "\treturn 0\n",
        "quality/max-returns": "extends RefCounted\n\n\nfunc f(a: int) -> int:\n"
                               + "".join(f"\tif a == {i}:\n\t\treturn {i}\n" for i in range(6)) + "\treturn -1\n",
        "quality/max-branches": "extends RefCounted\n\n\nfunc f(a: int) -> int:\n\tvar total := 0\n"
                                + "".join(f"\tif a > {i}:\n\t\ttotal += {i}\n" for i in range(9)) + "\treturn total\n",
        "quality/max-local-variables": "extends RefCounted\n\n\nfunc f() -> int:\n\tvar v0 := 1\n"
                                       + "".join(f"\tvar v{i} := v{i - 1} + 1\n" for i in range(1, 11)) + "\treturn v10\n",
        # The structural rules, each one past gdstyle's default: 20 public methods, 1000 lines (gdstyle counts the
        # final newline's empty line too, so 1002 lines read as 1003), 15 class variables.
        "quality/max-public-methods": "extends RefCounted\n"
                                      + "".join(f"\n\nfunc f{i}() -> int:\n\treturn {i}\n" for i in range(21)),
        "quality/max-file-length": "extends RefCounted\n\n" + "".join(f"const C{i} := {i}\n" for i in range(1000)),
        "quality/max-class-variables": "extends RefCounted\n\n" + "".join(f"var v{i} := {i}\n" for i in range(16)),
    }
    QUALITY_OFF_BY_DECISION = {
        "quality/no-debug-print": "extends RefCounted\n\n\nfunc f() -> void:\n\tprint(\"x\")\n",
        "quality/await-in-loop": "extends Node\n\n\nfunc f() -> void:\n\tfor i in 3:\n\t\tawait get_tree().process_frame\n",
        "quality/empty-function": "extends RefCounted\n\n\nfunc f() -> void:\n\tpass\n",
        "quality/allocation-in-loop": "extends Node\n\n\nfunc f() -> void:\n\tfor i in 3:\n\t\tadd_child(Node.new())\n",
        # No node in it: gdstyle reads a % format with a call after it as a %UniqueNode lookup.
        "quality/process-get-node": "extends Node\n\n\nfunc _process(delta: float) -> void:\n\tset_meta(\"t\", \"%d\" % ceili(delta))\n",
    }
    FINDING = re.compile(r"^\s+(\S+\.gd):\d+:\d+: .* \[([\w/-]+)\]$", re.M)  # a `gdstyle check` line of lint.sh

    @classmethod
    def setUpClass(cls):
        # The probes go in a copy of the checkout, so no other run in this worktree sees them.
        cls.tmp = Path(tempfile.mkdtemp(prefix="gdstyle_probe_"))
        cls.copy = copy_checkout(cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def write_probe(self, name, text):
        probe = f"tests/_harness/zz_style_{name}_probe.gd"
        (self.copy / probe).write_text(text)
        return probe

    def lint(self, *paths):
        env = dict(os.environ, GODOT=godot_binary())
        r = subprocess.run(["bash", str(self.copy / "tools" / "lint.sh"), *paths], cwd=self.copy, env=env,
                           capture_output=True, text=True, timeout=600)
        return r.returncode, r.stdout + r.stderr

    def lint_probe(self, name, text):
        return self.lint(self.write_probe(name, text))

    def quality_probe(self, rule):
        rules = {**self.QUALITY_ON, **self.QUALITY_OFF_BY_DECISION}
        return self.write_probe("quality_" + rule.removeprefix("quality/").replace("-", "_"), rules[rule])

    @staticmethod
    def quality_rules():
        with open(ROOT / "gdstyle.toml", "rb") as f:
            return {k: v for k, v in tomllib.load(f)["rules"].items() if k.startswith("quality/")}

    def set_every_quality_rule(self, level):
        """Every quality/* rule of the copy's gdstyle.toml at `level` until the test ends."""
        config = self.copy / "gdstyle.toml"
        text = config.read_text()
        self.addCleanup(config.write_text, text)
        config.write_text(re.sub(r'^("quality/[\w-]+") = "\w+"', rf'\1 = "{level}"', text, flags=re.M))

    def test_the_probes_are_what_they_claim(self):
        self.assertTrue(all(len(line) <= 100 for line in self.CLEAN.splitlines() + self.UNFORMATTED.splitlines()))
        self.assertGreater(max(len(line) for line in self.LONG_LINE.splitlines()), 100)

    def test_a_formatted_script_passes(self):
        code, out = self.lint_probe("clean", self.CLEAN)
        self.assertEqual(code, 0, out)

    def test_a_script_the_formatter_would_change_fails(self):
        code, out = self.lint_probe("unformatted", self.UNFORMATTED)
        self.assertEqual(code, 1, "gdstyle fmt --check would reformat it\n" + out)
        self.assertIn("zz_style_unformatted_probe.gd", out)

    def test_a_line_over_100_columns_fails(self):
        code, out = self.lint_probe("long_line", self.LONG_LINE)
        self.assertEqual(code, 1, "a 100-column limit\n" + out)
        self.assertIn("zz_style_long_line_probe.gd", out)
        self.assertIn("max-line-length", out)

    def test_every_quality_rule_is_in_exactly_one_table(self):
        rules = self.quality_rules()
        tables = [set(self.QUALITY_ON), set(self.QUALITY_OFF_BY_DECISION)]
        self.assertEqual(sum(len(t) for t in tables), len(set().union(*tables)), "a rule in two tables")
        self.assertEqual(set().union(*tables), set(rules), "a quality/* rule of gdstyle.toml without a row, or a row for none")
        self.assertEqual(tables[0], {r for r, level in rules.items() if level == "error"}, "QUALITY_ON is the rules on")
        config = (ROOT / "gdstyle.toml").read_text()
        for rule in self.QUALITY_OFF_BY_DECISION:
            self.assertRegex(config, rf'(?m)^"{rule}" = "off" +# \S', f"{rule}: its reason beside it in gdstyle.toml")

    def test_the_quality_probes_are_what_they_claim(self):
        """Each quality probe is clean with every quality/* rule off, and with every one on breaks its own alone."""
        probes = {rule: self.quality_probe(rule) for rule in {**self.QUALITY_ON, **self.QUALITY_OFF_BY_DECISION}}
        self.set_every_quality_rule("off")
        code, out = self.lint(*probes.values())
        self.assertEqual(code, 0, "a probe breaks something besides its quality rule\n" + out)
        self.doCleanups()
        self.set_every_quality_rule("error")
        code, out = self.lint(*probes.values())
        found = {}
        for path, rule in self.FINDING.findall(out):
            found.setdefault(path, set()).add(rule)
        for rule, probe in probes.items():
            with self.subTest(rule):
                self.assertEqual(found.get(probe), {rule}, out)

    def test_a_quality_rule_on_fails_its_probe(self):
        for rule in self.QUALITY_ON:
            with self.subTest(rule):
                probe = self.quality_probe(rule)
                code, out = self.lint(probe)
                self.assertEqual(code, 1, out)
                self.assertIn(f"{probe}:", out)
                self.assertIn(f"[{rule}]", out)

    def test_a_quality_rule_off_by_decision_passes_its_probe(self):
        for rule in self.QUALITY_OFF_BY_DECISION:
            with self.subTest(rule):
                code, out = self.lint(self.quality_probe(rule))
                self.assertEqual(code, 0, out)


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class EngineTests(unittest.TestCase):
    """The real engine: an error or warning logged during a test must fail it, in batch and in the in-game runner."""

    PROBE = "_harness/log_gate_probe"

    def batch(self, probe, headed):
        env = dict(os.environ, GAME_TEST_PROBE=probe, GODOT=godot_binary())
        args = ["bash", str(RUN), "--self-test", f"--id={self.PROBE}", "--summary"] + (["--shots"] if headed else [])
        r = subprocess.run(args, cwd=ROOT, env=env, capture_output=True, text=True, timeout=300)
        return r.returncode, r.stdout + r.stderr

    def in_game(self, probe, headed):
        """The interactive runner (`-- --play`), which prints each verdict; it is stopped by --quit-after."""
        # A `--log-file` of its own: the in-game runner reads the log its process was started with, and none other
        # (tools/tests/test_runner_own_log.py covers a start without one).
        with tempfile.TemporaryDirectory(prefix="log_gate_in_game.") as tmp:
            cmd = [godot_binary()] + ([] if headed else ["--headless"]) + [
                "--path", str(ROOT), "--log-file", str(Path(tmp) / "godot.log"), "--fixed-fps", "60",
                "--quit-after", "420", "res://scenes/testing/test_runner.tscn", "--", "--play", "log", "gate", "probe"]
            r = subprocess.run(cmd, cwd=ROOT, env=dict(os.environ, GAME_TEST_PROBE=probe), capture_output=True,
                               text=True, timeout=300)
        return r.stdout + "\n" + r.stderr

    def check_mode(self, headed):
        code, out = self.batch("", headed)
        self.assertEqual(code, 0, "no probe: the run passes\n" + out)
        for probe in ("error", "warning"):
            code, out = self.batch(probe, headed)
            self.assertEqual(code, 1, f"a logged {probe} fails the batch run\n" + out)
            self.assertIn(f"Logged {probe}: gate probe {probe}", out)
        if WINDOWS:
            self.skipTest("known gap on Windows: the in-game runner finds its engine log through its own command line "
                          "(/proc/self/cmdline or `ps`), and scenes/testing/log_watch.gd has no own command line there; "
                          "the batch half above passed")
        out = self.in_game("", headed)
        self.assertRegex(out, r"PASS\s+_harness/log_gate_probe", "in-game, no probe: PASS\n" + out)
        for probe in ("error", "warning"):
            out = self.in_game(probe, headed)
            self.assertRegex(out, r"FAIL\s+_harness/log_gate_probe", f"in-game, a logged {probe} fails the test\n" + out)
            self.assertIn(f"Logged {probe}: gate probe {probe}", out)

    def test_headless(self):
        self.check_mode(False)

    @unittest.skipUnless(HEADED, "pass --headed to run the windowed engine")
    def test_headed(self):
        self.check_mode(True)


GDUNIT_TOOL = "res://addons/gdUnit4/bin/GdUnitCmdTool.gd"

FAKE_ARGV_GODOT = r"""#!/usr/bin/env bash
# Stands in for Godot: records its argv (one argument per line) in $FAKE_ARGV_DIR, one file per process, and its
# GODOT_CMD_PORT beside it (<pid>.port), and exits. Started on the lint scene it prints a clean lint.
for a in "$@"; do
  if [ "$a" = "res://tools/lint_scripts.tscn" ]; then echo "LINT-PASS2"; echo "LINT-DONE 0"; exit 0; fi
done
f="$FAKE_ARGV_DIR/$$.argv"
for a in "$@"; do printf '%s\n' "$a" >> "$f"; done
echo "${GODOT_CMD_PORT-<unset>}" > "$FAKE_ARGV_DIR/$$.port"
exit 0
"""


class GdUnitCommandLineTests(unittest.TestCase):
    """How tools/run_tests.sh starts the engine: gdUnit's command-line tool, headless at a fixed 60 fps, each process
    with its own engine log. A fake Godot records the arguments; what it then reports is not looked at here."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="gdunit_cli_"))
        cls.fake = cls.tmp / "fakegodot"
        cls.fake.write_text(FAKE_ARGV_GODOT)
        cls.fake.chmod(cls.fake.stat().st_mode | stat.S_IEXEC)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def launches(self, *args, ports=None, **env_extra):
        """The argv of every engine process a run_tests.sh call started (the lint's aside); with `ports` a list, each
        one's GODOT_CMD_PORT is appended to it."""
        argv_dir = Path(tempfile.mkdtemp(dir=self.tmp))
        env = dict(os.environ, GODOT=str(self.fake), FAKE_ARGV_DIR=str(argv_dir), TMPDIR=str(argv_dir), **env_extra)
        subprocess.run(["bash", str(RUN), "--no-lint", *args], cwd=ROOT, env=env, capture_output=True, text=True, timeout=120)
        if ports is not None:
            ports += [f.with_suffix(".port").read_text().strip() for f in sorted(argv_dir.glob("*.argv"))]
        return [f.read_text().splitlines() for f in sorted(argv_dir.glob("*.argv"))]

    @staticmethod
    def value_after(argv, flag):
        return argv[argv.index(flag) + 1] if flag in argv and argv.index(flag) + 1 < len(argv) else None

    def gdunit_launches(self, *args):
        """The gdUnit processes of a run_tests.sh call, once every engine process it started is seen to have an engine
        log of its own and none to be today's batch runner."""
        runs = self.launches(*args)
        logs = [self.value_after(argv, "--log-file") for argv in runs]
        self.assertTrue(runs and all(logs), f"every engine process has an engine log of its own: {runs}")
        self.assertEqual(len(set(logs)), len(logs), f"no two processes share a log: {logs}")
        for argv in runs:
            self.assertNotIn("--run-tests", argv, f"the batch runner has given way to gdUnit: {argv}")
        tests = [argv for argv in runs if (self.value_after(argv, "-s") or self.value_after(argv, "--script")) == GDUNIT_TOOL]
        self.assertTrue(tests, f"no process runs gdUnit's command-line tool {GDUNIT_TOOL}: {runs}")
        return tests

    def assert_shape(self, argv, headless=True):
        self.assertEqual(self.value_after(argv, "--fixed-fps"), "60", f"at a fixed 60 fps: {argv}")
        self.assertEqual("--headless" in argv, headless, f"headless {headless}: {argv}")

    def test_a_run_drives_gdunits_command_line_tool_headless_at_a_fixed_60_fps(self):
        for argv in self.gdunit_launches("--id=a/x"):
            self.assert_shape(argv)

    def test_the_self_tests_go_through_gdunit_too(self):
        for argv in self.gdunit_launches("--self-test"):
            self.assert_shape(argv)

    def test_each_shard_is_a_gdunit_process_with_its_own_log(self):
        runs = self.gdunit_launches("--jobs=2", "--id=a/x,b/y")
        self.assertEqual(len(runs), 2, runs)
        for argv in runs:
            self.assert_shape(argv)

    def test_every_engine_process_runs_with_the_command_server_off_over_the_callers_port(self):
        for env in ({}, {"GODOT_CMD_PORT": "9123"}):
            for args in (["--id=a/x"], ["--jobs=2", "--id=a/x,b/y"], ["--list"]):
                with self.subTest(env=env, args=args):
                    ports = []
                    runs = self.launches(*args, ports=ports, **env)
                    self.assertTrue(runs, "the run started the engine")
                    self.assertEqual(ports, ["off"] * len(runs))

    def test_windowed_and_shots_runs_keep_a_window(self):
        for flag in ("--windowed", "--shots"):
            with self.subTest(flag=flag):
                for argv in self.gdunit_launches(flag, "--id=a/x"):
                    self.assert_shape(argv, headless=False)
                    if flag == "--windowed":
                        self.assertIn("--disable-vsync", argv)


RESULT_LINE = re.compile(r"^(PASS|FAIL|TIMEOUT|SKIPPED|GAP)\s+(\S+)\s+\((\d+\.\d)s sim, (\d+) ms\)(.*)$")
SUMMARY_LINE = re.compile(r"^(\d+) passed, (\d+) failed, (\d+) timed out, (\d+) skipped"
                          r"(?: \((\d+) need Von, not run: --require-von\))?, (\d+) gap\b")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class FakeVon:
    """A Von server on a free port that answers every question with `hide` and counts them, for the tests of the
    Von run modes (the probe asks one question through the real client)."""

    def __enter__(self):
        outer = self
        self.asked = 0

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                self.rfile.read(int(self.headers.get("Content-Length", 0)))
                outer.asked += 1
                body = json.dumps({"answers": {"pick": {"choice": "hide", "probabilities": {"shoot": 0.3, "hide": 0.7}}}}).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *args):
                pass

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.port = str(self.server.server_address[1])
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        return self

    def __exit__(self, *exc):
        self.server.shutdown()
        self.server.server_close()


class Run:
    """One tools/run_tests.sh call, read the way a person or an agent reads it."""

    def __init__(self, code, out, seconds):
        self.code, self.out, self.seconds = code, out, seconds
        self.results = {}  # id -> [(status, sim s, wall ms, tail)]
        self.summary = None
        self.von_skipped = 0  # the skips the totals line names as needing Von (--require-von runs them)
        self.report_path = None
        for line in out.splitlines():
            m = RESULT_LINE.match(line)
            if m:
                self.results.setdefault(m.group(2), []).append((m.group(1), float(m.group(3)), int(m.group(4)), m.group(5)))
            m = SUMMARY_LINE.match(line)
            if m:
                passed, failed, timed_out, skipped, von, gap = m.groups()
                self.summary = tuple(int(g) for g in (passed, failed, timed_out, skipped, gap))
                self.von_skipped = int(von) if von else 0
            if line.startswith("Report: "):
                self.report_path = native(line[len("Report: "):].strip())

    def status(self, test_id):
        return [r[0] for r in self.results.get(test_id, [])]

    @property
    def out_dir(self):
        return self.report_path.parent if self.report_path else None

    def report(self):
        return json.loads(self.report_path.read_text())

    def junit(self):
        """test id -> (verdict child tag or "", its message + text): gdUnit's results.xml in the run's out dir."""
        files = sorted(self.out_dir.rglob("results.xml")) if self.out_dir else []
        if not files:
            return None
        cases = {}
        for f in files:
            for case in ET.parse(f).getroot().iter("testcase"):
                m = re.search(r"'([^']+)'\)$", case.get("name", ""))
                if not m:
                    continue
                verdict = next((c for c in case if c.tag in ("failure", "error", "skipped")), None)
                cases[m.group(1)] = ("", "") if verdict is None else \
                    (verdict.tag, (verdict.get("message") or "") + "\n" + (verdict.text or ""))
        return cases

    def bundles(self):
        return [Path(m) for m in re.findall(r"^\s+bundle: (\S+)$", self.out, re.M)]


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class GdUnitEngineTests(unittest.TestCase):
    """The real engine through gdUnit: the harness probes' verdicts as run_tests.sh prints them and as gdUnit's JUnit
    records them, the log gate ending a test at once, a requires_von test with no server, and the flags."""

    VERDICT = "_harness/verdict_probe"
    GAP = "_harness/gap_probe"
    HOLD = "_harness/warning_hold_probe"
    VON = "_harness/von_probe"
    RECORD_PROBE = "_harness/von_record_probe"
    OWN = "_harness/own_process_probe"
    PLAIN = "_harness/plain_process_probe"
    PROBE_ENV = ("GAME_TEST_PROBE_RECORDING", "GAME_TEST_PROBE", "GAME_TEST_VERDICT", "GAME_TEST_GAP", "GAME_TEST_HOLD", "GAME_TEST_VON_PORT",
                 "GAME_TEST_FLAKY_COUNT", "GAME_TEST_OWN_FAIL", "GAME_TEST_PID_LOG", "GAME_TEST_FRAME_COUNTER", "FE_CC",
                 "GAME_TEST_PERF_QUIET", "GAME_TEST_CEILINGS")

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="gdunit_engine_"))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def run_tests(self, *args, timeout=900, root=ROOT, **probe_env):
        """run_tests.sh of the checkout at `root` with `args`; its per-checkout state ($TMPDIR) kept apart from the
        person's."""
        env = {k: v for k, v in os.environ.items() if k not in self.PROBE_ENV}
        env.update(GODOT=godot_binary(), TMPDIR=str(Path(tempfile.mkdtemp(dir=self.tmp))), **probe_env)
        started = time.monotonic()
        r = subprocess.run(["bash", str(root / "tools" / "run_tests.sh"), *args], cwd=root, env=env,
                           capture_output=True, text=True, timeout=timeout)
        return Run(r.returncode, r.stdout + r.stderr, time.monotonic() - started)

    def probe(self, test_id, *flags, **probe_env):
        return self.run_tests("--self-test", f"--id={test_id}", *flags, **probe_env)

    def assert_junit(self, run, test_id, tag, *texts):
        junit = run.junit()
        self.assertIsNotNone(junit, f"no gdUnit results.xml under the run's out dir {run.out_dir}\n{run.out[-3000:]}")
        self.assertIn(test_id, junit, f"no JUnit case named by {test_id}: {sorted(junit)}")
        got_tag, text = junit[test_id]
        if tag == "failure":
            self.assertIn(got_tag, ("failure", "error"), f"{test_id} is a gdUnit failure in the JUnit, got {got_tag!r}")
        else:
            self.assertEqual(got_tag, tag, f"{test_id} in the JUnit")
        for t in texts:
            self.assertIn(t, text, f"the JUnit {got_tag} of {test_id}")

    def test_a_run_writes_gdunits_junit_and_html_reports_in_its_out_dir(self):
        run = self.probe(self.VERDICT)
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.VERDICT), ["PASS"], run.out)
        self.assertIsNotNone(run.out_dir, "a run prints `Report: <out dir>/report.json`\n" + run.out)
        self.assertTrue(list(run.out_dir.rglob("results.xml")), f"gdUnit's JUnit report in {run.out_dir}")
        self.assertTrue(list(run.out_dir.rglob("index.html")), f"gdUnit's HTML report in {run.out_dir}")
        self.assert_junit(run, self.VERDICT, "")

    def test_lines_summary_report_and_bundles_keep_their_shape(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="fail")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.VERDICT), ["FAIL"], "one `FAIL  <id>  (<sim>s sim, <ms> ms)` line\n" + run.out)
        self.assertIn("        ✗ verdict probe: a failed check", run.out)
        self.assertEqual(run.summary, (0, 1, 0, 0, 0), run.out)
        report = run.report()
        self.assertTrue({"results", "stray_logs", "log_end"} <= set(report), sorted(report))
        result = next(r for r in report["results"] if r["id"] == self.VERDICT)
        self.assertTrue({"id", "name", "domain", "status", "reason", "time", "checks", "logs", "wall_ms"} <= set(result), sorted(result))
        self.assertEqual(result["status"], "FAIL")
        bundles = run.bundles()
        self.assertEqual(len(bundles), 1, "a failed test prints one `bundle:` path\n" + run.out)
        bundle = json.loads(bundles[0].read_text())
        self.assertTrue({"events", "snapshot", "traces"} <= set(bundle), sorted(bundle))

    def test_a_failed_check_is_a_gdunit_failure(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="fail")
        self.assert_junit(run, self.VERDICT, "failure", "verdict probe: a failed check")

    def test_a_timeout_is_a_gdunit_failure(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="timeout")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.VERDICT), ["TIMEOUT"], run.out)
        self.assertIn("timed out after 1.0s", run.out)
        self.assert_junit(run, self.VERDICT, "failure")

    def test_a_skipped_test_is_gdunit_skipped(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="skip")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.VERDICT), ["SKIPPED"], run.out)
        self.assert_junit(run, self.VERDICT, "skipped", "verdict probe: skipped on purpose")

    def test_a_static_its_holder_lacks_fails_the_test(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="missing_static")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.VERDICT), ["FAIL"], "a set_static naming a var BloodConfig lacks\n" + run.out)
        self.assertIn("no_such_tunable", run.out, "the failure names the missing var")

    def test_a_gap_is_gdunit_skipped_as_expected_to_fail_with_its_failed_checks(self):
        run = self.probe(self.GAP)
        self.assertEqual(run.code, 0, "a GAP is not a failure of the run\n" + run.out)
        self.assertEqual(run.status(self.GAP), ["GAP"], run.out)
        self.assertEqual(run.summary, (0, 0, 0, 0, 1), run.out)
        self.assert_junit(run, self.GAP, "skipped", "gap: expected to fail", "gap probe: the behaviour is not built")

    def test_a_gap_test_that_passes_is_a_failure(self):
        run = self.probe(self.GAP, GAME_TEST_GAP="pass")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.GAP), ["FAIL"], run.out)
        self.assertIn("drop the gap tag", run.out)
        self.assert_junit(run, self.GAP, "failure", "drop the gap tag")

    def test_a_logged_warning_fails_the_test_and_ends_it_at_once(self):
        # The probe would wait 50000 s of sim time (timeout 100000 s): only the log gate gives a verdict in time, and
        # gdUnit's own test timeout (300 s) is far off.
        run = self.probe(self.HOLD, timeout=900, GAME_TEST_HOLD="warning")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.HOLD), ["FAIL"], run.out)
        self.assertIn("Logged warning: gate probe hold warning", run.out)
        _, sim, wall_ms, _ = run.results[self.HOLD][0]
        self.assertLess(sim, 1.0, f"ended at the warning, not {sim}s of sim time later")
        self.assertLess(wall_ms, 20000, f"ended at once, not after {wall_ms} ms")
        self.assertLess(run.seconds, 120, f"the run took {run.seconds:.0f} s")
        self.assert_junit(run, self.HOLD, "failure", "gate probe hold warning")

    def test_a_requires_von_test_with_no_server_is_skipped_and_fails_under_require_von(self):
        port = str(free_port())
        run = self.probe(self.VON, "--include-von", GAME_TEST_VON_PORT=port)
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.VON), ["SKIPPED"], f"no server on port {port}: skipped\n" + run.out)
        self.assert_junit(run, self.VON, "skipped")
        run = self.probe(self.VON, "--require-von", GAME_TEST_VON_PORT=port)
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.VON), ["FAIL"], f"no server on port {port} under --require-von: FAIL\n" + run.out)
        self.assert_junit(run, self.VON, "failure")

    def von_probe(self, *flags, port, recording, **env):
        """The record probe (a requires_von test asking the server on `port`, its recording the file `recording`)."""
        return self.run_tests("--self-test", f"--id={self.RECORD_PROBE}", *flags, GAME_TEST_VON_PORT=str(port),
                              GAME_TEST_PROBE_RECORDING=str(recording), **env)

    def test_record_von_writes_the_recording_that_a_plain_run_replays_with_no_server(self):
        recording = self.tmp / "record_replay.von.json"
        recording.unlink(missing_ok=True)
        with FakeVon() as von:
            run = self.von_probe("--record-von", port=von.port, recording=recording)
            self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], run.out)
            self.assertGreaterEqual(von.asked, 1, "a recording run asks the server")
            self.assertTrue(recording.exists(), "and writes the recording\n" + run.out)
            written = recording.read_text()
            # No flag: the answer comes from the recording, the server (still up) is never asked.
            before = von.asked
            run = self.von_probe(port=von.port, recording=recording)
            self.assertEqual(von.asked, before, "a replay makes no request")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], run.out)
        self.assertEqual(run.summary, (1, 0, 0, 0, 0), "a replayed test is not counted as needing Von\n" + run.out)
        self.assertEqual(run.von_skipped, 0, run.out)
        self.assertEqual(recording.read_text(), written, "a replay writes nothing")
        # And with nothing listening at all.
        run = self.von_probe(port=free_port(), recording=recording)
        self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], "replayed with no server\n" + run.out)

    def test_require_von_runs_live_and_neither_reads_nor_writes_a_recording(self):
        recording = self.tmp / "require_live.von.json"
        recording.unlink(missing_ok=True)
        with FakeVon() as von:
            run = self.von_probe("--require-von", port=von.port, recording=recording)
            self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], run.out)
            first = von.asked
            self.assertGreaterEqual(first, 1, "the server is asked, there being no recording to answer")
            self.assertFalse(recording.exists(), "and no recording is written")
            # A recording that is there is ignored, too: the server answers again and the file stays as it is.
            recording.write_text("not a recording")
            run = self.von_probe("--require-von", port=von.port, recording=recording)
            self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], run.out)
            self.assertGreater(von.asked, first, "a recording that is there does not answer for it")
            self.assertEqual(recording.read_text(), "not a recording")

    def test_record_von_and_require_von_fail_when_no_server_is_live(self):
        recording = self.tmp / "no_server.von.json"
        recording.unlink(missing_ok=True)
        for flag in ("--record-von", "--require-von"):
            with self.subTest(flag=flag):
                run = self.von_probe(flag, port=free_port(), recording=recording)
                self.assertEqual(run.code, 1, run.out)
                self.assertEqual(run.status(self.RECORD_PROBE), ["FAIL"], run.out)
                self.assertIn(flag, run.out)
                self.assertFalse(recording.exists(), "nothing is recorded")

    def test_a_stale_recording_fails_naming_the_question_and_the_command_that_records_it(self):
        recording = self.tmp / "stale.von.json"
        with FakeVon() as von:
            self.von_probe("--record-von", port=von.port, recording=recording)
        data = json.loads(recording.read_text())
        self.assertTrue(data["entries"], "premise: the recording holds an entry")
        data["entries"] = []
        recording.write_text(json.dumps(data))
        run = self.von_probe(port=free_port(), recording=recording)
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.RECORD_PROBE), ["FAIL"], run.out)
        self.assertIn("What do you do?", run.out)
        self.assertIn(f"tools/run_tests.sh --record-von --id={self.RECORD_PROBE}", run.out)

    def test_the_environment_alone_never_makes_a_run_record(self):
        # Record mode comes from --record-von; a leftover GAME_TEST_VON_RECORD asks no server and writes nothing.
        recording = self.tmp / "env_only.von.json"
        recording.unlink(missing_ok=True)
        with FakeVon() as von:
            self.von_probe("--record-von", port=von.port, recording=recording)
            written, before = recording.read_text(), von.asked
            run = self.von_probe(port=von.port, recording=recording, GAME_TEST_VON_RECORD="1")
            self.assertEqual(run.status(self.RECORD_PROBE), ["PASS"], run.out)
            self.assertEqual(von.asked, before, "a replay asks no server")
        self.assertEqual(recording.read_text(), written)

    def test_a_test_with_no_recording_fails_naming_the_command_that_records_it(self):
        recording = self.tmp / "none_yet.von.json"
        recording.unlink(missing_ok=True)
        run = self.von_probe(port=free_port(), recording=recording)
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.RECORD_PROBE), ["FAIL"], run.out)
        self.assertIn(f"tools/run_tests.sh --record-von --id={self.RECORD_PROBE}", run.out)
        self.assertEqual(run.von_skipped, 0, "an unrecorded test is no skip kind\n" + run.out)
        run = self.probe(self.VON, GAME_TEST_VON_PORT=str(free_port()))
        self.assertEqual(run.von_skipped, 1, run.out)
        self.assertIn("(1 need Von, not run: --require-von)", run.out)
        self.assertNotIn("unrecorded", run.out)

    def test_record_von_says_a_live_only_test_has_nothing_to_record(self):
        run = self.probe(self.VON, "--record-von", GAME_TEST_VON_PORT=str(free_port()))
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.VON), ["SKIPPED"], run.out)
        reason = run.report()["results"][0]["reason"]
        self.assertIn("live-only: nothing to record", reason)
        self.assertNotIn("--include-von", reason)

    def test_a_live_only_test_is_never_replayed(self):
        # The transport probe runs against the server alone: with none on the port it is skipped.
        run = self.probe(self.VON, GAME_TEST_VON_PORT=str(free_port()))
        self.assertEqual(run.status(self.VON), ["SKIPPED"], run.out)
        self.assertEqual(run.von_skipped, 1, "and the totals name it as needing Von\n" + run.out)

    def test_a_check_message_with_a_control_character_leaves_a_valid_report(self):
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="control_char")
        self.assertEqual(run.status(self.VERDICT), ["FAIL"], run.out)
        report = run.report()  # json.loads: a raw control character in a string is a decode error
        result = next(r for r in report["results"] if r["id"] == self.VERDICT)
        self.assertIn("\u0001id\u0001", " ".join(c["message"] for c in result["checks"]))
        bundles = run.bundles()
        self.assertEqual(len(bundles), 1, run.out)
        self.assertEqual(json.loads(bundles[0].read_text())["checks"], result["checks"])

    def test_a_requires_von_test_is_skipped_without_include_von(self):
        run = self.probe(self.VON)
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.VON), ["SKIPPED"], run.out)
        self.assertIn("--include-von", run.out)
        self.assert_junit(run, self.VON, "skipped")

    def test_the_totals_line_names_the_unrun_von_tests_apart_from_other_skips(self):
        # No server on the port: the Von probe is skipped whether or not --include-von is given, and a plain skip
        # (the verdict probe's) is not a Von one.
        port = str(free_port())
        for flags in ([], ["--include-von"]):
            with self.subTest(flags=flags):
                run = self.probe(self.VON, *flags, GAME_TEST_VON_PORT=port)
                self.assertRegex(run.out, r"(?m)^0 passed, 0 failed, 0 timed out, 1 skipped \(1 need Von, not run: --require-von\), 0 gap  load [0-9.]+$")
        run = self.probe(self.VERDICT, GAME_TEST_VERDICT="skip")
        self.assertRegex(run.out, r"(?m)^0 passed, 0 failed, 0 timed out, 1 skipped, 0 gap  load [0-9.]+$", "no Von skip: no parenthesis")
        self.assertEqual([r["von"] for r in run.report()["results"]], [False], "the plain skip's record is not marked")
        run = self.probe(self.VON, GAME_TEST_VON_PORT=port)
        self.assertEqual([r["von"] for r in run.report()["results"]], [True], "the Von skip's record is")
        run = self.run_tests("--self-test", f"--id={self.VON},{self.VERDICT}", "--summary", GAME_TEST_VERDICT="skip",
                             GAME_TEST_VON_PORT=port)
        self.assertEqual((run.summary, run.von_skipped), ((0, 0, 0, 2, 0), 1), run.out)

    def pids(self, log, kind):
        """The engine process ids the probe of `kind` ("own" or "plain") appended to `log`, one per run."""
        return [int(ln.split()[1]) for ln in log.read_text().splitlines() if ln.startswith(kind + " ")]

    def test_an_own_process_test_runs_in_an_engine_process_of_its_own_each_run(self):
        log = self.tmp / "pids.log"
        log.unlink(missing_ok=True)
        run = self.run_tests("--self-test", f"--id={self.OWN},{self.PLAIN}", "--repeat=3", GAME_TEST_PID_LOG=str(log))
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.OWN), ["PASS"] * 3, run.out)
        self.assertEqual(run.status(self.PLAIN), ["PASS"] * 3, run.out)
        self.assertEqual(run.summary, (6, 0, 0, 0, 0), run.out)
        own, plain = self.pids(log, "own"), self.pids(log, "plain")
        self.assertEqual(len(own), 3, run.out)
        self.assertEqual(len(set(own)), 3, f"each run of it has a process of its own: {own}")
        self.assertEqual(len(set(plain)), 1, f"the plain test's runs share one: {plain}")
        self.assertFalse(set(own) & set(plain), "and none of them is the process that plays the plain tests")

    def test_an_own_process_test_alone_runs_once_and_is_no_empty_selection(self):
        run = self.run_tests("--self-test", f"--id={self.OWN}")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.OWN), ["PASS"], run.out)
        self.assertEqual(run.summary, (1, 0, 0, 0, 0), run.out)
        self.assertNotIn("no test matched", run.out)

    def test_a_lone_run_with_an_own_process_test_prints_one_totals_line_and_one_report(self):
        # the lone process's own totals and Report: are held back: one of each, for every process together, and the
        # report.json it names holds the own-process results too
        run = self.run_tests("--self-test", f"--id={self.OWN}")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(sum(bool(SUMMARY_LINE.match(ln)) for ln in run.out.splitlines()), 1, run.out)
        self.assertEqual(run.out.count("Report: "), 1, run.out)
        # the banner the process prints stays: its Von mode line once, and the test count
        self.assertEqual(len(re.findall(r"^Godot \S+.*Von tests: ", run.out, re.M)), 1, run.out)
        self.assertRegex(run.out, r"(?m)^Running 1 test")
        self.assertIsNotNone(run.report_path, run.out)
        self.assertEqual([r["id"] for r in run.report()["results"]], [self.OWN], run.out)
        self.assertEqual(run.summary, (1, 0, 0, 0, 0), run.out)
        run = self.run_tests("--self-test", f"--id={self.OWN},{self.PLAIN}")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.out.count("Report: "), 1, run.out)
        self.assertEqual(len(re.findall(r"^Godot \S+.*Von tests: ", run.out, re.M)), 1, run.out)
        self.assertEqual(sorted(r["id"] for r in run.report()["results"]), sorted([self.OWN, self.PLAIN]), run.out)
        self.assertEqual(run.summary, (2, 0, 0, 0, 0), run.out)

    def test_an_own_process_test_that_fails_fails_the_run(self):
        run = self.run_tests("--self-test", f"--id={self.OWN}", "--repeat=2", GAME_TEST_OWN_FAIL="1")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.OWN), ["FAIL", "FAIL"], run.out)

    def test_fail_fast_stops_the_own_process_runs_at_the_first_failure(self):
        log = self.tmp / "pids.log"
        log.unlink(missing_ok=True)
        run = self.run_tests("--self-test", f"--id={self.OWN}", "--repeat=3", "--fail-fast",
                             GAME_TEST_OWN_FAIL="1", GAME_TEST_PID_LOG=str(log))
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(len(self.pids(log, "own")), 1, "one process ran, not one per repeat")
        self.assertEqual(run.status(self.OWN), ["FAIL"], run.out)

    def test_list_does_not_defer_an_own_process_test(self):
        run = self.run_tests("--self-test", "--list")
        self.assertRegex(run.out, re.compile(r"^_harness/own_process_probe\s", re.M))

    def test_list_prints_the_selection_and_runs_nothing(self):
        run = self.run_tests("--self-test", "--list")
        self.assertEqual(run.code, 0, run.out)
        self.assertRegex(run.out, re.compile(r"^_harness/von_probe\s+von:live-only\s+\[harness, von\]\s+Von probe$", re.M))
        self.assertRegex(run.out, re.compile(r"^_harness/von_record_probe\s+von:replay\s", re.M), "its committed recording replays")
        self.assertRegex(run.out, re.compile(r"^\d+ test\(s\)$", re.M))
        self.assertEqual(run.results, {}, "--list runs no test")

    def test_list_matching_nothing_still_passes(self):
        run = self.run_tests("--self-test", "--list", "zzqq_no_such_word")
        self.assertEqual(run.code, 0, run.out)
        self.assertRegex(run.out, re.compile(r"^0 test\(s\)$", re.M))
        self.assertNotIn("no test matched", run.out)

    def test_summary_prints_only_what_did_not_pass(self):
        run = self.run_tests("--self-test", f"--id={self.VERDICT},{self.GAP}", "--summary")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.GAP), ["GAP"], run.out)
        self.assertEqual(run.status(self.VERDICT), [], "a PASS is not printed with --summary\n" + run.out)
        self.assertEqual(run.summary, (1, 0, 0, 0, 1), run.out)

    def test_a_selection_matching_nothing_fails(self):
        for args in (["--self-test", "--id=_harness/no_such_probe"], ["--self-test", "zzqq_no_such_word"],
                     ["--no-lint", "--domain=projectile", "--skip-domain=projectile"]):
            with self.subTest(args=args):
                run = self.run_tests(*args, "--summary")
                self.assertEqual(run.code, 1, run.out)
                self.assertIn("no test matched", run.out)

    def test_repeated_id_flags_add_up(self):
        run = self.run_tests("--self-test", f"--id={self.VERDICT}", f"--id={self.GAP}", "--summary")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.GAP), ["GAP"], "the second --id runs too\n" + run.out)
        self.assertEqual(run.summary, (1, 0, 0, 0, 1), "the first --id runs too\n" + run.out)

    def listed(self, *args):
        """The ids a `--list` run with `args` prints."""
        run = self.run_tests("--list", *args)
        self.assertEqual(run.code, 0, run.out)
        return {ln.split()[0] for ln in run.out.splitlines() if re.match(r"^[a-z_]+/\S+\s", ln)}

    def test_repeated_domain_and_skip_domain_flags_add_up(self):
        domains = {i.split("/")[0] for i in self.listed("--domain=projectile", "--domain=worldgen")}
        self.assertEqual(domains, {"projectile", "worldgen"})
        domains = {i.split("/")[0] for i in self.listed("--domain=projectile,worldgen,lighting",
                                                       "--skip-domain=projectile", "--skip-domain=worldgen")}
        self.assertEqual(domains, {"lighting"})

    def test_repeated_domain_and_skip_domain_flags_add_up_in_a_run(self):
        # A run, not --list: a native suite is picked by native_selected, which reads the flags itself.
        selected = "--id=general/weighted_pick_suite,physics/deformation_outline_suite,ai/door_stack_suite"
        for flags, domains in ((["--domain=general", "--domain=physics"], {"general", "physics"}),
                               (["--skip-domain=general", "--skip-domain=physics"], {"ai"})):
            with self.subTest(flags=flags):
                run = self.run_tests("--no-lint", selected, *flags)
                self.assertEqual(run.code, 0, run.out)
                self.assertEqual({i.split("/")[0] for i in run.results}, domains, run.out)

    def test_json_prints_the_results(self):
        run = self.probe(self.VERDICT, "--json")
        line = next((l for l in run.out.splitlines() if l.startswith("JSON: ")), None)
        self.assertIsNotNone(line, run.out)
        data = json.loads(line[len("JSON: "):])
        self.assertEqual([r["status"] for r in data["results"] if r["id"] == self.VERDICT], ["PASS"])

    def test_repeat_runs_each_test_that_many_times(self):
        run = self.probe(self.VERDICT, "--repeat=2")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.summary[0], 2, run.out)

    # A native suite written into tests/general/ of a copy of the checkout (never the live tree, where another run
    # would pick it up): `test_counted` always passes, `test_flaky` fails on its second run (the runs are counted in
    # the file GAME_TEST_FLAKY_COUNT names, so across processes).
    FLAKY_NATIVE = "general/zz_flaky_native_probe_suite"
    FLAKY_NATIVE_SOURCE = """extends UnitSuite


func test_counted() -> void:
	assert_bool(true).is_true()


func test_flaky() -> void:
	var path := OS.get_environment("GAME_TEST_FLAKY_COUNT")
	var runs := int(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else 0
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(str(runs + 1))
	f.close()
	assert_int(runs).override_failure_message("flaky probe: the second run fails").is_not_equal(1)
"""

    def test_repeat_reruns_a_native_suite_and_names_a_flaky_case(self):
        copy = copy_checkout(Path(tempfile.mkdtemp(dir=self.tmp)) / "checkout")
        (copy / "tests" / (self.FLAKY_NATIVE + ".gd")).write_text(self.FLAKY_NATIVE_SOURCE)
        count = Path(tempfile.mkdtemp(dir=self.tmp)) / "runs"
        run = self.run_tests("--no-lint", f"--id={self.FLAKY_NATIVE}", "--repeat=3", root=copy,
                             GAME_TEST_FLAKY_COUNT=str(count))
        counted, flaky = self.FLAKY_NATIVE + "::test_counted", self.FLAKY_NATIVE + "::test_flaky"
        self.assertEqual(run.status(counted), ["PASS"] * 3, "each native case runs 3 times\n" + run.out)
        self.assertEqual(sorted(run.status(flaky)), ["FAIL", "PASS", "PASS"], run.out)
        self.assertRegex(run.out, re.compile(r"^FLAKY\s+2/3 passed\s+" + re.escape(flaky) + "$", re.M))
        self.assertNotRegex(run.out, re.compile(r"^(FLAKY|FAILING).*test_counted", re.M))
        self.assertEqual(run.summary, (5, 1, 0, 0, 0), run.out)
        self.assertEqual(run.code, 1, run.out)

    def test_fail_fast_stops_after_the_first_failure(self):
        run = self.run_tests("--self-test", f"--id={self.GAP},{self.VERDICT}", "--fail-fast", GAME_TEST_GAP="pass")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.GAP), ["FAIL"], run.out)
        self.assertEqual(run.status(self.VERDICT), [], "nothing runs after the first failure\n" + run.out)

    def test_jobs_split_a_run_over_shards_and_print_one_total(self):
        ids = ["projectile/pistol_shot_wounds", "worldgen/seed_reproducible"]
        run = self.run_tests("--no-lint", "--jobs=2", "--id=" + ",".join(ids))
        self.assertEqual(run.code, 0, run.out)
        for test_id in ids:
            self.assertEqual(run.status(test_id), ["PASS"], run.out)
        self.assertRegex(run.out, re.compile(r"^2 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  \(2 shards\)  load [0-9.]+$", re.M))


def os_data_dir() -> Path:
    """The OS data folder Godot puts a project's custom user:// folder in (`config/custom_user_dir_name`)."""
    if sys.platform == "darwin":
        return Path.home() / "Library" / "Application Support"
    if sys.platform.startswith("win"):
        return Path(os.environ.get("APPDATA", Path.home() / "AppData" / "Roaming"))
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")


# A native suite written into the copy only: gdUnit's own log monitor (GodotGdErrorMonitor, which reads
# GdUnitSettings.get_log_path()) must read the log this run writes (`--log-file <out>/godot.log`).
LOG_PATH_PROBE = """extends UnitSuite


func test_gdunit_reads_this_runs_log() -> void:
	var run_log := ProjectSettings.globalize_path(TestBatch.option("--out").path_join("godot.log"))
	assert_str(ProjectSettings.globalize_path(GdUnitSettings.get_log_path())).is_equal(run_log)
"""


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class InstructionCounterTests(unittest.TestCase):
    """A frame guard's main-thread instructions through the real runner: the harness probe's three lines with a counter,
    `no counts` without one, a FAIL naming the counter and the reason with a broken one (built by build.sh --broken,
    handed over through the runner's seam), and the verdicts of the ceilings probe: counts against their ceilings,
    milliseconds judged only without counts or in a run told it is quiet."""

    PROBE = "_harness/instructions_probe"
    CEILINGS = "_harness/instruction_ceilings_probe"
    NUMBER = re.compile(r"main-thread instructions/frame [0-9]")
    LINE = re.compile(r"^PERF counter probe (avg|p95|max) main-thread instructions/frame (\d+\.\d{3}) M \(ceiling 1000000 M\)"
                      r"( \(load [0-9.]+, \d+ busy Godot\))?$", re.M)
    MAC = sys.platform == "darwin"

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="instruction_counter_"))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def run_tests(self, *args, **given):
        env = {k: v for k, v in os.environ.items() if k not in GdUnitEngineTests.PROBE_ENV}
        env.update(GODOT=godot_binary(), TMPDIR=str(Path(tempfile.mkdtemp(dir=self.tmp))), **given)
        started = time.monotonic()
        r = subprocess.run(["bash", str(RUN), *args], cwd=ROOT, env=env, capture_output=True, text=True, timeout=900)
        return Run(r.returncode, r.stdout + r.stderr, time.monotonic() - started)

    def probe(self, *flags, counter=None):
        given = {} if counter is None else {"GAME_TEST_FRAME_COUNTER": str(counter)}
        return self.run_tests("--self-test", f"--id={self.PROBE}", "--no-lint", *flags, **given)

    def built(self, *args) -> str:
        env = dict(os.environ, FORCED_ENTRY_HOME=str(self.tmp / "home"))
        env.pop("FE_CC", None)
        r = subprocess.run(["bash", str(ROOT / "tools" / "frame_counter" / "build.sh"), *args], env=env,
                           capture_output=True, text=True, timeout=300)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout.strip()

    def assert_ms_lines(self, run, judged=True):
        said = "" if judged else ", not judged"
        for metric, budget in (("avg", "16.70"), ("p95", "20.00"), ("max", "33.40")):
            self.assertIn(f"PERF counter probe {metric} ms/frame 1.00 (budget {budget}{said})", run.out)

    def judged(self, case, counts=True, quiet=False):
        """The ceilings probe's case through the runner, with a working counter or none, told it is quiet or not."""
        given = {"GAME_TEST_CEILINGS": case}
        if counts:
            given["GAME_TEST_FRAME_COUNTER"] = str(self.built())
        if quiet:
            given["GAME_TEST_PERF_QUIET"] = "1"
        return self.run_tests("--self-test", f"--id={self.CEILINGS}", "--no-lint", "--verbose", **given)

    def assert_failed(self, run, *checks):
        """The probe FAILed on exactly these checks, each a regex over a failed check's line."""
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(self.CEILINGS), ["FAIL"], run.out)
        failed = re.findall(r"(?m)^ *\u2717 (.*)$", run.out)
        self.assertEqual(len(failed), len(checks), run.out)
        for said, pattern in zip(failed, checks):
            self.assertRegex(said, pattern, run.out)

    def assert_passed(self, run):
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.CEILINGS), ["PASS"], run.out)

    SLOW = (r"ceiling probe avg ms/frame: 100\.00 is over its budget of 16\.70",
            r"ceiling probe p95 ms/frame: 100\.00 is over its budget of 20\.00",
            r"ceiling probe max ms/frame: 100\.00 is over its budget of 33\.40",
            r"ceiling probe avg ms/frame over the idle lot: 100\.00 is over its budget of 4\.00")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_count_over_its_ceiling_fails_naming_the_value_and_the_ceiling(self):
        # the probe's made-up counts: avg 10, p95 20, max 30 and 40 over the idle lot, each against a ceiling of its own
        run = self.judged("over")
        self.assert_failed(
            run,
            r"ceiling probe p95 main-thread instructions/frame: 20\.000 M is over its ceiling of 15 M$",
            r"ceiling probe max main-thread instructions/frame: 30\.000 M is over its ceiling of 25 M$",
            r"ceiling probe avg main-thread instructions/frame over the idle lot: 40\.000 M is over its ceiling of 35 M$")
        self.assertIn("PERF ceiling probe avg main-thread instructions/frame 10.000 M (ceiling 15 M)", run.out)
        self.assertIn("PERF ceiling probe max main-thread instructions/frame 30.000 M (ceiling 25 M)", run.out)

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_with_counts_slow_milliseconds_are_printed_and_not_judged(self):
        run = self.judged("slow")
        self.assert_passed(run)
        for line in ("avg ms/frame 100.00 (budget 16.70", "p95 ms/frame 100.00 (budget 20.00",
                     "max ms/frame 100.00 (budget 33.40", "avg ms/frame over the idle lot 100.00 (budget 4.00"):
            self.assertIn(f"PERF ceiling probe {line}, not judged)", run.out)

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_with_counts_in_a_quiet_run_slow_milliseconds_fail_too(self):
        run = self.judged("slow", quiet=True)
        self.assert_failed(run, *self.SLOW)
        self.assertIn("PERF ceiling probe avg ms/frame 100.00 (budget 16.70)", run.out)
        self.assertIn("PERF ceiling probe avg main-thread instructions/frame 10.000 M (ceiling 15 M)", run.out)

    def test_with_no_counts_the_milliseconds_are_judged(self):
        run = self.judged("slow", counts=False)
        self.assert_failed(run, *self.SLOW)
        self.assertIn("PERF ceiling probe main-thread instructions/frame: no counts (", run.out)
        self.assert_passed(self.judged("missing", counts=False))  # and no ceiling is asked for

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_failed_premise_fails_with_the_counts_under_their_ceilings(self):
        self.assert_failed(self.judged("premise"), r"premise: the probe's own")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_check_with_no_recorded_ceiling_fails_naming_it(self):
        self.assert_failed(
            self.judged("missing"),
            r"no instruction ceiling is recorded for ceiling probe p95 ",
            r"no instruction ceiling is recorded for ceiling probe over the idle lot avg ")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_join_is_held_to_its_ceiling_on_its_own_frames_and_the_two_after(self):
        # the join's frames count 11, 12 and 13 M, the leave's 23, 22 and 21, the window's largest (30) is neither's
        run = self.judged("churn")
        self.assert_failed(run, r"ceiling probe join max main-thread instructions/frame: 13\.000 M is over its ceiling "
                                r"of 12 M \(the most in join probe at frame 0, \+2\)$")
        self.assertIn("PERF ceiling probe leave max main-thread instructions/frame 23.000 M (ceiling 24 M)", run.out)
        for kind in ("join", "leave"):
            self.assertIn(f"PERF ceiling probe {kind} max ms/frame 100.00 (budget 33.40, not judged)", run.out)
        self.assert_failed(self.judged("churn", counts=False),
                           r"ceiling probe join max ms/frame: 100\.00 is over its budget of 33\.40",
                           r"ceiling probe leave max ms/frame: 100\.00 is over its budget of 33\.40")

    def assert_broken(self, run, reason, test_id=PROBE):
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status(test_id), ["FAIL"], run.out)
        said = re.findall(r"\u2717 the instruction counter is broken: .*" + reason, run.out)
        self.assertEqual(len(said), 1, "one failed check names the counter and the reason\n" + run.out)
        self.assertNotRegex(run.out, self.NUMBER, "a broken counter prints no number")

    def test_without_a_counter_the_lines_say_no_counts_and_the_verdict_is_the_milliseconds(self):
        run = self.probe("--verbose")
        self.assertEqual(run.code, 0, run.out)
        self.assertEqual(run.status(self.PROBE), ["PASS"], run.out)
        reason = "this run was handed no counter" if self.MAC else "only macOS counts instructions"
        for label in ("counter probe", "own stats probe"):
            self.assertRegex(run.out, rf"(?m)^PERF {label} main-thread instructions/frame: no counts \(.+\)")
        self.assertIn(f"PERF counter probe main-thread instructions/frame: no counts ({reason}", run.out)
        self.assertNotRegex(run.out, self.NUMBER)
        self.assert_ms_lines(run)

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_with_a_counter_three_lines_follow_the_milliseconds(self):
        run = self.probe("--verbose", counter=self.built())
        self.assertEqual(run.code, 0, run.out)
        lines = self.LINE.findall(run.out)
        self.assertEqual([metric for metric, _, _ in lines], ["avg", "p95", "max"], run.out)
        for metric, millions, _ in lines:
            self.assertGreater(float(millions), 0.0, f"{metric}: an empty arena's frame retires instructions")
        self.assertIn("PERF own stats probe main-thread instructions/frame: no counts (", run.out,
                      "frames frame_stats did not sample have no counts, and the run goes on")
        self.assert_ms_lines(run, judged=False)
        quiet = self.probe(counter=self.built())
        self.assertEqual(quiet.code, 0, quiet.out)
        self.assertNotIn("instructions/frame", quiet.out, "the lines are printed under --verbose, as the ms are")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_the_vehicle_fleet_guard_reports_its_rolling_frames_instructions(self):
        # it judges a figure over the idle lot too, which within_frames does not; no verdict is judged here
        run = self.run_tests("--id=perf/vehicle_fleet_stress", "--no-lint", "--verbose",
                             GAME_TEST_FRAME_COUNTER=self.built())
        lines = re.findall(r"(?m)^PERF vehicle fleet rolling (avg|p95|max) main-thread instructions/frame \d+\.\d{3} M",
                           run.out)
        self.assertEqual(lines, ["avg", "p95", "max"], run.out)

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_counter_that_errors_reads_zero_stands_still_or_is_implausible_fails_the_guard(self):
        for args, reason in ((("--broken=error",), "thread_selfcounts failed"),
                             (("--broken=zero",), "read zero instructions"),
                             (("--broken=stuck",), "stood still"),
                             (("--broken=implausible",), "implausible count"),
                             (("--broken=error", "--late"), "thread_selfcounts failed"),
                             (("--broken=once",), "read zero instructions")):
            with self.subTest(args=args):
                run = self.probe("--verbose", counter=self.built(*args))
                self.assert_broken(run, reason)
        self.assert_broken(self.probe(counter=self.built("--broken=zero")), "read zero instructions")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_counter_that_fails_after_its_load_check_fails_the_counters_own_guard_naming_it(self):
        guard = "perf/frame_instructions"
        run = self.run_tests(f"--id={guard}", "--no-lint", "--verbose",
                             GAME_TEST_FRAME_COUNTER=self.built("--broken=error", "--late"))
        self.assert_broken(run, "thread_selfcounts failed", guard)
        self.assertEqual(len(re.findall("\u2717", run.out)), 1, "nothing is compared with a broken count\n" + run.out)

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_counter_that_cannot_be_loaded_fails_the_guard_naming_it(self):
        gone = self.tmp / "gone" / "fe_frame_counter.gdextension"
        self.assert_broken(self.probe("--verbose", counter=gone), "it cannot be loaded: .*is missing")
        junk = self.tmp / "junk"
        junk.mkdir()
        shutil.copy2(self.built(), junk / "fe_frame_counter.gdextension")
        (junk / "libfe_frame_counter.dylib").write_bytes(b"not a library")
        self.assert_broken(self.probe("--verbose", counter=junk / "fe_frame_counter.gdextension"), "it cannot be loaded")

    @unittest.skipUnless(sys.platform == "darwin", "the counter is built and loaded on macOS only")
    def test_a_counter_that_cannot_be_built_fails_the_perf_guard_with_the_reason(self):
        run = self.run_tests("--id=perf/frame_instructions", "--no-lint", FORCED_ENTRY_HOME=str(self.tmp / "nobuild"),
                             FE_CC="/nonexistent/clang")
        self.assertEqual(run.code, 1, run.out)
        self.assertEqual(run.status("perf/frame_instructions"), ["FAIL"], run.out)
        self.assertIn("frame_counter: no clang: /nonexistent/clang is not a program", run.out, "said on stderr")
        self.assertRegex(run.out, r"\u2717 .*the instruction counter works \(it could not be built: no clang")

    @unittest.skipUnless(HEADED, "opens a window: run with --headed")
    def test_a_windowed_run_says_no_counts(self):
        run = self.probe("--verbose", "--windowed")
        self.assertEqual(run.status(self.PROBE), ["PASS"], run.out)
        reason = "a windowed run never loads the counter" if self.MAC else "only macOS counts instructions"
        self.assertIn(f"PERF counter probe main-thread instructions/frame: no counts ({reason})", run.out)


@unittest.skipUnless(godot_binary(), "no Godot binary (set GODOT=/path/to/Godot)")
class FreshUserDirTests(unittest.TestCase):
    """A run in a checkout whose user:// was never used (a fresh clone, CI, a coverage copy), so it holds no
    logs/godot.log: gdUnit reads the run's own log, nothing is logged outside a test, and the run leaves
    project.godot as it was. The checkout is a copy of this one with a user:// of its own (a custom user dir)."""

    PROBE_ID = "general/zz_log_path_probe_suite"

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="fresh_user_dir_"))
        cls.copy = copy_checkout(cls.tmp / "checkout")
        cls.user_dir_name = f"fe-fresh-user-dir-{cls.tmp.name}"
        cls.user_dir = os_data_dir() / cls.user_dir_name
        project = cls.copy / "project.godot"
        text = project.read_text()
        head = "[application]\n"
        assert head in text, "project.godot has an [application] section"
        project.write_text(text.replace(head, head + "\nconfig/use_custom_user_dir=true\n"
                                        f'config/custom_user_dir_name="{cls.user_dir_name}"\n', 1))
        (cls.copy / "tests" / "general" / "zz_log_path_probe_suite.gd").write_text(LOG_PATH_PROBE)
        cls.project_before = project.read_bytes()
        cls.fresh = not (cls.user_dir / "logs" / "godot.log").exists()
        env = dict(os.environ, GODOT=godot_binary(), TMPDIR=str(cls.tmp))
        # No .git in the copy, so the wrapper's clean-lint fingerprint cannot be taken: --no-lint.
        r = subprocess.run(["bash", str(cls.copy / "tools" / "run_tests.sh"), "--no-lint", f"--id={cls.PROBE_ID}"],
                           cwd=cls.copy, env=env, capture_output=True, text=True, timeout=600)
        cls.done = Run(r.returncode, r.stdout + r.stderr, 0.0)
        cls.project_after = project.read_bytes()

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)
        shutil.rmtree(cls.user_dir, ignore_errors=True)

    def test_the_copys_user_dir_held_no_log(self):
        self.assertTrue(self.fresh, f"{self.user_dir} already held logs/godot.log")

    def test_the_run_passes_with_nothing_logged_outside_a_test(self):
        self.assertEqual(self.done.code, 0, self.done.out)
        self.assertNotIn("Logged outside any test", self.done.out)
        self.assertEqual(self.done.report()["stray_logs"], [], self.done.out)

    def test_gdunit_reads_the_runs_own_log(self):
        probe = f"{self.PROBE_ID}::test_gdunit_reads_this_runs_log"
        self.assertEqual(self.done.status(probe), ["PASS"], self.done.out)

    def test_the_run_leaves_project_godot_as_it_was(self):
        self.assertEqual(self.project_after, self.project_before)


if __name__ == "__main__":
    sys.argv = [a for a in sys.argv if a != "--headed"]
    unittest.main(verbosity=2)
