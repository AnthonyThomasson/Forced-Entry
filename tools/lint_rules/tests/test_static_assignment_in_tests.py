"""Tests for the `static_assignment_in_tests` lint rule (tools/lint_rules/rules/static_assignment_in_tests.py): a test
changes a script static, an autoload's property or `Engine.time_scale` through `StaticLedger.override` (interface 11),
which puts it back; a direct write leaks into the next test of the process.

It fails, with the line, on a direct write under tests/ to a static var reached through a `class_name` or a const
preload (and the aliases of those a scan can resolve), to an autoload's property or to `Engine.time_scale`, spelled as
an assignment or as `.set("prop", v)`; it passes on reads, comparisons, instance properties, comments, strings,
`StaticLedger.override` and the game under scenes/. Its ALLOW list keeps the harness tests that must write plainly,
line by line. The rule is read the way the runner reads it, called on temp trees, then run through the runner's CLI.
"""
import unittest

from tools.lint_rules import runner
from tools.lint_rules.tests.support import ROOT, RULES, TempTree, run_runner, write

NAME = "static_assignment_in_tests"

PROJECT = """config_version=5

[autoload]

Despawner="*res://scenes/general/despawner.gd"
EventBus="*res://scenes/general/event_bus.gd"

[debug]

gdscript/warnings/untyped_declaration=1
"""

BLOOD = """class_name BloodConfig
extends RefCounted
## Holder.

static var enabled := true
static var drops: Array[int] = [1]
@warning_ignore("unused_private_class_variable") static var _hidden := 0
const MOST := 3


static func reset() -> void:
	enabled = true
"""


def the_rule():
    rules = [r for r in runner.load_rules(RULES) if r.NAME == NAME]
    if not rules:
        raise AssertionError(f"no rule named {NAME} in tools/lint_rules/rules/")
    return rules[0]


def script(body: str, head: str = "extends GameTest") -> str:
    """A script whose line 5 is the first line of `body`."""
    return f"{head}\n\n\nfunc run(t: TestContext) -> void:\n{body}\tt.check(true, \"x\")\n"


def tree(root, **extra):
    """The game side of a temp tree: project.godot's autoloads and a config holder, plus `extra` files."""
    write(root, "project.godot", PROJECT)
    write(root, "scenes/physics/blood/blood_config.gd", BLOOD)
    for rel, text in extra.items():
        write(root, rel, text)


def found_lines(root, paths=None):
    return [(f.path, f.line) for f in the_rule().check(root, paths)]


class ClassNameTests(unittest.TestCase):
    def test_a_write_to_a_static_through_its_class_name_is_found_with_its_line(self):
        for body in ("\tBloodConfig.enabled = false\n", "\tBloodConfig._hidden += 1\n",
                     "\tBloodConfig._hidden -= 1\n", "\tBloodConfig._hidden *= 2\n", "\tBloodConfig._hidden |= 4\n",
                     "\tBloodConfig._hidden **= 2\n", "\tBloodConfig._hidden <<= 1\n", "\tBloodConfig.drops[0] = 2\n",
                     "\tif true: BloodConfig.enabled = false\n", "\tprint(1); BloodConfig.enabled = false\n"):
            with self.subTest(body=body), TempTree() as root:
                tree(root)
                write(root, "tests/physics/a_test.gd", script(body))
                self.assertEqual(found_lines(root), [("tests/physics/a_test.gd", 5)])
                message = the_rule().check(root, None)[0].message
                self.assertIn("BloodConfig.", message, "the message names what was written")
                self.assertIn("StaticLedger.override", message, "the message says what to write instead")

    def test_reads_instances_comments_strings_and_the_ledger_pass(self):
        body = ("\tif BloodConfig.enabled == false or BloodConfig._hidden >= 1 or BloodConfig._hidden <= 0:\n"
                "\t\tpass\n"
                "\tvar was := BloodConfig.enabled\n"
                "\tvar other: bool = BloodConfig.enabled != was\n"
                "\t# BloodConfig.enabled = false\n"
                "\tprint(\"BloodConfig.enabled = false\")\n"
                "\tStaticLedger.override(BloodConfig, &\"enabled\", false)\n"
                "\tt.world.enabled = false\n"
                "\tt.BloodConfig.enabled = false\n")
        with TempTree() as root:
            tree(root)
            write(root, "tests/physics/a_test.gd", script(body))
            write(root, "scenes/physics/blood/blood.gd", script("\tBloodConfig.enabled = false\n", "extends Node"))
            self.assertEqual(found_lines(root), [])

    def test_a_static_inherited_from_a_base_class_is_found(self):
        with TempTree() as root:
            tree(root, **{"scenes/general/tuned.gd": "class_name Tuned\nextends BloodConfig\n"})
            write(root, "tests/physics/a_test.gd", script("\tTuned.enabled = false\n"))
            self.assertEqual(found_lines(root), [("tests/physics/a_test.gd", 5)])

    def test_paths_limit_the_check(self):
        with TempTree() as root:
            tree(root)
            write(root, "tests/physics/a_test.gd", script("\tBloodConfig.enabled = false\n"))
            write(root, "tests/ui/b_test.gd", script("\tBloodConfig.enabled = false\n"))
            self.assertEqual(found_lines(root, ["tests/ui"]), [("tests/ui/b_test.gd", 5)])


