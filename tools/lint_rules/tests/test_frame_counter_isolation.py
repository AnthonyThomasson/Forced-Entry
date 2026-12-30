"""Tests for the `frame_counter_isolation` lint rule (tools/lint_rules/rules/frame_counter_isolation.py): the game never
loads or names the instruction counter (tools/frame_counter/), and under tests/ only its one reader does.

It fails when scenes/, addons/, project.godot or tests/ hold the text `tools/frame_counter`, `fe_frame_counter`,
`FeFrameCounter` or `FE_FRAME_COUNTER` (in a comment too), or a file of the shim's (`*fe_frame_counter*`,
`frame_counter.gdextension`, a path `tools/frame_counter*`), except in tests/_perf/instruction_counter.gd, whose
findings are listed as allowed.
"""
import unittest

from tools.lint_rules import runner
from tools.lint_rules.tests.support import RULES, ROOT, TempTree, run_runner, write

TEXTS = ("tools/frame_counter", "fe_frame_counter", "FeFrameCounter", "FE_FRAME_COUNTER")
# The library's name has a `lib` ahead, the entry symbol and a longer variable a tail: each is still the counter.
SPELLINGS = (*TEXTS, "libfe_frame_counter", "fe_frame_counter_init", "FE_FRAME_COUNTER_PATH", "_FeFrameCounter")
# Other words that hold those letters.
OTHER_WORDS = ("strafe_frame_counter", "SAFE_FRAME_COUNTER", "devtools/frame_counter", "StrafeFrameCounter")
PLACES = {"scenes": "scenes/general/brain.gd", "tests": "tests/perf/x_test.gd", "addons": "addons/kit/plugin.gd"}
NAMES = ("fe_frame_counter.gdextension", "libfe_frame_counter.dylib", "frame_counter.gdextension",
         "tools/frame_counter/x.gd")
READER = "tests/_perf/instruction_counter.gd"


def the_rule():
    rules = [r for r in runner.load_rules(RULES) if r.NAME == "frame_counter_isolation"]
    if not rules:
        raise AssertionError("no rule named frame_counter_isolation in tools/lint_rules/rules/")
    return rules[0]


def clean_tree(root) -> None:
    write(root, "project.godot", "config_version=5\n")
    write(root, "scenes/main.gd", "extends Node\n")
    write(root, "tests/ai/brain_test.gd", "extends GameTest\n")
    write(root, "addons/kit/plugin.cfg", "[plugin]\nname=\"kit\"\n")


def planted(text: str) -> str:
    return f"extends Node\n\n# {text} planted here\nvar x := 1\n"


class BreachTests(unittest.TestCase):
    def test_each_reserved_text_in_each_place_is_found_with_its_line(self):
        rule = the_rule()
        for text in SPELLINGS:
            for rel in [*PLACES.values(), "project.godot", "tests/_perf/other.gd", "tests/_harness/x_probe.gd"]:
                with self.subTest(text=text, rel=rel), TempTree() as root:
                    clean_tree(root)
                    write(root, rel, planted(text))
                    found = [tuple(f) for f in rule.check(root, None)]
                    self.assertEqual([(p, l) for p, l, _m in found], [(rel, 3)], found)
                    self.assertTrue(any(t in found[0][2] for t in TEXTS if t in text), found)

    def test_the_game_may_not_name_the_reader_either(self):
        rule = the_rule()
        line = f'const Counter := preload("res://{READER}")'
        for rel in ("scenes/general/brain.gd", "addons/kit/plugin.gd", "project.godot"):
            with self.subTest(rel=rel), TempTree() as root:
                clean_tree(root)
                write(root, rel, planted(line))
                found = [(f.path, f.line) for f in rule.check(root, None)]
                self.assertEqual(found, [(rel, 3)])

    def test_a_file_of_the_shims_in_each_place_is_found(self):
        rule = the_rule()
        for name in NAMES:
            for place in PLACES:
                with self.subTest(name=name, place=place), TempTree() as root:
                    clean_tree(root)
                    write(root, f"{place}/deep/{name}", "nothing reserved inside\n")
                    found = [f.path for f in rule.check(root, None)]
                    self.assertTrue(found and all(p.startswith(f"{place}/deep/") for p in found), found)

    def test_paths_limit_the_check(self):
        rule = the_rule()
        with TempTree() as root:
            clean_tree(root)
            write(root, "scenes/ai/a.gd", planted("FeFrameCounter"))
            write(root, "scenes/ui/b.gd", planted("FeFrameCounter"))
            self.assertEqual([f.path for f in rule.check(root, ["scenes/ai"])], ["scenes/ai/a.gd"])


class PassTests(unittest.TestCase):
    def test_the_one_reader_may_name_it(self):
        with TempTree() as root:
            clean_tree(root)
            write(root, READER, "".join(planted(t) for t in TEXTS))
            run = run_runner(root, "--rule=frame_counter_isolation")
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn(f"{READER}:3:", run.stdout)
        self.assertIn("(allowed:", run.stdout)

    def test_the_tool_itself_docs_and_the_readers_name_are_free(self):
        with TempTree() as root:
            clean_tree(root)
            write(root, "tools/frame_counter/fe_frame_counter.c", "/* FeFrameCounter */\n")
            write(root, "tools/run_tests.sh", "export FE_FRAME_COUNTER=$(tools/frame_counter/build.sh)\n")
            write(root, "docs/adr/0001.md", "tools/frame_counter, FeFrameCounter\n")
            write(root, "tests/perf/x_test.gd",
                  "extends GameTest\nconst Counter := preload(\"res://tests/_perf/instruction_counter.gd\")\n"
                  "var frame_counter := 0  # counts frames\n")
            self.assertEqual(the_rule().check(root, None), [])

    def test_other_words_holding_the_letters_are_free(self):
        with TempTree() as root:
            clean_tree(root)
            write(root, "scenes/ai/strafe_frame_counter.gd", "".join(planted(t) for t in OTHER_WORDS))
            write(root, "scenes/ai/b.gd", planted("cpu_instruction_counter.gd"))
            write(root, "addons/kit/safe_frame_counter/x.gd", "extends Node\n")
            self.assertEqual(the_rule().check(root, None), [])

    def test_the_real_tree_passes(self):
        run = run_runner(ROOT, "--rule=frame_counter_isolation")
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)


class ThroughTheRunnerTests(unittest.TestCase):
    def test_the_runner_fails_on_a_breach_and_passes_a_clean_tree(self):
        with TempTree() as root:
            clean_tree(root)
            ok = run_runner(root, "--rule=frame_counter_isolation")
            write(root, "scenes/main.gd", planted("tools/frame_counter"))
            bad = run_runner(root, "--rule=frame_counter_isolation")
        self.assertEqual(ok.returncode, 0, ok.stdout + ok.stderr)
        self.assertEqual(bad.returncode, 1, bad.stdout + bad.stderr)
        self.assertIn("scenes/main.gd:3", bad.stdout)


if __name__ == "__main__":
    unittest.main()
