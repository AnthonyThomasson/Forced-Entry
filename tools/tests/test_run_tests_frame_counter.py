"""tools/run_tests.sh and the instruction counter (tools/frame_counter/): which engine processes of a run are handed the
shim, when it is built, and what a failed build does. A throwaway repo holds a copy of the wrapper and of the shim, a
fake Godot records what each process it stands for was handed, and a fake compiler (FE_CC) stands in for clang, so
nothing here compiles or starts an engine. What the engine does with what it is handed: tools/test_log_gate.py."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools.coverage.tests.support import copy_setup

ROOT = Path(__file__).resolve().parents[2]
needs_macos = unittest.skipUnless(sys.platform == "darwin", "the counter is built and handed over on macOS only")

# Stands in for Godot: notes `<selection args>|<FE_FRAME_COUNTER>|<FE_FRAME_COUNTER_FAILED>` in $FAKE_SEEN for each test
# process and writes a passing report (a perf id for a perf selection, a native perf case with FAKE_NATIVE). The
# wrapper's `--list` probe answers with $FAKE_PERF_COUNT tests and is noted as `list`.
FAKE_GODOT = r"""#!/usr/bin/env bash
for a in "$@"; do [ "$a" = "--import" ] && exit 0; done
for a in "$@"; do
  if [ "$a" = "res://scenes/testing/test_list.gd" ]; then echo list >> "$FAKE_SEEN"; echo "${FAKE_PERF_COUNT:-1} test(s)"; exit 0; fi