KNOBS = """extends RefCounted
## A holder with no class_name.

static var cap := 4

const Blood := BloodConfig
"""

PROBE = """extends RefCounted
## A test helper.

const Knobs := preload("res://scenes/general/knobs.gd")
const SIZE := Vector2(1, 1)
"""


class ConstPreloadTests(unittest.TestCase):
    def tree(self, root):
        tree(root, **{"scenes/general/knobs.gd": KNOBS, "tests/_general/probe.gd": PROBE})

    def check_flagged(self, head: str, body: str, receiver: str):
        with TempTree() as root:
            self.tree(root)
            write(root, "tests/general/a_test.gd", script(body, "extends GameTest\n" + head))
            line = 5 + head.count("\n") + 1
            self.assertEqual(found_lines(root), [("tests/general/a_test.gd", line)])
            self.assertIn(receiver, the_rule().check(root, None)[0].message)

    def test_a_write_through_a_const_preload_is_found(self):
        self.check_flagged('const Knobs := preload("res://scenes/general/knobs.gd")', "\tKnobs.cap = 9\n", "Knobs.cap")
        self.check_flagged('const Knobs = preload("../../scenes/general/knobs.gd")', "\tKnobs.cap += 1\n", "Knobs.cap")

    def test_an_alias_a_scan_can_resolve_is_followed(self):
        preload_probe = 'const Probe := preload("res://tests/_general/probe.gd")'
        # a const of a class_name, of another const, of a preload's const; a holder's own alias
        self.check_flagged("const Blood := BloodConfig", "\tBlood.enabled = false\n", "Blood.enabled")
        self.check_flagged("const A := BloodConfig\nconst B: Script = A", "\tB.enabled = false\n", "B.enabled")
        self.check_flagged(preload_probe + "\nconst Knobs := Probe.Knobs", "\tKnobs.cap = 1\n", "Knobs.cap")
        self.check_flagged(preload_probe, "\tProbe.Knobs.cap = 1\n", "Probe.Knobs.cap")
        self.check_flagged(preload_probe, "\tProbe.Knobs.Blood.enabled = false\n", "Probe.Knobs.Blood.enabled")

    def test_a_const_a_test_inherits_is_followed(self):
        with TempTree() as root:
            self.tree(root)
            write(root, "tests/general/b_test.gd",
                  script("\tKnobs.cap = 9\n", 'extends "res://tests/_general/probe.gd"'))
            self.assertEqual(found_lines(root), [("tests/general/b_test.gd", 5)])

    def test_a_local_alias_is_followed_while_it_is_in_scope(self):
        for declared in ("\tvar holder: Object = BloodConfig\n", "\tvar holder := BloodConfig\n",
                         '\tvar holder = load("res://scenes/physics/blood/blood_config.gd")\n',
                         "\tconst holder = BloodConfig\n"):
            with self.subTest(declared=declared), TempTree() as root:
                self.tree(root)
                write(root, "tests/general/a_test.gd", script(declared + "\tholder.enabled = false\n"))
                self.assertEqual(found_lines(root), [("tests/general/a_test.gd", 6)])

    def test_a_name_out_of_scope_or_shadowed_passes(self):
        body = ("\tif true:\n"
                "\t\tvar holder := BloodConfig\n"
                "\t\tholder.reset()\n"
                "\tholder.enabled = false\n"
                "\tvar BloodConfig := t.world\n"
                "\tBloodConfig.enabled = false\n"
                "\n\n"
                "func other(holder: Node) -> void:\n"
                "\tholder.enabled = false\n"
                "\tBloodConfig.reset()\n")
        with TempTree() as root:
            self.tree(root)
            write(root, "tests/general/a_test.gd", script(body))
            self.assertEqual(found_lines(root), [])

    def test_what_is_no_static_passes(self):
        head = ('const Probe := preload("res://tests/_general/probe.gd")\n'
                'const Knobs := preload("res://scenes/general/knobs.gd")\n'
                'const Look := preload("res://scenes/general/look.tscn")')
        body = ("\tvar made := Knobs.new()\n"
                "\tmade.cap = 1\n"
                "\tProbe.new().size = 2\n"
                "\tKnobs.cap_of(t)[0] = 1\n"
                "\tvar cap := Knobs.cap\n"
                "\tcap += 1\n")
        with TempTree() as root:
            self.tree(root)
            write(root, "tests/general/a_test.gd", script(body, "extends GameTest\n" + head))
            self.assertEqual(found_lines(root), [])


