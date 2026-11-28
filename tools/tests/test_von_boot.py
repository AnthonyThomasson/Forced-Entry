"""tools/von/boot.sh and boot.ps1: start the Von server from <von home>, or say fast why it cannot start.

Both scripts run against the fake Von home of fake_von.py (a real venv with a stand-in von-sdk that serves HTTP 200):
bash on every OS, Windows PowerShell 5.1 on Windows. The interface under test: `--check` / `-Check` exits 0 with
`von: ready` or 3 with one cause line `von: <cause>. Fix: <bootstrap command>`; a start runs `von serve --host H --port N
--device D` with <von home> as its working directory, passes the server's output and exit code through, and (PowerShell)
ends the server when the script is ended.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import urllib.request
from pathlib import Path

from tools import proctree
from tools.setup.pidalive import alive
from tools.tests import fake_von

ROOT = Path(__file__).resolve().parents[2]
WINDOWS = sys.platform == "win32"
BASH = shutil.which("bash")
POWERSHELL = shutil.which("powershell") if WINDOWS else None
BOOT_SH = ROOT / "tools" / "von" / "boot.sh"
BOOT_PS1 = ROOT / "tools" / "von" / "boot.ps1"
FIX = "bootstrap.ps1" if WINDOWS else "bootstrap.sh"


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def answers(port: int) -> bool:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=2) as r:
            return r.status == 200
    except OSError:
        return False


def end_pid(pid: int) -> None:
    try:
        os.kill(pid, getattr(signal, "SIGKILL", signal.SIGTERM))  # on Windows either is TerminateProcess
    except OSError:
        pass  # it ended in the meantime


def wait_for(cond, seconds: float) -> bool:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if cond():
            return True
        time.sleep(0.25)
    return cond()


class Boot:
    """One way to run a boot script: `command(args)` is the argv, args in the bash spelling (`--check --port 1`)."""

    def __init__(self, name: str, script: Path):
        self.name, self.script = name, script

    def command(self, args: list) -> list:
        if self.name == "bash":
            return [BASH, str(self.script), *args]
        names = {"--check": "-Check", "--port": "-Port", "--host": "-BindHost", "--device": "-Device"}
        return [POWERSHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(self.script),
                *[names.get(a, a) for a in args]]


def boots() -> list:
    found = [Boot("bash", BOOT_SH)] if BASH else []
    if POWERSHELL:
        found.append(Boot("powershell", BOOT_PS1))
    return found


class BootCase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fake = fake_von.von_home()

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="von_boot."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.fake.put_weights()
        self.addCleanup(self.fake.clear_weights)
        (self.fake.von_home / "served.json").unlink(missing_ok=True)

    def env(self, **over) -> dict:
        env = {k: v for k, v in os.environ.items() if k not in ("PYTHONPATH", "PYTHONHOME", "VIRTUAL_ENV")}
        env["FORCED_ENTRY_HOME"] = str(self.fake.root)
        env.update(over)
        return env

    def each(self, check) -> None:
        """`check(boot)` for boot.sh and, on Windows, boot.ps1, each its own subtest."""
        for boot in boots():
            with self.subTest(boot=boot.name):
                check(boot)

    def run_boot(self, boot: Boot, args: list, **over) -> subprocess.CompletedProcess:
        return subprocess.run(boot.command(args), env=self.env(**over), capture_output=True, text=True, timeout=120)

    def swap(self, path: Path, new_text: str = "", *, rename_to: Path | None = None) -> None:
        """Break a file for the rest of the test; it is put back at cleanup."""
        original = path.read_bytes()
        if rename_to is not None:
            path.rename(rename_to)
            self.addCleanup(rename_to.rename, path)
        else:
            path.write_text(new_text)
            self.addCleanup(path.write_bytes, original)


class CheckTests(BootCase):
    def assert_broken(self, boot: Boot, cause_pattern: str, **over) -> None:
        r = self.run_boot(boot, ["--check"], **over)
        self.assertEqual(r.returncode, 3, r.stdout + r.stderr)
        lines = [ln for ln in r.stderr.splitlines() if ln.strip()]
        self.assertEqual(len(lines), 1, f"one cause line, got: {r.stderr!r}")
        self.assertRegex(lines[0], rf"^von: {cause_pattern}\. Fix: .*{re.escape(FIX)}$")
        self.assertEqual(r.stdout.strip(), "")

    def test_a_complete_setup_is_ready(self):
        def check(boot):
            r = self.run_boot(boot, ["--check"])
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertRegex(r.stdout.strip(), r"^von: ready \(")
            self.assertEqual(r.stderr.strip(), "")
        self.each(check)

    def test_no_venv(self):
        def check(boot):
            self.assert_broken(boot, r"no Von venv at .*venv", FORCED_ENTRY_HOME=str(self.tmp / "empty"))
        self.each(check)

    def test_a_venv_whose_base_python_is_gone(self):
        cfg = self.fake.venv / "pyvenv.cfg"
        self.swap(cfg, re.sub(r"(?m)^home = .*$", lambda _m: "home = " + str(self.tmp / "gone"), cfg.read_text()))
        def check(boot):
            self.assert_broken(boot, r"the Von venv's base Python is gone \(pyvenv\.cfg home = .*gone\)")
        self.each(check)

    def test_a_venv_without_von_sdk(self):
        von = self.fake.bin / ("von.exe" if WINDOWS else "von")
        self.swap(von, rename_to=self.tmp / "von.moved")
        def check(boot):
            self.assert_broken(boot, r"von-sdk is not installed in the Von venv \(.*von.* is missing\)")
        self.each(check)

    def test_missing_weights(self):
        self.fake.clear_weights()
        def check(boot):
            self.assert_broken(boot, r"the Von weights are missing \(.*von-1\.2.*\)")
        self.each(check)
        self.fake.put_weights()
        (self.fake.weights / "model.safetensors").write_text("")  # an empty file is a missing one
        def check(boot):
            self.assert_broken(boot, r"the Von weights are missing \(.*model\.safetensors\)")
        self.each(check)

    def test_check_runs_von_version(self):
        mod = self.fake.site_packages() / "fakevon.py"
        self.swap(mod, "import sys\nsys.exit(5)\n")
        def check(boot):
            self.assert_broken(boot, r"'von --version' fails in the Von venv")
        self.each(check)

    def test_a_bad_argument_exits_2_with_one_message(self):
        def check(boot):
            bad = [["-Bogus"], ["-Port", "not-a-number"], ["stray"]] if boot.name == "powershell" else \
                [["--bogus"], ["--port", "not-a-number"]]
            for args in bad:
                r = self.run_boot(boot, args)
                self.assertEqual(r.returncode, 2, f"{args}: {r.stdout}{r.stderr}")
                self.assertEqual(len([ln for ln in r.stderr.splitlines() if ln.strip()]), 1, r.stderr)
                self.assertTrue(r.stderr.startswith("von: "), r.stderr)
        self.each(check)

    def test_a_venv_whose_python_is_gone_gives_only_the_one_line(self):
        py = self.fake.python
        self.swap(py, rename_to=self.tmp / "python.moved")
        self.each(lambda boot: self.assert_broken(boot, r"the Von venv's Python (is missing|does not run) \(.*python.*\)"))


class StartTests(BootCase):
    """Every test here fails when a process it started outlives it. start() records the pids (the boot script, the
    server's own from served.json, and what runs under the script when the server answers); after the stops, each one
    still running is ended by its pid. Only recorded pids are looked at, never a name: other sessions on this machine
    run fake servers of their own."""

    END_SECONDS = 20  # what the processes of a stopped script get to be gone

    def setUp(self):
        super().setUp()
        self.servers = {}  # script pid -> the server's own pid (served.json)
        self.scripts = []  # the boot scripts started
        self.started = {}  # every pid recorded -> what it is
        self.addCleanup(self.assert_nothing_left)  # registered before any start, so it runs after every stop

    def start(self, boot: Boot, *extra, **over) -> tuple:
        port = free_port()
        served = self.fake.von_home / "served.json"
        served.unlink(missing_ok=True)  # an earlier start's file holds another server's pid
        proc = subprocess.Popen(boot.command(["--port", str(port), *extra]), env=self.env(**over),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.scripts.append(proc)
        self.started[proc.pid] = f"the boot script ({boot.name})"
        self.addCleanup(proc.stdout.close)  # runs after stop
        self.addCleanup(self.stop, proc)
        answered = wait_for(lambda: answers(port), 60)
        # One snapshot, now: once the script ends, a Mac re-parents its children and they no longer hang under it.
        for child in proctree.descendants(proctree.snapshot(), proc.pid):
            self.started.setdefault(child.pid, f"a child of the boot script ({child.cmd[:80]})")
        self.assertTrue(answered, f"{boot.name}: no answer on {port}; exit {proc.poll()}")
        # Read now: a later start in the same test (the other boot script) overwrites served.json with its own pid.
        self.servers[proc.pid] = self.server_pid(served)
        self.started.setdefault(self.servers[proc.pid], "the server (served.json)")
        return proc, port

    def still_running(self) -> dict:
        for proc in self.scripts:
            proc.poll()  # reaps an ended script: a zombie counts as alive
        return {pid: what for pid, what in self.started.items() if alive(pid)}

    def assert_nothing_left(self) -> None:
        if wait_for(lambda: not self.still_running(), self.END_SECONDS):
            return
        left = self.still_running()
        for pid in left:
            end_pid(pid)
        ended = wait_for(lambda: not self.still_running(), self.END_SECONDS)
        self.fail(f"left running after the test ({'ended by pid' if ended else 'and a kill by pid did not end all'}): "
                  + "; ".join(f"pid {pid}, {what}" for pid, what in left.items()))

    def server_pid(self, served: Path) -> int:
        """The pid the server wrote; a test that cannot read it cannot tell whether its server ended, so it fails."""
        try:
            pid = json.loads(served.read_text())["pid"]
        except (OSError, ValueError, KeyError, TypeError) as err:
            self.fail(f"no server pid from {served}: {err!r}")
        if type(pid) is not int or pid <= 0:
            self.fail(f"no server pid from {served}: pid is {pid!r}")
        return pid

    def stop(self, proc: subprocess.Popen) -> None:
        """What the game does (a kill of the script's pid), then whatever server is left: a script that does not end its
        server (bash on Windows, where exec starts a child) must not leave one behind the tests."""
        pid = self.servers.get(proc.pid)
        if proc.poll() is None:
            proc.kill()
        proc.wait(timeout=30)
        if pid:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass

    def test_it_serves_from_the_von_home_with_the_arguments_given(self):
        def check(boot):
            proc, port = self.start(boot, "--device", "cpu", PYTHONPATH=str(self.tmp))
            served = json.loads((self.fake.von_home / "served.json").read_text())
            self.assertTrue(os.path.samefile(served["cwd"], self.fake.von_home), served)
            self.assertEqual(served["args"], ["serve", "--host", "127.0.0.1", "--port", str(port), "--device", "cpu"])
            self.assertIsNone(served["pythonpath"], "the caller's PYTHONPATH is not the server's")
            self.assertIsNone(proc.poll(), "the script stays alive while the server runs")
        self.each(check)

    def test_the_server_output_is_the_scripts_output(self):
        def check(boot):
            proc, port = self.start(boot)
            self.stop(proc)
            self.assertIn(f"fake von serving on 127.0.0.1 {port}", proc.stdout.read())
        self.each(check)

    def test_the_servers_exit_code_is_the_scripts(self):
        def check(boot):
            r = self.run_boot(boot, ["--device", "crash"])
            self.assertEqual(r.returncode, 7, r.stdout + r.stderr)
        self.each(check)

    @unittest.skipUnless(POWERSHELL, "boot.ps1 is the Windows script")
    def test_ending_boot_ps1_ends_the_server_too(self):
        proc, port = self.start(Boot("powershell", BOOT_PS1))
        # A kill of the script's pid alone (what the game does), not of its tree: the job object ends the rest.
        proc.kill()
        self.assertTrue(wait_for(lambda: not answers(port), 20), "the server outlived boot.ps1")

    @unittest.skipIf(WINDOWS, "under MSYS bash an exec starts the program as a child; on a Mac boot.sh becomes the server")
    def test_boot_sh_becomes_the_server(self):
        proc, port = self.start(Boot("bash", BOOT_SH))
        proc.terminate()  # a kill of boot.sh's pid is a kill of the server: nothing is left listening
        self.assertTrue(wait_for(lambda: not answers(port), 20))


class LeftoverCheckTests(BootCase):
    """StartTests' own check, driven by cases that go wrong on purpose."""

    def run_start_case(self, body) -> str:
        """Runs `body(case)` as a StartTests case and gives the text of its failures. Every pid `body` puts in
        `case.leaked` is ended here by pid, so a check that misses it leaves nothing behind."""
        leaked = []
        self.addCleanup(lambda: [os.kill(pid, signal.SIGTERM) for pid in leaked if alive(pid)])

        class Deliberate(StartTests):
            fake = self.fake
            END_SECONDS = 3

            def runTest(case):
                case.leaked = leaked
                body(case)

        result = unittest.TestResult()
        Deliberate().run(result)
        self.assertEqual(result.errors, [])
        self.leaked = leaked
        return "\n".join(text for _case, text in result.failures)

    def test_a_server_pid_that_cannot_be_read_fails_the_test(self):
        for content in ("none", "{", "{}", '{"pid": null}'):
            with self.subTest(served=content):
                def body(case):
                    case.start(Boot("bash", BOOT_SH), FAKE_VON_SERVED=content)
                self.assertRegex(self.run_start_case(body), r"no server pid from .*served\.json")

    def test_a_script_that_outlives_the_test_fails_it_and_is_ended(self):
        def body(case):
            case.stop = lambda proc: None  # the leak: nothing ends what was started
            proc, _port = case.start(Boot("bash", BOOT_SH))
            case.leaked.append(proc.pid)
            self.addCleanup(lambda: (proc.kill(), proc.wait(30)))  # should the check miss it
        failures = self.run_start_case(body)
        pid = self.leaked[0]
        self.assertRegex(failures, rf"left running after the test .*pid {pid}, the boot script")
        self.assertTrue(wait_for(lambda: not alive(pid), 20), "the check ends what it found")

    def test_a_child_that_outlives_the_test_fails_it_and_is_ended(self):
        def body(case):
            case.start(Boot("bash", BOOT_SH), FAKE_VON_CHILD="1")  # the leak: stop() ends only script and server
            case.leaked.append(json.loads((self.fake.von_home / "served.json").read_text())["child"])
        failures = self.run_start_case(body)
        pid = self.leaked[0]
        self.assertRegex(failures, rf"left running after the test .*pid {pid}, a child of the boot script")
        self.assertTrue(wait_for(lambda: not alive(pid), 20), "the check ends what it found")

    def test_a_server_that_outlives_the_test_fails_it_and_is_ended(self):
        # A "server" outside the script: only served.json names it, so only that record can find it.
        server = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(120)"])
        self.addCleanup(server.wait, 30)
        self.addCleanup(server.kill)
        threading.Thread(target=server.wait, daemon=True).start()  # reaps it as it ends: a zombie counts as alive

        def body(case):
            case.stop = lambda proc: (proc.kill(), proc.wait(30))  # the leak: it ends the script alone
            case.leaked.append(server.pid)
            case.start(Boot("bash", BOOT_SH), FAKE_VON_SERVED=json.dumps({"pid": server.pid}))
        failures = self.run_start_case(body)
        self.assertRegex(failures, rf"left running after the test \(ended by pid\): .*pid {server.pid}, "
                                   r"the server \(served\.json\)")
        self.assertTrue(wait_for(lambda: not alive(server.pid), 20), "the check ends what it found")


if __name__ == "__main__":
    unittest.main()
