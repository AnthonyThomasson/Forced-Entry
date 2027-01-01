"""tools/perf_ab.sh (the same-fight A/B of two revisions, #203, #355) in a throwaway git repo of its own: two commits that each hold a
fake tools/run_tests.sh (the revision's own, which the tool must call in that revision's scratch worktree) and a fake.json that says
what that revision "plays": the avg / p95 / max of each of its runs, in milliseconds and main-thread instructions, and the fingerprint it writes. A plan file, keyed by the number
of the run_tests.sh call, marks single runs loaded or makes them write another fight. Nothing runs Godot."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools.coverage.tests.support import copy_setup

ROOT = Path(__file__).resolve().parents[2]
GUARDS = ["perf/match_5v5_stress", "perf/grenade_match_stress", "perf/match_10v10_stress", "perf/match_npc_vision"]

# The revision's tools/run_tests.sh. It reads the fake.json at the root of the tree it lives in: {"name", "avgs": [one per run of
# this revision, the last one repeats], "p95", "max", "frames", "diverge": frame, "tail": text appended to row 3, "verdict_tail": text ending the verdict line, "no_fingerprint": bool}, notes each call in
# $FAKE_LOG (`<name> <pwd> fp=<dir> <args>`) and applies $FAKE_PLAN[<number of this call>] = {"loaded", "diverge", "avg", ...}.
# Its main-thread instructions, in millions and far from its ms, are "counts": [one per run, as avgs], "counts_p95",
# "counts_max". Instead of them: "no_counts": reason (the guard says why), "no_count_lines" (a revision from before #354) or
# "broken": reason (the test FAILs, and the reason follows its verdict line as in the real runner; with "no_ms" it stopped
# before any measurement). "only": the test ids those three apply to (all of them). A plan entry overrides fake.json for its run.
# What judged the figures, as the revision's guards print it: "counted_by" ends an instruction line (default "no budget"; a
# revision that judges them says "ceiling <n> M", or "no ceiling"), "ms_note" follows the budget on an ms line (", not judged").
FAKE_RUN_TESTS = r"""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path

tree = Path(__file__).resolve().parents[1]
data = json.loads((tree / "fake.json").read_text())
log = Path(os.environ["FAKE_LOG"])
lines = log.read_text().splitlines() if log.exists() else []
number = len(lines) + 1
mine = len([l for l in lines if l.split()[0] == data["name"]])
plan_file = os.environ.get("FAKE_PLAN")
plan = json.loads(Path(plan_file).read_text()).get(str(number), {}) if plan_file and Path(plan_file).exists() else {}
run = dict(data, **plan)
fp = os.environ.get("GAME_TEST_FINGERPRINT_DIR", "<unset>")
with log.open("a") as f:
    f.write("%s %s fp=%s %s\n" % (data["name"], Path.cwd().resolve(), fp, " ".join(sys.argv[1:])))
ids = [a[len("--id="):].split(",") for a in sys.argv[1:] if a.startswith("--id=")][0]


def nth(values):
    return values[min(mine, len(values) - 1)]


def perf(text):
    print("PERF %s (load 1.00, 0 busy Godot)" % text)


avg = plan.get("avg", nth(data.get("avgs", [10.0])))
counted = nth(run["counts"]) if "counts" in run else 500.0
diverge = run.get("diverge")
label = "fake match, 5v5"
for test_id in ids:
    gap = run if test_id in run.get("only", ids) else {}
    broken = gap.get("broken")
    if fp != "<unset>" and not data.get("no_fingerprint") and not gap.get("no_ms"):
        Path(fp).mkdir(parents=True, exist_ok=True)
        rows = ["%d\tstate-%d" % (i, i) for i in range(data.get("frames", 6))]
        if diverge is not None and diverge < len(rows):
            rows[diverge] = "%d\tother-%s" % (diverge, data["name"])
        if "tail" in data:
            rows[3] += data["tail"]
        (Path(fp) / (test_id.replace("/", "__") + ".fp")).write_text("\n".join(rows) + "\n")
    perf("fake match contact at 8.7 s")
    if not data.get("no_perf") and not gap.get("no_ms"):
        note = run.get("ms_note", "")
        perf("%s avg ms/frame %.2f (budget 16.70%s)" % (label, avg, note))
        perf("%s p95 ms/frame %.2f (budget 20.00%s)" % (label, data.get("p95", avg + 3), note))
        perf("%s max ms/frame %.2f (budget 33.40%s)" % (label, data.get("max", avg + 8), note))
        if gap.get("no_counts"):
            perf("%s main-thread instructions/frame: no counts (%s)" % (label, gap["no_counts"]))
        elif not gap.get("no_count_lines") and not broken:
            for metric, value in (("avg", counted), ("p95", run.get("counts_p95", counted + 30)), ("max", run.get("counts_max", counted + 80))):
                perf("%s %s main-thread instructions/frame %.3f M (%s)" % (label, metric, value, run.get("counted_by", "no budget")))
            # a second measurement of the same guard, under its own label: it says nothing about the guard's frames
            perf("%s, rolling part main-thread instructions/frame: no counts (these frames were not sampled by the counter)" % label)
    perf("fake match node growth 251")
    status = "PASS" if avg <= 16.7 and not broken else "FAIL"
    print("%s    %s  (13.7s sim, 14341 ms)%s" % (status, test_id, plan.get("reason", "") + "  loaded" if plan.get("loaded") else data.get("verdict_tail", "")))
    if broken:
        print("        \u2717 the instruction counter is broken: %s" % broken)