class AutoloadAndEngineTests(unittest.TestCase):
    def check_found(self, body: str, receiver: str, line: int = 5):
        with TempTree() as root:
            tree(root)
            write(root, "tests/general/a_test.gd", script(body))
            self.assertEqual(found_lines(root), [("tests/general/a_test.gd", line)])
            self.assertIn(receiver, the_rule().check(root, None)[0].message)

    def test_a_write_to_an_autoloads_property_is_found(self):
        self.check_found("\tDespawner.max_scene_objects = 7\n", "Despawner.max_scene_objects")
        self.check_found("\tEventBus.process_mode += 1\n", "EventBus.process_mode")
        self.check_found("\tDespawner.caps[0] = 7\n", "Despawner.caps")
        self.check_found("\tvar service: Node = Despawner\n\tservice.max_scene_objects = 7\n",
                         "service.max_scene_objects", 6)

    def test_a_write_to_the_engines_time_scale_is_found(self):
        self.check_found("\tEngine.time_scale = 0.5\n", "Engine.time_scale")
        self.check_found("\tEngine.time_scale *= 2.0\n", "Engine.time_scale")

    def test_other_engine_properties_calls_and_nodes_named_alike_pass(self):
        body = ("\tEngine.max_fps = 30\n"
                "\tvar scale := Engine.time_scale\n"
                "\tt.check(Engine.time_scale == 1.0, \"x\")\n"
                "\tEventBus.get_child(0).process_mode = 1\n"
                "\t$Despawner.max_scene_objects = 7\n"
                "\t%Despawner.max_scene_objects = 7\n"
                "\tt.world.Despawner.max_scene_objects = 7\n"
                "\tvar Despawner := t.world\n"
                "\tDespawner.max_scene_objects = 7\n")
        with TempTree() as root:
            tree(root)
            write(root, "tests/general/a_test.gd", script(body))
            self.assertEqual(found_lines(root), [])


