"""tools/load_check.sh, the headless start-up check, and its --import: with --import it first imports the project
(`--headless --path . --import`, which writes each new script's .uid and the class cache) with the same Godot it runs
the check with, then runs the check; an import that fails stops it before the check. With no Godot to be had (GODOT
naming nothing that runs) it fails with a message and runs nothing.

Each case is a temp tree holding a copy of this checkout's load_check.sh and scan_godot_log.py, run with GODOT set to
a fake Godot that logs each call's arguments and its GODOT_CMD_PORT, writes an empty log where `--log-file` asks, and
writes the class cache on an import when FAKE_IMPORT_CACHE=1 and fails the import when FAKE_IMPORT_FAIL=1 (with
status FAKE_IMPORT_EXIT, else 1; an import after the first exits FAKE_REIMPORT_EXIT when that is set): every call runs with GODOT_CMD_PORT=off, the dev command server off, even
when the caller named a port. CommandPortTests runs the real check on this checkout while 127.0.0.1:9080 (the
project's command port) is held: it passes.
"""
import errno
import shutil
import socket
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.coverage.tests.support import clean_env, copy_setup, env_with_godot, needs_godot

ROOT = Path(__file__).resolve().parents[2]

FAKE_GODOT = """#!/usr/bin/env bash
echo "$*" >> "$FAKE_GODOT_CALLS"
echo "GODOT_CMD_PORT=${GODOT_CMD_PORT-<unset>}" >> "$FAKE_GODOT_CALLS.env"
prev=""
for a in "$@"; do
  [[ "$prev" == --log-file ]] && : > "$a"
  prev="$a"
done
if [[ " $* " == *" --import "* ]]; then
  if [[ "${FAKE_IMPORT_CACHE:-}" == 1 ]]; then
    mkdir -p .godot && : > .godot/global_script_class_cache.cfg
  fi
  if [[ $(grep -c -- --import "$FAKE_GODOT_CALLS") -gt 1 && -n "${FAKE_REIMPORT_EXIT:-}" ]]; then
    [[ "$FAKE_REIMPORT_EXIT" == 0 ]] || echo "ERROR: the second import broke"
    exit "$FAKE_REIMPORT_EXIT"
  fi
  if [[ "${FAKE_IMPORT_FAIL:-}" == 1 ]]; then
    echo "ERROR: import broke"
    exit "${FAKE_IMPORT_EXIT:-1}"
  fi
fi
exit 0
"""


class LoadCheckTree:
    """A temp tree with the script copies and the fake Godot."""

    def __enter__(self):
        self.dir = Path(tempfile.mkdtemp(prefix="load_check_test."))
        self.root = self.dir / "tree"
        (self.root / "tools").mkdir(parents=True)
        for name in ("load_check.sh", "scan_godot_log.py"):
            shutil.copy2(ROOT / "tools" / name, self.root / "tools" / name)
        copy_setup(self.root)
        self.cache = self.root / ".godot" / "global_script_class_cache.cfg"  # an imported checkout, not a fresh clone
        self.cache.parent.mkdir()
        self.cache.write_text("")
        self.godot = self.dir / "godot"
        self.godot.write_text(FAKE_GODOT)
        self.godot.chmod(0o755)
        self.calls = self.dir / "calls.txt"
        return self

    def __exit__(self, *_exc):
        shutil.rmtree(self.dir, ignore_errors=True)

    def run(self, *args: str, godot: str | None = None, **env: str) -> subprocess.CompletedProcess:
        environ = clean_env(GODOT=godot or str(self.godot), FAKE_GODOT_CALLS=str(self.calls), TMPDIR=str(self.dir),
                            **env)
        return subprocess.run(["bash", str(self.root / "tools" / "load_check.sh"), *args], cwd=self.dir,
                              env=environ, capture_output=True, text=True, timeout=60)

    def godot_calls(self) -> list[str]:
        return self.calls.read_text().splitlines() if self.calls.exists() else []

    def godot_ports(self) -> list[str]:
        """The GODOT_CMD_PORT each call ran with, in call order."""
        env = Path(str(self.calls) + ".env")
        return env.read_text().splitlines() if env.exists() else []