print("1 passed, 0 failed, 0 timed out, 0 skipped, 0 gap  load 1.00")
sys.exit(0 if avg <= 16.7 else 1)
"""


@unittest.skipIf(sys.platform == "win32", "tools/perf_ab.py runs tools/run_tests.sh as a program and this test's stand-in for it is a "
                 "Python script: neither can be started on Windows (porting the dev scripts: #212)")
class PerfAbTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="perf_ab_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.state = self.tmp / "state"
        self.state.mkdir()
        self.repo = self.tmp / "repo"
        (self.repo / "tools").mkdir(parents=True)
        for name in ("perf_ab.sh", "perf_ab.py"):
            shutil.copy2(ROOT / "tools" / name, self.repo / "tools" / name)
        copy_setup(self.repo)
        self.log = self.tmp / "calls.log"
        self.plan = self.tmp / "plan.json"
        self.git("init", "-q")
        self.commit("base", avgs=[10.0])
        self.base = self.git("rev-parse", "HEAD").strip()
        self.commit("tip", avgs=[10.0])
        self.tip = self.git("rev-parse", "HEAD").strip()

    def git(self, *args, cwd=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        return subprocess.run(["git", *args], cwd=cwd or self.repo, env=env, check=True, capture_output=True, text=True).stdout

    def commit(self, name, **data):
        """A commit whose revision plays `data` (its name, a fake run_tests.sh and fake.json)."""
        script = self.repo / "tools" / "run_tests.sh"
        script.write_text(FAKE_RUN_TESTS)
        script.chmod(0o755)
        (self.repo / "fake.json").write_text(json.dumps({"name": name, **data}))
        (self.repo / ".gitignore").write_text(".godot/\n")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", name)
        return self.git("rev-parse", "HEAD").strip()

    def revs(self, base=None, tip=None):
        """Two new commits, the revision that plays `base` (a dict for fake.json) and the one that plays `tip`: their shas."""
        return self.commit("base", **(base or {"avgs": [10.0]})), self.commit("tip", **(tip or {"avgs": [10.0]}))

    def perf_ab(self, *args, plan=None, python=None):
        if plan is not None:
            self.plan.write_text(json.dumps(plan))
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env.update(TMPDIR=str(self.state), FAKE_LOG=str(self.log), FAKE_PLAN=str(self.plan))
        cmd = ["bash", str(self.repo / "tools" / "perf_ab.sh")] if python is None else [python, str(self.repo / "tools" / "perf_ab.py")]
        r = subprocess.run([*cmd, *args], cwd=self.repo, env=env,
                           capture_output=True, text=True, timeout=120)
        return r.returncode, r.stdout + r.stderr

    def calls(self):
        return [l.split(" ", 3) for l in self.log.read_text().splitlines()] if self.log.exists() else []

    def names(self):
        return [c[0] for c in self.calls()]

    def trees(self):
        root = self.state / "forced-entry-perf-ab"
        return sorted(p.name for p in root.iterdir() if p.name != "runs") if root.is_dir() else []

    def quiet_flags(self):
        """Per run_tests.sh call, the --quiet flags it was handed."""
        return [[a for a in c[3].split() if a.startswith("--quiet")] for c in self.calls()]

    def test_by_default_each_side_plays_two_interleaved_rounds_and_no_round_is_asked_to_be_quiet(self):
        code, out = self.perf_ab(self.base, self.tip)
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)
        self.assertEqual(self.quiet_flags(), [[]] * 4)

    def test_the_quiet_minutes_and_retries_are_the_millisecond_runs_alone(self):
        code, out = self.perf_ab(self.base, self.tip, "--quiet=2.5", "--retries=0", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.quiet_flags(), [[]] * 4)

    def test_rounds_interleave_base_and_tip(self):
        code, out = self.perf_ab(self.base, self.tip, "--rounds=3")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 3)

    def test_each_round_runs_that_revisions_own_run_tests_in_its_own_tree_quiet_and_verbose_on_the_default_ids(self):
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--rounds=1")
        self.assertEqual(code, 0, out)
        (_, base_pwd, _, base_args), (_, tip_pwd, _, tip_args) = self.calls()
        self.assertEqual(Path(base_pwd), (self.state / "forced-entry-perf-ab" / self.base).resolve())
        self.assertEqual(Path(tip_pwd), (self.state / "forced-entry-perf-ab" / self.tip).resolve())
        for args in (base_args, tip_args):
            self.assertIn("--quiet", args.split())
            self.assertIn("--verbose", args.split())
            self.assertIn("--id=" + ",".join(GUARDS), args.split())

    def test_ids_replace_the_default_four(self):
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertTrue(all("--id=perf/match_5v5_stress" in c[3].split() for c in self.calls()), self.calls())
        self.assertNotIn("perf/match_10v10_stress", out)

    def test_every_round_gets_a_fingerprint_directory_of_its_own_as_an_absolute_path(self):
        code, out = self.perf_ab(self.base, self.tip, "--rounds=2")
        self.assertEqual(code, 0, out)
        dirs = [c[2] for c in self.calls()]
        self.assertTrue(all(d.startswith("fp=/") for d in dirs), dirs)
        self.assertEqual(len(set(dirs)), 4, dirs)

    def test_it_prints_the_medians_and_the_delta_in_percent_of_the_base_average_per_test(self):
        base, tip = self.revs({"avgs": [10.0, 10.0, 100.0], "p95": 14.0, "max": 20.0},
                              {"avgs": [11.0, 12.0, 11.0], "p95": 15.0, "max": 25.0})
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=3", "--ids=perf/match_5v5_stress", "--bar=25")
        self.assertEqual(code, 0, out)
        # The median of BASE's 10, 10, 100 is 10 (the outlier is no mean); TIP's is 11. 1 ms is 10 % of BASE's avg.
        self.assertRegex(out, r"avg\s+BASE\s+10\.00 ms\s+TIP\s+11\.00 ms\s+delta \+1\.00 ms \(\+10\.0% of BASE avg\)")
        self.assertRegex(out, r"p95\s+BASE\s+14\.00 ms\s+TIP\s+15\.00 ms\s+delta \+1\.00 ms \(\+10\.0% of BASE avg\)")
        self.assertRegex(out, r"max\s+BASE\s+20\.00 ms\s+TIP\s+25\.00 ms\s+delta \+5\.00 ms \(\+50\.0% of BASE avg\)")
        self.assertIn("perf/match_5v5_stress", out)

    def test_a_delta_over_the_bar_fails_and_one_under_it_passes(self):
        base, tip = self.revs(tip={"avgs": [10.6]})  # +6 % of 10.0
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=2", "--bar=5", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL", out)
        self.assertIn("+6.0%", out)
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=2", "--bar=7", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertIn("PASS", out)

    def test_the_default_bar_is_five_percent(self):
        base, tip = self.revs(tip={"avgs": [10.4]})
        self.assertEqual(self.perf_ab(base, tip, "--ms", "--rounds=1", "--ids=perf/match_5v5_stress")[0], 0)
        base, tip = self.revs(tip={"avgs": [10.6]})
        self.assertEqual(self.perf_ab(base, tip, "--ms", "--rounds=1", "--ids=perf/match_5v5_stress")[0], 1)

    def test_a_tip_that_is_faster_passes(self):
        base, tip = self.revs(tip={"avgs": [8.0]})
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=1", "--bar=0", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertIn("-20.0%", out)

    def test_a_run_tests_that_exits_non_zero_over_a_budget_is_not_a_failed_round(self):
        base, tip = self.revs({"avgs": [20.0]}, {"avgs": [20.5]})
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)
        self.assertIn("+2.5%", out)

    def test_a_loaded_round_is_dropped_and_run_again(self):
        # Call 3 is BASE's second round, marked loaded and 99 ms: its numbers must not enter the median.
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"3": {"loaded": True, "avg": 99.0}})
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip", "base", "base", "tip"], "the round ran again, on the same revision")
        self.assertIn("loaded", out)
        self.assertIn("dropped", out)
        self.assertNotIn("99.00", out)
        self.assertIn("+0.0%", out)

    def test_loaded_reruns_are_capped_and_the_run_says_so(self):
        plan = {str(n): {"loaded": True} for n in range(1, 40)}
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--rounds=2", "--retries=2", "--ids=perf/match_5v5_stress", plan=plan)
        self.assertEqual(code, 2, out)
        self.assertEqual(len(self.calls()), 3, "one run and two reruns, then it gives up")
        self.assertRegex(out, r"still marked loaded after 2 reruns")
        self.assertNotIn("delta", out)

    def test_fingerprints_that_differ_refuse_with_the_first_frame_the_test_and_the_revisions_and_print_no_delta(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 3})
        code, out = self.perf_ab(base, tip, "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 3, "a refusal has an exit code of its own, apart from 1 (over the bar)\n" + out)
        self.assertIn("fights differ from frame 3", out)
        self.assertIn("perf/match_5v5_stress", out)
        self.assertIn(tip[:8], out)
        self.assertNotIn("delta", out)
        self.assertNotIn("PASS", out)
        self.assertEqual(self.names(), ["base", "tip"], "it stops at the first round that shows it")

    def test_two_plays_of_base_that_differ_refuse_too(self):
        # Call 3 is BASE's second round: a revision that does not replay its own fight cannot be compared at all.
        code, out = self.perf_ab(self.base, self.tip, "--rounds=2", "--ids=perf/match_5v5_stress", plan={"3": {"diverge": 2}})
        self.assertEqual(code, 3, out)
        self.assertIn("fights differ from frame 2", out)
        self.assertRegex(out, r"BASE %s round 1 against BASE %s round 2" % (self.base[:8], self.base[:8]))
        self.assertNotIn("delta", out)

    def test_the_first_differing_frame_is_the_first_of_every_test(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 4})
        code, out = self.perf_ab(base, tip, "--rounds=1", "--ids=perf/match_5v5_stress,perf/match_npc_vision")
        self.assertEqual(code, 3, out)
        self.assertIn("fights differ from frame 4: perf/match_5v5_stress", out)

    def test_a_fingerprint_that_is_a_prefix_of_the_other_differs_at_the_frame_it_ends_on(self):
        base, tip = self.revs(tip={"avgs": [10.0], "frames": 4})  # base wrote frames 0..5, tip 0..3
        code, out = self.perf_ab(base, tip, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 3, out)
        self.assertIn("fights differ from frame 4", out)

    def test_a_revision_that_writes_no_fingerprint_ends_the_run_naming_it(self):
        base = self.commit("base", avgs=[10.0], no_fingerprint=True)
        code, out = self.perf_ab(base, base, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 2, out)
        self.assertIn("wrote no fight fingerprint", out)
        self.assertNotIn("delta", out)

    def test_a_test_with_no_perf_lines_ends_the_run_naming_it(self):
        base = self.commit("base", avgs=[10.0], no_perf=True)
        code, out = self.perf_ab(base, base, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 2, out)
        self.assertIn("perf/match_5v5_stress", out)
        self.assertIn("avg/p95/max ms/frame", out)

    def test_the_scratch_trees_are_kept_and_reused_by_the_next_run(self):
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), sorted([self.base, self.tip]))
        (self.state / "forced-entry-perf-ab" / self.base / "built.marker").write_text("godot import")
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1")
        self.assertEqual(code, 0, out)
        self.assertTrue((self.state / "forced-entry-perf-ab" / self.base / "built.marker").exists(), "the tree was not rebuilt")
        listed = self.git("worktree", "list", "--porcelain")
        self.assertEqual(listed.count("forced-entry-perf-ab"), 2, listed)

    def test_the_same_revision_twice_shares_one_tree(self):
        code, out = self.perf_ab("HEAD", self.tip, "--ms", "--rounds=1")  # HEAD is the tip commit of setUp
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), [self.tip])
        self.assertEqual(self.names(), ["tip", "tip"])
        self.assertIn("+0.0%", out)

    def test_revisions_are_resolved_to_shas_first(self):
        code, out = self.perf_ab("HEAD~1", "HEAD", "--rounds=1")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), sorted([self.base, self.tip]))
        self.assertIn(self.base[:8], out)
        self.assertIn(self.tip[:8], out)

    def test_a_tree_deleted_by_hand_is_made_again(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        shutil.rmtree(self.state / "forced-entry-perf-ab" / self.base)
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), sorted([self.base, self.tip]))

    def test_clean_removes_the_trees_this_run_made_and_leaves_no_worktree_record(self):
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1", "--clean")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), [])
        self.assertNotIn("forced-entry-perf-ab", self.git("worktree", "list", "--porcelain"))

    def test_clean_alone_removes_every_scratch_tree(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        self.assertEqual(len(self.trees()), 2)
        code, out = self.perf_ab("--clean")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.trees(), [])
        self.assertNotIn("forced-entry-perf-ab", self.git("worktree", "list", "--porcelain"))

    def test_the_fingerprints_are_removed_when_the_run_ends_clean_and_kept_when_the_fights_differ(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        self.assertFalse((self.state / "forced-entry-perf-ab" / "runs").exists())
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 1})
        code, out = self.perf_ab(base, tip, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertNotEqual(code, 0, out)
        kept = [l.strip() for l in out.splitlines() if l.strip().endswith(".fp")]
        self.assertEqual(len(kept), 2, out)
        self.assertTrue(all(Path(k).is_file() for k in kept), kept)

    def test_a_frame_with_a_character_splitlines_splits_at_is_one_line(self):
        # Row 3 holds a vertical tab (an act can hold odd characters); the fingerprints differ after it, on the same line.
        base, tip = self.revs({"avgs": [10.0], "tail": "\x0babc"}, {"avgs": [10.0], "tail": "\x0bxyz"})
        code, out = self.perf_ab(base, tip, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 3, out)
        self.assertIn("fights differ from frame 3", out)

    def test_a_reused_tree_with_a_tracked_file_changed_is_reset_keeping_the_untracked_and_ignored(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        tree = self.state / "forced-entry-perf-ab" / self.base
        (tree / ".godot").mkdir()
        (tree / ".godot" / "imported.cache").write_text("the import")
        (tree / "built.marker").write_text("untracked")
        (tree / "fake.json").write_text(json.dumps({"name": "base", "avgs": [99.0]}))  # a tracked file changed
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(json.loads((tree / "fake.json").read_text())["avgs"], [10.0], "reset to the sha")
        self.assertNotIn("99.00", out, "the round ran the sha, not the edit")
        self.assertEqual((tree / ".godot" / "imported.cache").read_text(), "the import")
        self.assertEqual((tree / "built.marker").read_text(), "untracked")

    def test_a_clean_reused_tree_is_not_reset(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        tree = self.state / "forced-entry-perf-ab" / self.base
        (tree / "built.marker").write_text("untracked")
        stamp = (tree / "fake.json").stat().st_mtime_ns
        self.assertEqual(self.perf_ab(self.base, self.tip, "--rounds=1")[0], 0)
        self.assertEqual((tree / "fake.json").stat().st_mtime_ns, stamp, "no reset of a clean tree")

    def test_a_rounds_output_is_saved_and_a_failure_that_read_it_names_the_file(self):
        base = self.commit("base", avgs=[10.0], no_perf=True)
        code, out = self.perf_ab(base, base, "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 2, out)
        saved = [Path(w.rstrip(")")) for w in out.split() if w.rstrip(")").endswith("run_tests.out")]
        self.assertEqual(len(saved), 1, out)
        self.assertIn("PERF fake match contact at", saved[0].read_text(), "the whole stdout of the round")

    def test_a_failed_setup_still_cleans_the_trees_already_built(self):
        # The tip's tree path holds a file, so its worktree cannot be made after the base's was.
        root = self.state / "forced-entry-perf-ab"
        root.mkdir()
        (root / self.tip).write_text("in the way")
        code, out = self.perf_ab(self.base, self.tip, "--rounds=1", "--clean")
        self.assertEqual(code, 2, out)
        self.assertEqual(self.calls(), [], "no round ran")
        self.assertFalse((root / self.base).exists(), out)
        self.assertNotIn(self.base, self.git("worktree", "list", "--porcelain"))

    def test_quiet_minutes_reach_every_run_and_without_it_the_default_gate_is_asked_for(self):
        self.assertEqual(self.perf_ab(self.base, self.tip, "--ms", "--rounds=1", "--quiet=2.5")[0], 0)
        self.assertTrue(all("--quiet=2.5" in c[3].split() and "--quiet" not in c[3].split() for c in self.calls()), self.calls())

    def test_a_loaded_mark_after_a_reason_on_a_verdict_line_counts(self):
        # A TIMEOUT or SKIPPED verdict carries a reason before the mark: `... ms)  - timed out after 30.0s  loaded`.
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"3": {"loaded": True, "reason": "  - timed out after 30.0s", "avg": 99.0}})
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip", "base", "base", "tip"])
        self.assertNotIn("99.00", out)

    def test_a_loaded_mark_is_the_exact_suffix_of_a_verdict_line(self):
        # A verdict line that ends in the word loaded without the two spaces godot_slot.py puts before it is not marked.
        base = self.commit("base", avgs=[10.0], verdict_tail=" reloaded")
        code, out = self.perf_ab(base, base, "--ms", "--rounds=1", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertNotIn("dropped", out)
        self.assertEqual(self.names(), ["base", "base"])

    # By default the main-thread instructions are compared (the fake's "counts", millions a frame); the ms are only shown.

    def test_the_same_counts_pass_at_the_default_bar_whatever_the_milliseconds_say(self):
        base, tip = self.revs({"avgs": [10.0], "counts": [200.0]}, {"avgs": [20.0], "counts": [200.0]})  # +100 % ms
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertIn("main-thread instructions", out)
        self.assertIn("bar 1% of BASE avg", out)
        self.assertRegex(out, r"avg\s+BASE\s+200\.000 M\s+TIP\s+200\.000 M\s+delta \+0\.000 M \(\+0\.00% of BASE avg\)")
        self.assertRegex(out, r"ms, not compared: avg BASE 10\.00 ms  TIP 20\.00 ms")
        self.assertEqual(out.count(" ms  TIP"), 1, "one line of milliseconds a test, and no millisecond table\n" + out)
        self.assertNotIn("FAIL: over the bar", out)

    def test_two_percent_more_instructions_fails_the_default_bar_even_with_faster_milliseconds(self):
        base, tip = self.revs({"avgs": [10.0], "counts": [200.0]}, {"avgs": [5.0], "counts": [204.0]})
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL: avg delta +2.00% of BASE avg, bar 1%", out)
        self.assertIn("FAIL: over the bar: perf/match_5v5_stress", out)

    def test_the_default_bar_of_the_instructions_is_one_percent(self):
        for counts, expected in ((201.8, 0), (202.2, 1)):  # +0.9 % and +1.1 % of 200
            base, tip = self.revs({"counts": [200.0]}, {"counts": [counts]})
            code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
            self.assertEqual(code, expected, out)

    def test_a_bar_given_holds_while_counting(self):
        base, tip = self.revs({"counts": [200.0]}, {"counts": [204.0]})  # +2 %: over the default 1 %
        for bar, expected in (("3", 0), ("1.5", 1)):
            code, out = self.perf_ab(base, tip, "--bar=" + bar, "--ids=perf/match_5v5_stress")
            self.assertEqual(code, expected, out)
            self.assertIn("medians of main-thread instructions/frame, bar %s%% of BASE avg" % bar, out)

    def test_it_prints_the_medians_of_the_counts_and_holds_only_their_average(self):
        base, tip = self.revs({"counts": [200.0, 200.0, 900.0], "counts_p95": 300.0, "counts_max": 400.0},
                              {"counts": [201.0], "counts_p95": 360.0, "counts_max": 500.0})
        code, out = self.perf_ab(base, tip, "--rounds=3", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, "p95 +30 % and max +50 % of BASE's average are printed, not held\n" + out)
        # The median of BASE's 200, 200, 900 is 200.
        self.assertRegex(out, r"avg\s+BASE\s+200\.000 M\s+TIP\s+201\.000 M\s+delta \+1\.000 M \(\+0\.50% of BASE avg\)")
        self.assertRegex(out, r"p95\s+BASE\s+300\.000 M\s+TIP\s+360\.000 M\s+delta \+60\.000 M \(\+30\.00% of BASE avg\)")
        self.assertRegex(out, r"max\s+BASE\s+400\.000 M\s+TIP\s+500\.000 M\s+delta \+100\.000 M \(\+50\.00% of BASE avg\)")

    def test_a_guard_over_its_budget_is_still_no_failed_round(self):
        base, tip = self.revs({"avgs": [20.0]}, {"avgs": [20.0]})  # the fake's run_tests.sh exits 1
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)

    # Without counts on a revision the whole run is done again in quiet milliseconds, as before there were counts.

    def assert_fell_back(self, out, side, sha, test_id, reason, rounds=6, bar=5):
        """It said twice (when it switched, and in the report) which revision, test and reason, played one unquiet round a side
        and then the whole millisecond run quiet, and reports milliseconds alone."""
        said = "no instruction counts from %s %s for %s (%s)" % (side, sha[:8], test_id, reason)
        self.assertEqual(out.count(said), 2, out)
        self.assertEqual(self.names(), ["base", "tip"] * (1 + rounds))
        self.assertEqual(self.quiet_flags(), [[]] * 2 + [["--quiet"]] * (2 * rounds))
        self.assertEqual(len({c[2] for c in self.calls()}), len(self.calls()), "no round reads an earlier one's fingerprints")
        report = out[out.rindex("\nperf_ab: BASE "):]
        self.assertIn(said, report)
        self.assertIn("%d rounds each, medians of ms/frame, bar %g%% of BASE avg" % (rounds, bar), report)
        self.assertRegex(report, r"avg\s+BASE\s+\d+\.\d\d ms")
        self.assertNotRegex(report, r"\d M\b|not compared")

    def test_a_base_without_counts_switches_the_whole_run_to_quiet_milliseconds_and_says_so_twice(self):
        base, tip = self.revs({"no_counts": "only macOS counts instructions"})
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assert_fell_back(out, "BASE", base, "perf/match_5v5_stress", "only macOS counts instructions")

    def test_a_tip_from_before_there_were_counts_switches_the_run_and_the_milliseconds_are_held_to_their_bar(self):
        base, tip = self.revs({"counts": [200.0]}, {"avgs": [10.6], "no_count_lines": True})  # +6 % ms
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL: avg delta +6.0% of BASE avg, bar 5%", out)
        self.assert_fell_back(out, "TIP", tip, "perf/match_5v5_stress", "no instruction line")

    def test_one_test_without_counts_switches_the_run_of_all_of_them(self):
        base, tip = self.revs(tip={"no_counts": "a windowed run never loads the counter", "only": ["perf/match_npc_vision"]})
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress,perf/match_npc_vision")
        self.assertEqual(code, 0, out)
        self.assert_fell_back(out, "TIP", tip, "perf/match_npc_vision", "a windowed run never loads the counter")
        self.assertIn("perf/match_5v5_stress\n  avg  BASE   10.00 ms", out)
        # the second test of a round printing no line at all: the first test's counts are not its own
        self.log.unlink()
        base, tip = self.revs(tip={"no_count_lines": True, "only": ["perf/match_npc_vision"]})
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress,perf/match_npc_vision")
        self.assertEqual(code, 0, out)
        self.assert_fell_back(out, "TIP", tip, "perf/match_npc_vision", "no instruction line")

    def test_counts_missing_in_a_later_round_switch_the_run_too(self):
        # Call 3 is BASE's second round: a reason with parentheses of its own.
        code, out = self.perf_ab(self.base, self.tip, "--ids=perf/match_5v5_stress", plan={"3": {"no_counts": "lost (twice)"}})
        self.assertEqual(code, 0, out)
        self.assertEqual(out.count("for perf/match_5v5_stress (lost (twice))"), 2, out)
        self.assertEqual(self.quiet_flags(), [[]] * 4 + [["--quiet"]] * 12)

    def test_rounds_and_bar_given_hold_in_the_fallback_which_uses_no_number_of_the_earlier_rounds(self):
        # The instruction rounds (calls 1 and 2) read 99 ms: one of them in a median would move it from 10.
        base, tip = self.revs({"no_counts": "off"}, {"avgs": [10.0, 11.0]})  # TIP's millisecond round: +10 %
        code, out = self.perf_ab(base, tip, "--rounds=1", "--bar=11", "--ids=perf/match_5v5_stress",
                                 plan={"1": {"avg": 99.0}, "2": {"avg": 99.0}})
        self.assertEqual(code, 0, out)
        self.assert_fell_back(out, "BASE", base, "perf/match_5v5_stress", "off", rounds=1, bar=11)
        self.assertRegex(out, r"avg\s+BASE\s+10\.00 ms\s+TIP\s+11\.00 ms")
        self.assertNotIn("99.00", out)

    def test_different_fights_falls_back_to_ten_rounds(self):
        base, tip = self.revs(tip={"no_counts": "off", "diverge": 3})
        code, out = self.perf_ab(base, tip, "--different-fights", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assert_fell_back(out, "TIP", tip, "perf/match_5v5_stress", "off", rounds=10)
        self.assertIn("(different fights)", out)

    def test_the_fallback_drops_a_loaded_round_and_runs_it_again(self):
        # Call 3 is the first millisecond round, after the two that found no counts.
        base, tip = self.revs({"no_counts": "off"})
        code, out = self.perf_ab(base, tip, "--rounds=2", "--quiet=2", "--ids=perf/match_5v5_stress",
                                 plan={"3": {"loaded": True, "avg": 99.0}})
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip", "base", "base", "tip", "base", "tip"])
        self.assertEqual(self.quiet_flags(), [[]] * 2 + [["--quiet=2"]] * 5, "the minutes are the millisecond run's")
        self.assertNotIn("99.00", out)

    def assert_counted(self, base, tip):
        """A same-fight run of `base` and `tip` compares their instructions (500 against 502 M), asking for no quiet."""
        base, tip = self.revs({"counts": [500.0], **base}, {"counts": [502.0], **tip})
        self.log.unlink(missing_ok=True)
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.quiet_flags(), [[]] * 4, out)
        self.assertRegex(out, r"avg\s+BASE\s+500\.000 M\s+TIP\s+502\.000 M\s+delta \+2\.000 M \(\+0\.40% of BASE avg\)")
        return out

    def test_a_base_that_only_reports_its_counts_is_compared_with_a_tip_that_judges_them(self):
        self.assert_counted({}, {"counted_by": "ceiling 168 M"})

    def test_a_tip_that_only_reports_its_counts_is_compared_with_a_base_that_judges_them(self):
        self.assert_counted({"counted_by": "ceiling 168 M"}, {})

    def test_a_count_with_no_ceiling_to_judge_it_is_counted_too(self):
        self.assert_counted({"counted_by": "no ceiling"}, {"counted_by": "no ceiling"})

    def test_milliseconds_printed_as_not_judged_are_read_counting_and_in_the_fallback(self):
        note = {"ms_note": ", not judged"}
        out = self.assert_counted({}, {"counted_by": "ceiling 168 M", **note})
        self.assertIn("ms, not compared: avg BASE 10.00 ms  TIP 10.00 ms", out)
        base, tip = self.revs({"no_count_lines": True}, {"avgs": [10.2], "counted_by": "ceiling 168 M", **note})
        code, out = self.perf_ab(base, tip, "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"avg\s+BASE\s+10\.00 ms\s+TIP\s+10\.20 ms")

    def test_ms_asks_for_the_quiet_millisecond_run_on_revisions_with_counts(self):
        base, tip = self.revs({"counts": [200.0]}, {"counts": [300.0]})
        code, out = self.perf_ab(base, tip, "--ms", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 6)
        self.assertEqual(self.quiet_flags(), [["--quiet"]] * 12)
        self.assertIn("medians of ms/frame, bar 5% of BASE avg", out)
        self.assertNotRegex(out, r"\d M\b|not compared|instructions")

    # A guard's instruction counter that is broken is a fault to fix, not a revision without counts.

    def assert_broken(self, result, side, sha, test_id, reason, rounds_played):
        code, out = result
        self.assertEqual(code, 2, out)
        self.assertRegex(out, r"%s %s: %s: the instruction counter is broken: %s " % (side, sha[:8], test_id, reason))
        self.assertIn("--ms", out)
        self.assertNotIn("delta", out)
        self.assertEqual(self.names(), rounds_played)
        self.assertEqual(self.quiet_flags(), [[]] * len(rounds_played), "no millisecond run followed")

    def test_a_broken_counter_ends_the_run_naming_the_revision_the_test_and_the_reason(self):
        base, tip = self.revs(tip={"broken": "thread_selfcounts read zero instructions", "only": ["perf/match_npc_vision"]})
        result = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress,perf/match_npc_vision")
        self.assert_broken(result, "TIP", tip, "perf/match_npc_vision", "thread_selfcounts read zero instructions", ["base", "tip"])

    def test_a_counter_that_ended_the_test_before_its_milliseconds_is_named_too(self):
        # A library the engine cannot open ends the test a physics frame later: no PERF measurement, no fingerprint.
        base, tip = self.revs({"broken": "it cannot be loaded: x.gdextension is missing", "no_ms": True})
        result = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assert_broken(result, "BASE", base, "perf/match_5v5_stress", r"it cannot be loaded: x\.gdextension is missing", ["base"])

    def test_a_broken_counter_wins_over_no_counts_on_the_other_side(self):
        base, tip = self.revs({"no_counts": "off"}, {"broken": "stood still"})
        self.assert_broken(self.perf_ab(base, tip, "--ids=perf/match_5v5_stress"), "TIP", tip, "perf/match_5v5_stress",
                           "stood still", ["base", "tip"])
        self.log.unlink()
        base, tip = self.revs({"broken": "stood still"}, {"no_counts": "off"})
        self.assert_broken(self.perf_ab(base, tip, "--ids=perf/match_5v5_stress"), "BASE", base, "perf/match_5v5_stress",
                           "stood still", ["base"])

    def test_a_counter_that_breaks_in_a_later_round_ends_the_run(self):
        result = self.perf_ab(self.base, self.tip, "--ids=perf/match_5v5_stress", plan={"3": {"broken": "implausible count"}})
        self.assert_broken(result, "BASE", self.base, "perf/match_5v5_stress", "implausible count", ["base", "tip", "base"])

    def test_a_round_with_a_broken_counter_and_another_fight_names_the_counter(self):
        base, tip = self.revs(tip={"broken": "stood still", "diverge": 3})
        self.assert_broken(self.perf_ab(base, tip, "--ids=perf/match_5v5_stress"), "TIP", tip, "perf/match_5v5_stress",
                           "stood still", ["base", "tip"])

    def test_ms_compares_the_milliseconds_of_a_revision_with_a_broken_counter(self):
        base, tip = self.revs(tip={"broken": "stood still"})
        code, out = self.perf_ab(base, tip, "--ms", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)
        self.assertNotIn("broken", out)

    # --different-fights: BASE and TIP may play other fights; each side must still replay its own (the fake's `diverge` makes a
    # revision play another fight than the other one; a plan entry's `diverge` makes one round differ from its side's first).

    def test_strict_mode_keeps_six_rounds_by_default(self):
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 6)
        self.assertNotIn("different fights", out)

    def test_different_fights_defaults_to_ten_interleaved_rounds(self):
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--different-fights", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 10)

    def test_different_fights_compares_instructions_over_two_rounds_at_a_five_percent_bar(self):
        for counts, expected in ((208.0, 0), (212.0, 1)):  # +4 % and +6 % of 200
            base, tip = self.revs({"counts": [200.0]}, {"counts": [counts], "diverge": 3})
            self.log.unlink(missing_ok=True)
            code, out = self.perf_ab(base, tip, "--different-fights", "--ids=perf/match_5v5_stress")
            self.assertEqual(code, expected, out)
            self.assertEqual(self.names(), ["base", "tip"] * 2)
            self.assertEqual(self.quiet_flags(), [[]] * 4)
            self.assertIn("bar 5% of BASE avg", out)
            self.assertRegex(out, r"fights: BASE and TIP differ from frame 3")
            self.assertRegex(out, r"avg\s+BASE\s+200\.000 M\s+TIP\s+%.3f M" % counts)

    def test_different_fights_with_fewer_than_two_rounds_is_a_usage_error(self):
        # One round gives no second play of a side to check against its first: the mode would accept a revision that never replays.
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=1")
        self.assertEqual(code, 2, out)
        self.assertIn("--different-fights wants --rounds=2 or more", out)
        self.assertEqual(self.calls(), [])
        self.assertEqual(self.trees(), [])
        self.assertEqual(self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")[0], 0)

    def test_the_two_refusals_say_which_one_they_are(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 3})
        _, strict = self.perf_ab(base, tip, "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertIn("perf_ab: fights differ from frame 3", strict)
        _, own = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress",
                              plan={"4": {"diverge": 2}})
        self.assertIn("perf_ab: TIP does not replay its own fight, from frame 2", own)
        self.assertNotIn("fights differ from frame", own)

    def test_rounds_given_beat_the_different_fights_default(self):
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=3", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip"] * 3)

    def test_different_fights_does_not_refuse_when_base_and_tip_play_other_fights(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 3})
        code, out = self.perf_ab(base, tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertNotIn("fights differ from frame", out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)

    def test_the_same_pair_is_refused_without_the_mode_and_read_with_it(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 3})
        self.assertEqual(self.perf_ab(base, tip, "--rounds=1", "--ids=perf/match_5v5_stress")[0], 3)
        self.assertEqual(self.perf_ab(base, tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")[0], 0)

    def test_different_fights_labels_the_report_and_prints_the_medians_with_p95_and_max(self):
        base, tip = self.revs({"avgs": [10.0, 10.0, 100.0], "p95": 14.0, "max": 20.0},
                              {"avgs": [11.0, 12.0, 11.0], "p95": 15.0, "max": 25.0, "diverge": 2})
        code, out = self.perf_ab(base, tip, "--ms", "--different-fights", "--rounds=3", "--ids=perf/match_5v5_stress", "--bar=25")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"(?i)different fights")
        self.assertRegex(out, r"avg\s+BASE\s+10\.00 ms\s+TIP\s+11\.00 ms\s+delta \+1\.00 ms \(\+10\.0% of BASE avg\)")
        self.assertRegex(out, r"p95\s+BASE\s+14\.00 ms\s+TIP\s+15\.00 ms\s+delta \+1\.00 ms \(\+10\.0% of BASE avg\)")
        self.assertRegex(out, r"max\s+BASE\s+20\.00 ms\s+TIP\s+25\.00 ms\s+delta \+5\.00 ms \(\+50\.0% of BASE avg\)")

    def test_different_fights_says_per_test_whether_the_two_sides_played_the_same_fight(self):
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 4})
        code, out = self.perf_ab(base, tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"fights: BASE and TIP differ from frame 4")
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"fights: BASE and TIP played the same fight")

    def test_different_fights_still_holds_the_avg_delta_to_the_bar(self):
        base, tip = self.revs(tip={"avgs": [10.6], "diverge": 3})
        code, out = self.perf_ab(base, tip, "--ms", "--different-fights", "--rounds=2", "--bar=5", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL", out)
        self.assertIn("+6.0%", out)
        code, out = self.perf_ab(base, tip, "--ms", "--different-fights", "--rounds=2", "--bar=7", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 0, out)

    def test_different_fights_refuses_a_tip_that_does_not_replay_its_own_fight(self):
        # Call 4 is TIP's second round: it plays another fight than TIP's first (call 2) from frame 2.
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"4": {"diverge": 2}})
        self.assertEqual(code, 3, out)
        self.assertRegex(out, r"TIP %s" % self.tip[:8])
        self.assertIn("frame 2", out)
        self.assertIn("perf/match_5v5_stress", out)
        self.assertRegex(out, r"TIP %s round 1 against TIP %s round 2" % (self.tip[:8], self.tip[:8]))
        self.assertNotIn("delta", out)
        self.assertNotIn("PASS", out)
        self.assertEqual(self.names(), ["base", "tip", "base", "tip"], "it stops at the round that shows it")

    def test_different_fights_refuses_a_base_that_does_not_replay_its_own_fight(self):
        # Call 3 is BASE's second round.
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"3": {"diverge": 5}})
        self.assertEqual(code, 3, out)
        self.assertRegex(out, r"BASE %s round 1 against BASE %s round 2" % (self.base[:8], self.base[:8]))
        self.assertIn("frame 5", out)
        self.assertNotIn("delta", out)

    def test_another_fight_is_refused_before_a_round_without_counts_falls_back(self):
        base, tip = self.revs(tip={"diverge": 3, "no_counts": "off"})
        code, out = self.perf_ab(base, tip, "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 3, out)
        self.assertIn("fights differ from frame 3", out)
        self.assertEqual(self.names(), ["base", "tip"])
        self.log.unlink()
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--ids=perf/match_5v5_stress",
                                 plan={"4": {"diverge": 2, "no_counts": "off"}})
        self.assertEqual(code, 3, out)
        self.assertIn("TIP does not replay its own fight, from frame 2", out)
        self.assertEqual(self.names(), ["base", "tip"] * 2)

    def test_different_fights_compares_each_round_to_its_sides_first_not_to_the_other_side(self):
        # TIP plays another fight than BASE, and the same one every round: no refusal over many rounds.
        base, tip = self.revs(tip={"avgs": [10.0], "diverge": 1})
        code, out = self.perf_ab(base, tip, "--different-fights", "--rounds=4", "--ids=perf/match_5v5_stress,perf/match_npc_vision")
        self.assertEqual(code, 0, out)

    def test_different_fights_still_ends_on_a_missing_fingerprint(self):
        base = self.commit("base", avgs=[10.0], no_fingerprint=True)
        code, out = self.perf_ab(base, base, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress")
        self.assertEqual(code, 2, out)
        self.assertIn("wrote no fight fingerprint", out)

    def test_different_fights_keeps_the_fingerprints_of_a_refusal(self):
        code, out = self.perf_ab(self.base, self.tip, "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"4": {"diverge": 2}})
        self.assertEqual(code, 3, out)
        kept = [l.strip() for l in out.splitlines() if l.strip().endswith(".fp")]
        self.assertEqual(len(kept), 2, out)
        self.assertTrue(all(Path(k).is_file() for k in kept), kept)

    def test_different_fights_drops_a_loaded_round_as_the_strict_mode_does(self):
        code, out = self.perf_ab(self.base, self.tip, "--ms", "--different-fights", "--rounds=2", "--ids=perf/match_5v5_stress",
                                 plan={"3": {"loaded": True, "avg": 99.0}})
        self.assertEqual(code, 0, out)
        self.assertEqual(self.names(), ["base", "tip", "base", "base", "tip"])
        self.assertNotIn("99.00", out)

    def test_it_runs_under_the_oldest_python_3_on_the_machine(self):
        old = Path("/usr/bin/python3")  # macOS ships 3.9: no `int | None` evaluated at import, no match statement
        if not old.exists():
            self.skipTest("no /usr/bin/python3")
        code, out = self.perf_ab(self.base, self.tip, "--rounds=2", python=str(old))
        self.assertEqual(code, 0, out)
        self.assertIn("perf_ab: PASS", out)

    def test_argument_errors_exit_2_before_any_tree_or_run(self):
        for args in ([], [self.base], [self.base, self.tip, "HEAD"], [self.base, self.tip, "--rounds=0"],
                     [self.base, self.tip, "--rounds=x"], [self.base, self.tip, "--rounds=-2"], [self.base, self.tip, "--bar=-1"],
                     [self.base, self.tip, "--bar=x"], [self.base, self.tip, "--ids="], [self.base, self.tip, "--ids=perf/a b"],
                     [self.base, self.tip, "--retries=x"], [self.base, self.tip, "--quiet=0"], [self.base, self.tip, "--quiet=x"], [self.base, self.tip, "--nope"], ["nosuchrev", self.tip],
                     [self.base, "nosuchrev"]):
            with self.subTest(args=args):
                code, out = self.perf_ab(*args)
                self.assertEqual(code, 2, out)
                self.assertRegex(out, r"usage:|unknown revision")
                self.assertEqual(self.calls(), [])
                self.assertEqual(self.trees(), [])

    def test_the_unknown_revision_is_named(self):
        code, out = self.perf_ab("nosuchrev", self.tip)
        self.assertEqual(code, 2, out)
        self.assertIn("unknown revision: nosuchrev", out)


if __name__ == "__main__":
    unittest.main()