class SetSpellingTests(unittest.TestCase):
    HEAD = 'extends GameTest\nconst Knobs := preload("res://scenes/general/knobs.gd")'

    def tree(self, root):
        tree(root, **{"scenes/general/knobs.gd": KNOBS})

    def test_set_on_a_static_an_autoload_or_the_engine_is_found(self):
        for body, receiver in (
            ('\tBloodConfig.set("enabled", false)\n', "BloodConfig.enabled"),
            ('\tBloodConfig.set(&"enabled", false)\n', "BloodConfig.enabled"),
            ('\tKnobs.set("cap", 1)\n', "Knobs.cap"),
            ('\tKnobs.Blood.set_deferred("enabled", false)\n', "Knobs.Blood.enabled"),
            ('\tKnobs.set_indexed(^"cap:x", 1)\n', "Knobs.cap"),
            ('\tt.check(true, "x"); Despawner.set("max_scene_objects", 7)\n', "Despawner.max_scene_objects"),
            ('\tEngine.set("time_scale", 2.0)\n', "Engine.time_scale"),
            ('\tBloodConfig.set(\n\t\t"enabled", false\n\t)\n', "BloodConfig.enabled"),
            ('\tvar holder: Object = Knobs\n\tholder.set("cap", 1)\n', "holder.cap"),
            # a name worked out at run time can only be one of the statics
            ('\tfor name in ["cap"]:\n\t\tKnobs.set(name, 1)\n', "Knobs"),
            ('\tfor name in ["x"]:\n\t\tDespawner.set(name, 1)\n', "Despawner"),
        ):
            with self.subTest(body=body), TempTree() as root:
                self.tree(root)
                write(root, "tests/general/a_test.gd", script(body, self.HEAD))
                found = the_rule().check(root, None)
                line = 7 if body.startswith(("\tvar", "\tfor")) else 6
                self.assertEqual([f.line for f in found], [line])
                self.assertIn(receiver, found[0].message)

    def test_set_on_anything_else_passes(self):
        body = ('\tt.world.set("enabled", false)\n'
                '\tvar made := Knobs.new()\n'
                '\tmade.set("cap", 1)\n'
                '\tKnobs.set("source_code", "")\n'
                '\tKnobs.Blood.drops.set(0, 2)\n'
                '\tEventBus.get_child(0).set("process_mode", 1)\n'
                '\tEngine.set("max_fps", 30)\n'
                '\t$Despawner.set("x", 1)\n'
                '\tt.check(true, "BloodConfig.set(\\"enabled\\", false)")  # Engine.set("time_scale", 1)\n'
                '\tStaticLedger.override(Knobs, &"cap", 1)\n')
        with TempTree() as root:
            self.tree(root)
            write(root, "tests/general/a_test.gd", script(body, self.HEAD))
            self.assertEqual(found_lines(root), [])


SETTINGS = "class_name Settings\n\nstatic var debug := true\nstatic var path := \"\"\nstatic var setup := {}\n"
SANDBOX = "tests/_harness/settings_sandbox_a_test.gd"
DEFAULT = "tests/_harness/settings_default_test.gd"
PLAIN_DIRT = ('\tSettings.setup = { "side": "defenders" }\n'
              "\tSettings.debug = true\n"
              "\tSettings.debug = false\n"
              '\tSettings.path = "user://settings_harness_leak.json"\n')


class AllowTests(unittest.TestCase):
    def test_the_harness_tests_plain_writes_are_allowed_with_their_reasons(self):
        with TempTree() as root:
            tree(root, **{"scenes/general/settings.gd": SETTINGS})
            write(root, SANDBOX, script(PLAIN_DIRT))
            write(root, DEFAULT, script("\tSettings.debug = false\n"))
            ran = run_runner(root, f"--rule={NAME}")
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertEqual(ran.stdout.count("(allowed:"), 5, ran.stdout)

    def test_another_write_in_an_allowed_file_or_the_same_one_elsewhere_fails(self):
        for rel, body in ((SANDBOX, "\tSettings.setup = {}\n"), (DEFAULT, "\tSettings.debug = true\n"),
                          ("tests/general/a_test.gd", "\tSettings.debug = false\n")):
            with self.subTest(rel=rel), TempTree() as root:
                tree(root, **{"scenes/general/settings.gd": SETTINGS})
                write(root, rel, script(body))
                ran = run_runner(root, f"--rule={NAME}")
                self.assertEqual(ran.returncode, 1, ran.stdout + ran.stderr)
                self.assertIn(f"{rel}:5", ran.stdout)

    def test_the_real_tree_passes(self):
        ran = run_runner(ROOT, f"--rule={NAME}")
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertEqual(ran.stdout.count("(allowed:"), 5, "the harness tests' plain writes and no other\n" + ran.stdout)


if __name__ == "__main__":
    unittest.main()