done
log=""; out=""; sel=""; id="a/x"
while [ $# -gt 0 ]; do
  case "$1" in
    --log-file) log="$2"; shift ;;
    --out=*) out="${1#--out=}" ;;
    --id=perf/*|--domain=perf) sel="$sel $1"; id="perf/p" ;;
    --shard=*|--id=*|--domain=*|--self-test) sel="$sel $1" ;;
  esac
  shift
done
[ -n "$FAKE_NATIVE" ] && id="perf/n_suite::test_x"
echo "${sel# }|${FE_FRAME_COUNTER:-}|${FE_FRAME_COUNTER_FAILED:-}" >> "$FAKE_SEEN"
echo "Godot Engine v4.4" > "$log"
printf '{"results": [{"id": "%s", "status": "PASS"}], "stray_logs": [], "log_end": %s}' "$id" "$(wc -c < "$log" | tr -d ' ')" > "$out/report.json"
echo "1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap"
"""

FAKE_CC = r"""#!/bin/sh
echo cc >> "$FAKE_CC_LOG"
if [ -n "$FAKE_CC_FAILS" ]; then echo "fe_frame_counter.c:1:1: error: a fake compile error" >&2; exit 1; fi
while [ $# -gt 0 ]; do [ "$1" = -o ] && echo binary > "$2"; shift; done
exit 0
"""


class FrameCounterHandoverTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="run_tests_counter_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.repo = self.tmp / "repo"
        self.home = self.tmp / "home"
        self.state = self.tmp / "state"
        self.state.mkdir()
        (self.repo / "tools").mkdir(parents=True)
        for name in ("run_tests.sh", "scan_godot_log.py", "godot_slot.py", "perf_quiet.conf"):
            shutil.copy2(ROOT / "tools" / name, self.repo / "tools" / name)
        shutil.copytree(ROOT / "tools" / "frame_counter", self.repo / "tools" / "frame_counter")
        copy_setup(self.repo)
        for rel in ("tests/perf/p_test.gd", "tests/ai/x_test.gd", ".godot/global_script_class_cache.cfg"):
            (self.repo / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / rel).write_text("")
        self.fake = self.program("fakegodot", FAKE_GODOT)
        self.cc = self.program("fakecc", FAKE_CC)
        self.seen = self.tmp / "seen.txt"
        self.cc_log = self.tmp / "cc.log"

    def program(self, name, body) -> Path:
        path = self.tmp / name
        path.write_text(body, newline="\n")
        path.chmod(0o755)
        return path

    def run_tests(self, *args, **given):
        """(what the run printed, one [selection, library, failure] per engine process it started)."""
        dropped = ("GIT_", "GAME_TEST_", "FE_FRAME_COUNTER", "FAKE_")
        env = {k: v for k, v in os.environ.items() if not k.startswith(dropped)}
        env.update(GODOT=str(self.fake), FE_CC=str(self.cc), FORCED_ENTRY_HOME=str(self.home), TMPDIR=str(self.state),
                   FAKE_SEEN=str(self.seen), FAKE_CC_LOG=str(self.cc_log), GAME_TEST_SLOT_DIR=str(self.state / "slots"),
                   GAME_TEST_SLOT_POLL="0.05", PYTHONDONTWRITEBYTECODE="1", **given)
        self.seen.unlink(missing_ok=True)
        r = subprocess.run(["bash", str(self.repo / "tools" / "run_tests.sh"), "--no-lint", *args], cwd=self.repo,
                           env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        lines = self.seen.read_text().splitlines() if self.seen.exists() else []
        return r.stdout + r.stderr, [line.split("|") for line in lines]

    def compiles(self) -> int:
        return len(self.cc_log.read_text().splitlines()) if self.cc_log.exists() else 0

    def assert_handed(self, process):
        selection, library, failure = process
        self.assertTrue(library.endswith(".gdextension"), f"{selection}: handed the counter, got {process}")
        self.assertTrue(Path(library).is_file(), library)
        self.assertEqual(Path(library).parents[2].resolve(), self.home.resolve(), "built in the per-user folder")
        self.assertEqual(failure, "", process)

    def assert_nothing(self, process):
        self.assertEqual(process[1:], ["", ""], f"{process[0]}: handed nothing")

    @needs_macos
    def test_a_perf_run_builds_the_counter_hands_it_over_and_builds_it_once(self):
        for _ in range(2):
            _, processes = self.run_tests("--id=perf/p")
            self.assertEqual(len(processes), 1, processes)
            self.assert_handed(processes[0])
        self.assertEqual(self.compiles(), 1, "a current build is not compiled again")

    @needs_macos
    def test_a_run_with_no_perf_test_builds_nothing_and_hands_nothing_over(self):
        for args in (("--id=a/x",), ("--domain=ai",), ("--self-test",), ("--jobs=2", "--skip-domain=perf")):
            with self.subTest(args=args):
                _, processes = self.run_tests(*args)
                self.assertTrue(processes)
                for process in processes:
                    self.assert_nothing(process)
        self.assertEqual(self.compiles(), 0)
        self.assertFalse((self.home / "frame_counter").exists())

    @needs_macos
    def test_of_a_sharded_run_only_the_perf_process_is_handed_it(self):
        _, processes = self.run_tests("--jobs=2")
        self.assertEqual(len(processes), 3, processes)
        for process in processes[:2]:
            self.assertIn("--shard=", process[0])
            self.assert_nothing(process)
        self.assertEqual(processes[2][0], "--domain=perf")
        self.assert_handed(processes[2])

    @needs_macos
    def test_an_inherited_variable_reaches_no_engine(self):
        stale = {"FE_FRAME_COUNTER": "/stale.gdextension", "FE_FRAME_COUNTER_FAILED": "a stale reason"}
        _, processes = self.run_tests("--id=a/x", **stale)
        self.assert_nothing(processes[0])
        _, processes = self.run_tests("--id=perf/p", **stale)
        self.assert_handed(processes[0])

    @needs_macos
    def test_a_native_perf_suites_reruns_are_handed_it(self):
        _, processes = self.run_tests("--id=perf/n_suite", "--repeat=3", FAKE_NATIVE="1")
        self.assertEqual(len(processes), 3, processes)
        for process in processes:
            self.assert_handed(process)

    @needs_macos
    def test_a_run_on_an_old_revision_is_handed_it(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        for args in (("init", "-q"), ("add", "tools", "tests"),
                     ("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "base")):
            subprocess.run(["git", *args], cwd=self.repo, env=env, check=True, capture_output=True)
        _, processes = self.run_tests("--base=HEAD", "--id=perf/p")
        self.assert_handed(processes[0])

    @needs_macos
    def test_filter_words_build_only_when_they_list_a_perf_test(self):
        _, processes = self.run_tests("pistol", FAKE_PERF_COUNT="0")
        self.assert_nothing(processes[-1])
        self.assertEqual(self.compiles(), 0)
        _, processes = self.run_tests("match", FAKE_PERF_COUNT="2")
        self.assert_handed(processes[-1])
        self.assertEqual(self.compiles(), 1)
        _, processes = self.run_tests("match", FAKE_PERF_COUNT="2")
        self.assertEqual(len(processes), 1, "with a current build the words are not listed first: " + str(processes))
        self.assert_handed(processes[0])

    @needs_macos
    def test_a_windowed_run_builds_nothing_and_hands_nothing_over(self):
        for flag in ("--windowed", "--shots"):
            with self.subTest(flag=flag):
                _, processes = self.run_tests(flag, "--id=perf/p")
                self.assert_nothing(processes[0])
        self.assertEqual(self.compiles(), 0)

    @needs_macos
    def test_a_failed_build_is_said_on_stderr_and_handed_to_the_perf_process(self):
        out, processes = self.run_tests("--id=perf/p", "--summary", FAKE_CC_FAILS="1")
        self.assertIn("a fake compile error", out, "the compiler's own words")
        self.assertIn("frame_counter: the compile failed", out)
        _, library, failure = processes[0]
        self.assertEqual(library, "")
        self.assertIn("the compile failed", failure, "the perf process is told why, so its guards can say it")

    @needs_macos
    def test_a_failed_build_is_no_matter_to_a_run_without_perf(self):
        out, processes = self.run_tests("--id=a/x", FAKE_CC_FAILS="1")
        self.assertNotIn("frame_counter", out)
        self.assert_nothing(processes[0])
        self.assertEqual(self.compiles(), 0)

    @unittest.skipIf(sys.platform == "win32", "Git Bash finds its own uname before one on PATH")
    def test_off_the_mac_nothing_is_built_or_handed_over(self):
        self.program("uname", "#!/bin/sh\necho Linux\n")
        out, processes = self.run_tests("--id=perf/p", PATH=f"{self.tmp}{os.pathsep}{os.environ['PATH']}")
        self.assert_nothing(processes[0])
        self.assertEqual(self.compiles(), 0)
        self.assertNotIn("frame_counter", out)

    def test_the_test_seam_stands_in_for_the_build(self):
        for args in (("--id=perf/p",), ("--self-test",), ("--id=a/x",)):
            with self.subTest(args=args):
                _, processes = self.run_tests(*args, GAME_TEST_FRAME_COUNTER="/broken/x.gdextension")
                self.assertEqual(processes[0][1:], ["/broken/x.gdextension", ""])
        _, processes = self.run_tests("--windowed", "--id=perf/p", GAME_TEST_FRAME_COUNTER="/broken/x.gdextension")
        self.assert_nothing(processes[0])
        self.assertEqual(self.compiles(), 0)


if __name__ == "__main__":
    unittest.main()
