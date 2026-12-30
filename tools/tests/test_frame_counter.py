"""tools/frame_counter/: the native shim that reads the calling thread's retired instructions (macOS only), and
build.sh, which compiles it into the per-user folder.

The build tests run build.sh with a per-user root of their own (FORCED_ENTRY_HOME in a temp folder). The load tests
build the real library and load it in the real Godot, headless, through a throwaway project and script in a temp folder:
once as built, and once per deliberately broken build. Everything that compiles needs macOS and is skipped elsewhere;
what the script says off the Mac is checked on every OS.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools.coverage.tests.support import godot_binary, needs_godot

ROOT = Path(__file__).resolve().parents[2]
COUNTER = ROOT / "tools" / "frame_counter"
SETUP = ROOT / "tools" / "setup"
BASH = shutil.which("bash")
MACOS = sys.platform == "darwin"
needs_macos = unittest.skipUnless(MACOS, "the counter is built and loaded on macOS only")

# What the throwaway script runs inside Godot: load the extension given after `--`, read the counter around work on the
# main thread and on a worker, and print what it saw as one JSON line.
PROBE = r"""extends SceneTree

const WORK := 300000


func _initialize() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var seen := { "load": GDExtensionManager.load_extension(path) }
	if ClassDB.class_exists(&"FeFrameCounter"):
		var counter: Object = ClassDB.instantiate(&"FeFrameCounter")
		seen["error_at_load"] = counter.call(&"error")
		seen["main"] = _around(counter)
		var before: int = counter.call(&"instructions")
		var thread := Thread.new()
		thread.start(_around.bind(counter))
		seen["worker"] = thread.wait_to_finish()
		seen["main_over_worker"] = [before, counter.call(&"instructions")]
		seen["error"] = counter.call(&"error")
	print("FE_PROBE " + JSON.stringify(seen))
	quit()


func _around(counter: Object) -> Array:
	var before: int = counter.call(&"instructions")
	var total := 0
	for i in WORK:
		total += i
	return [before, counter.call(&"instructions")]
"""


def env_for(home: Path, **over) -> dict:
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") and k not in ("FE_CC", "GODOT")}
    env["FORCED_ENTRY_HOME"] = str(home)
    env.update(over)
    return env


def build(home: Path, *args: str, script: Path = COUNTER / "build.sh", **over) -> subprocess.CompletedProcess:
    return subprocess.run([BASH, str(script), *args], env=env_for(home, **over), capture_output=True, text=True,
                          timeout=300)


def fake_program(folder: Path, name: str, body: str) -> str:
    """A shell script in `folder` named `name`; returns PATH with that folder first."""
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / name
    path.write_text(f"#!/bin/sh\n{body}\n", newline="\n")
    path.chmod(0o755)
    return os.pathsep.join([str(folder), os.environ["PATH"]])


class TempHomeCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="frame_counter."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = self.tmp / "home"

    def built(self) -> list:
        """Every file under the per-user root, root-relative."""
        return sorted(p.relative_to(self.home).as_posix() for p in self.home.rglob("*") if p.is_file())

    def assert_built(self, run: subprocess.CompletedProcess) -> Path:
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertEqual(len(run.stdout.splitlines()), 1, "stdout is the path alone: " + run.stdout)
        path = Path(run.stdout.strip())
        self.assertEqual(path.suffix, ".gdextension")
        self.assertTrue(path.is_file(), path)
        return path

    def tree_copy(self) -> Path:
        """A copy of the shim and tools/setup, whose build.sh builds the copy's source."""
        tree = self.tmp / "tree"
        shutil.copytree(COUNTER, tree / "tools" / "frame_counter")
        shutil.copytree(SETUP, tree / "tools" / "setup", ignore=shutil.ignore_patterns("__pycache__"))
        return tree / "tools" / "frame_counter"