class LoadCheckTests(unittest.TestCase):
    def test_without_import_it_runs_only_the_check(self):
        with LoadCheckTree() as tree:
            r = tree.run()
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            calls = tree.godot_calls()
            self.assertEqual(len(calls), 1, calls)
            self.assertIn("--quit-after", calls[0])
            self.assertNotIn("--import", calls[0])

    def test_import_imports_with_the_same_godot_then_runs_the_check(self):
        with LoadCheckTree() as tree:
            r = tree.run("--import")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            calls = tree.godot_calls()
            self.assertEqual(len(calls), 2, calls)
            self.assertEqual(calls[0].split(), ["--headless", "--path", ".", "--import"], "the import first")
            self.assertIn("--quit-after", calls[1], "then the check")
            self.assertIn("PASS", r.stdout)

    def test_a_fresh_clone_with_no_class_cache_is_imported_first_without_the_flag(self):
        with LoadCheckTree() as tree:
            tree.cache.unlink()
            r = tree.run()
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            calls = tree.godot_calls()
            self.assertEqual(len(calls), 2, calls)
            self.assertEqual(calls[0].split(), ["--headless", "--path", ".", "--import"], "the import first")
            self.assertIn("--quit-after", calls[1], "then the check")
            self.assertIn("importing the project", r.stderr)

    def test_a_fresh_clone_whose_import_fails_still_gets_the_check(self):
        # The import is only there so the class cache exists; what does not load is the check's to report.
        with LoadCheckTree() as tree:
            tree.cache.unlink()
            r = tree.run(FAKE_IMPORT_FAIL="1")
            self.assertEqual(len(tree.godot_calls()), 2, tree.godot_calls())
            self.assertNotIn("import failed", r.stdout + r.stderr)

    def test_a_fresh_clone_with_the_flag_imports_once(self):
        with LoadCheckTree() as tree:
            tree.cache.unlink()
            r = tree.run("--import")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertEqual(len(tree.godot_calls()), 2, tree.godot_calls())

    def test_a_failing_import_fails_with_a_message_before_the_check(self):
        with LoadCheckTree() as tree:
            r = tree.run("--import", FAKE_IMPORT_FAIL="1")
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("import failed", r.stdout + r.stderr)
            self.assertIn("import broke", r.stdout + r.stderr, "with what the engine said")
            self.assertEqual(len(tree.godot_calls()), 1, "no check after it")

    # Godot 4.4.1 on Windows: the first import of a checkout can die with an access violation, which Git Bash reports as
    # 139. It writes the class cache early, long before the resources are imported, so the cache alone does not say the
    # import finished: a second import that exits 0 does.
    CRASH = {"FAKE_IMPORT_FAIL": "1", "FAKE_IMPORT_EXIT": "139", "FAKE_IMPORT_CACHE": "1"}

    def test_a_first_import_that_crashes_is_imported_once_more_before_the_check(self):
        with LoadCheckTree() as tree:
            tree.cache.unlink()
            r = tree.run("--import", **self.CRASH, FAKE_REIMPORT_EXIT="0")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            calls = tree.godot_calls()
            self.assertEqual(len(calls), 3, calls)
            self.assertEqual(calls[1], calls[0], "the import again")
            self.assertIn("--quit-after", calls[2], "then the check")
            self.assertIn("exit 139", r.stdout + r.stderr, "the crash is said")
            self.assertNotIn("import failed", r.stdout + r.stderr)

    def test_a_crash_whose_second_import_fails_too_fails(self):
        for status in ("1", "139"):
            with self.subTest(second=status), LoadCheckTree() as tree:
                tree.cache.unlink()
                r = tree.run("--import", **self.CRASH, FAKE_REIMPORT_EXIT=status)
                self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
                self.assertIn("import failed", r.stdout + r.stderr)
                self.assertIn("the second import broke", r.stdout, "with what the second import said")
                self.assertEqual(len(tree.godot_calls()), 2, "two imports and no check")

    def test_a_first_import_that_fails_any_other_way_still_fails(self):
        for why, status, cache in (("a crash before the class cache", "139", ""),
                                   ("an error that is no crash", "1", "1")):
            with self.subTest(why), LoadCheckTree() as tree:
                tree.cache.unlink()
                r = tree.run("--import", FAKE_IMPORT_FAIL="1", FAKE_IMPORT_EXIT=status, FAKE_IMPORT_CACHE=cache)
                self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
                self.assertIn("import failed", r.stdout + r.stderr)
                self.assertEqual(len(tree.godot_calls()), 1, "no check after it")

    def test_a_crashing_import_of_an_already_imported_checkout_fails(self):
        # The class cache was there before, so it says nothing about this import.
        with LoadCheckTree() as tree:
            r = tree.run("--import", FAKE_IMPORT_FAIL="1", FAKE_IMPORT_EXIT="139")
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            self.assertIn("import failed", r.stdout + r.stderr)
            self.assertEqual(len(tree.godot_calls()), 1, "no check after it")

    def test_every_call_runs_with_the_command_server_off_over_the_callers_port(self):
        for env in ({}, {"GODOT_CMD_PORT": "9123"}):
            with self.subTest(env=env), LoadCheckTree() as tree:
                r = tree.run("--import", **env)
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
                self.assertEqual(tree.godot_ports(), ["GODOT_CMD_PORT=off"] * 2, "the import and the check")

    def test_no_godot_fails_with_a_message_and_runs_nothing(self):
        for args in ((), ("--import",)):
            with self.subTest(args=args), LoadCheckTree() as tree:
                r = tree.run(*args, godot=str(tree.dir / "no_such_godot"))
                self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
                self.assertIn("Godot binary not found", r.stderr)
                self.assertEqual(tree.godot_calls(), [])


@needs_godot
class CommandPortTests(unittest.TestCase):
    """The real engine: the load check never starts the dev command server, so a port another process holds (another
    worktree's game or check on the project's 9080) cannot fail it, even when the caller names that very port. It
    rests on the server staying off for GODOT_CMD_PORT=off, which the load check sets: the test of that switch."""

    PORT = 9080  # application/debug/command_port
    SERVER = ROOT / "scenes" / "general" / "command_server.gd"

    def test_the_check_passes_while_the_command_port_is_held(self):
        self.assertIn('env_port == "off"', self.SERVER.read_text(), "premise: the server reads the switch")
        holder = socket.socket()
        try:
            holder.bind(("127.0.0.1", self.PORT))
            holder.listen()
        except OSError as e:
            if e.errno != errno.EADDRINUSE:
                raise  # already held by another process: the premise holds as well
        try:
            r = subprocess.run(["bash", str(ROOT / "tools" / "load_check.sh")], cwd=ROOT, capture_output=True, text=True,
                               timeout=300, env=env_with_godot(GODOT_CMD_PORT=str(self.PORT)))
        finally:
            holder.close()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotIn("failed to listen", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