class OffTheMacTests(TempHomeCase):
    def test_off_the_mac_it_builds_nothing_and_exits_3(self):
        path = fake_program(self.tmp / "bin", "uname", "echo Linux")
        for args in ((), ("--check",)):
            run = build(self.home, *args, PATH=path)
            self.assertEqual(run.returncode, 3, run.stdout + run.stderr)
            self.assertEqual(run.stdout, "")
            self.assertIn("macOS", run.stderr)
        self.assertFalse(self.home.exists())

    def test_bad_arguments_exit_2(self):
        load_only = tuple(("--broken=" + mode, "--late") for mode in ("implausible", "doubled", "noisy", "dip"))
        for args in (("--nope",), ("--broken=nonsense",), ("--late",), *load_only):
            with self.subTest(args=args):
                run = build(self.home, *args)
                self.assertEqual(run.returncode, 2, run.stdout + run.stderr)
                self.assertEqual(run.stdout, "")
        self.assertFalse(self.home.exists())

    def test_the_editor_and_the_import_never_see_the_folder(self):
        self.assertTrue((COUNTER / ".gdignore").is_file())
        self.assertEqual(list(COUNTER.rglob("*.gdextension")) + list(COUNTER.rglob("*.dylib")), [],
                         "no binary and no extension file in the repo")


@needs_macos
class BuildTests(TempHomeCase):
    def test_a_build_goes_under_the_per_user_root_and_a_second_run_does_nothing(self):
        before = build(self.home, "--check")
        self.assertEqual(before.returncode, 1, before.stdout + before.stderr)
        self.assertFalse(self.home.exists(), "--check builds nothing")
        path = self.assert_built(build(self.home))
        self.assertTrue(path.is_relative_to(self.home / "frame_counter"), path)
        library = next(path.parent.glob("*.dylib"))
        archs = subprocess.run(["lipo", "-archs", str(library)], capture_output=True, text=True).stdout.split()
        self.assertEqual(sorted(archs), ["arm64", "x86_64"])
        stamp = library.stat().st_mtime_ns
        # With no compiler to be had a current build is still handed out: nothing is compiled.
        again = build(self.home, FE_CC="/nonexistent/clang")
        self.assertEqual(self.assert_built(again), path)
        self.assertEqual(library.stat().st_mtime_ns, stamp)
        self.assertEqual(self.assert_built(build(self.home, "--check")), path)

    def test_a_source_or_header_change_rebuilds_beside_the_old_build(self):
        script = self.tree_copy() / "build.sh"
        built = [self.assert_built(build(self.home, script=script))]
        for kind in ("*.c", "*.h"):
            with self.subTest(changed=kind):
                source = next(script.parent.glob(kind))
                source.write_text(source.read_text() + "\n/* changed */\n")
                self.assertEqual(build(self.home, "--check", script=script).returncode, 1)
                built.append(self.assert_built(build(self.home, script=script)))
                self.assertEqual(len({path.parent for path in built}), len(built), "a folder of its own")
                self.assertTrue(all(path.is_file() for path in built), "the other versions' builds stay")

    def test_no_compiler_fails_with_the_reason(self):
        no_tools = fake_program(self.tmp / "bin", "xcode-select", "exit 2")
        for why, over in (("FE_CC names no program", {"FE_CC": "/nonexistent/clang"}),
                          ("no command line tools", {"PATH": no_tools})):
            with self.subTest(why=why):
                run = build(self.home, **over)
                self.assertEqual(run.returncode, 1, run.stdout + run.stderr)
                self.assertEqual(run.stdout, "")
                self.assertIn("no clang", run.stderr)
                self.assertEqual(self.built() if self.home.exists() else [], [])

    def test_a_compile_error_fails_with_the_compilers_words_and_leaves_nothing(self):
        script = self.tree_copy() / "build.sh"
        source = next(script.parent.glob("*.c"))
        source.write_text(source.read_text() + "\nthis is not C\n")
        run = build(self.home, script=script)
        self.assertEqual(run.returncode, 1, run.stdout + run.stderr)
        self.assertEqual(run.stdout, "")
        self.assertIn("error:", run.stderr)
        self.assertIn("the compile failed", run.stderr)
        self.assertEqual(self.built(), [])

    def test_two_builds_at_once_both_succeed(self):
        runs = [subprocess.Popen([BASH, str(COUNTER / "build.sh")], env=env_for(self.home), stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, text=True) for _ in range(2)]
        done = []
        for run in runs:
            out, err = run.communicate(timeout=300)
            done.append(subprocess.CompletedProcess(run.args, run.returncode, out, err))
        paths = {self.assert_built(run) for run in done}
        self.assertEqual(len(paths), 1)
        self.assertEqual(len(self.built()), 2, f"the library and the extension file, nothing left over: {self.built()}")
        self.assertEqual(list((self.home / "frame_counter").glob(".build*")), [])

    def test_a_broken_build_never_lands_where_the_normal_one_does(self):
        broken = self.assert_built(build(self.home, "--broken=zero"))
        self.assertIn("broken", broken.parts)
        self.assertEqual(build(self.home, "--check").returncode, 1, "the normal build is still to be made")
        normal = self.assert_built(build(self.home))
        self.assertNotIn("broken", normal.parts)
        late = self.assert_built(build(self.home, "--broken=zero", "--late"))
        self.assertEqual(len({broken, normal, late}), 3)


@needs_macos
@needs_godot
class LoadedTests(unittest.TestCase):
    """The real library in the real Godot."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="frame_counter_load."))
        cls.addClassCleanup(shutil.rmtree, cls.tmp, True)
        cls.project = cls.tmp / "project"
        cls.project.mkdir()
        (cls.project / "project.godot").write_text('config_version=5\n\n[application]\n\nconfig/name="probe"\n')
        (cls.project / "probe.gd").write_text(PROBE)

    def load(self, *args: str) -> dict:
        """Build with `args` and load the result: what the probe saw."""
        made = build(self.tmp / "home", *args)
        self.assertEqual(made.returncode, 0, made.stdout + made.stderr)
        # A HOME of its own, so Godot's user:// folder is in the temp tree too.
        env = env_for(self.tmp / "home", HOME=str(self.tmp / "user"))
        run = subprocess.run([godot_binary(), "--headless", "--path", str(self.project), "--log-file",
                              str(self.tmp / "godot.log"), "-s", "res://probe.gd", "--", made.stdout.strip()],
                             env=env, capture_output=True, text=True, timeout=120)
        said = run.stdout + run.stderr
        lines = [line for line in run.stdout.splitlines() if line.startswith("FE_PROBE ")]
        self.assertEqual((run.returncode, len(lines)), (0, 1), said)
        self.assertNotIn("ERROR", said)
        seen = json.loads(lines[0].removeprefix("FE_PROBE "))
        self.assertEqual(seen["load"], 0, said)  # GDExtensionManager.LOAD_STATUS_OK
        return seen

    def test_the_healthy_counter_counts_the_calling_threads_instructions(self):
        seen = self.load()
        self.assertEqual((seen["error_at_load"], seen["error"]), ("", ""))
        main = seen["main"][1] - seen["main"][0]
        worker = seen["worker"][1] - seen["worker"][0]
        # 300000 turns of a GDScript loop retire well over 10 instructions each.
        self.assertGreater(main, 3_000_000)
        self.assertGreater(worker, 3_000_000)
        self.assertLess(abs(worker - main), main / 2, "the same work counts about the same on either thread")
        over = seen["main_over_worker"][1] - seen["main_over_worker"][0]
        self.assertLess(over, worker / 4, "the worker's instructions are not the main thread's")

    def assert_broken(self, seen: dict, says: str, where: str):
        self.assertIn(says, seen[where])
        self.assertEqual(seen["main"], [-1, -1], "a broken counter gives no number")
        self.assertEqual(seen["worker"], [-1, -1])

    def test_a_busy_machines_first_plays_over_the_bound_do_not_break_a_sound_counter(self):
        # noisy: each of the first 40 plays of the load-time check reads 500000 over, then the counter reads true.
        seen = self.load("--broken=noisy")
        self.assertEqual((seen["error_at_load"], seen["error"]), ("", ""))
        self.assertGreater(seen["main"][0], 0)

    def test_a_counter_broken_from_the_start_says_so_at_load(self):
        # implausible halves every reading and doubled doubles it; dip reads one play under, then true.
        for mode, says in (("error", "failed"), ("zero", "zero"), ("stuck", "stood still"),
                           ("implausible", "implausible"), ("doubled", "implausible"), ("dip", "implausible")):
            with self.subTest(mode=mode):
                seen = self.load(f"--broken={mode}")
                self.assert_broken(seen, says, "error_at_load")

    def test_a_counter_that_breaks_after_load_says_so_at_the_read(self):
        for mode, says in (("error", "failed"), ("zero", "zero"), ("stuck", "stood still")):
            with self.subTest(mode=mode):
                seen = self.load(f"--broken={mode}", "--late")
                self.assertEqual(seen["error_at_load"], "", "the load-time check passed")
                self.assert_broken(seen, says, "error")

    def test_one_bad_read_breaks_the_counter_for_good(self):
        # once: the first read after load reads zero, every later one would read true.
        seen = self.load("--broken=once")
        self.assertEqual(seen["error_at_load"], "")
        self.assert_broken(seen, "read zero", "error")


if __name__ == "__main__":
    unittest.main()
