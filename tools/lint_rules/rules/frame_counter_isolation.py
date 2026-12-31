"""The game never loads or names the instruction counter (tools/frame_counter/, the native shim the Mac perf guards
read; docs/adr/0001). It is a dev tool outside the game: only its one reader in the tests' perf helpers knows it, so
deleting it breaks that reader and nothing of the game.

Scanned: scenes/, tests/, addons/ and project.godot. A breach is the text `tools/frame_counter`, `fe_frame_counter`
(the library with or without `lib`, the extension file and its entry symbol), `FeFrameCounter` (the class) or
`FE_FRAME_COUNTER` on any line (a comment counts), or a file of the shim's: `fe_frame_counter*`, `libfe_frame_counter*`,
`frame_counter.gdextension`, a path `tools/frame_counter*`. A name counts where no letter or digit runs into its start:
`strafe_frame_counter` and `SAFE_FRAME_COUNTER` are other words. The game (all but tests/) may not name the reader,
`instruction_counter.gd`, either; the tests preload it.
"""
import re

from tools.lint_rules.walk import Finding, files, lines_matching, names_matching

NAME = "frame_counter_isolation"
DESCRIPTION = "scenes/, addons/, project.godot and tests/ never name the instruction counter (tools/frame_counter/)"

PLACES = ["scenes", "tests", "addons", "project.godot"]
TEXTS = ("tools/frame_counter", "fe_frame_counter", "FeFrameCounter", "FE_FRAME_COUNTER")
SHIM = re.compile(r"(?<![A-Za-z0-9])(?:lib)?(" + "|".join(re.escape(t) for t in TEXTS) + ")")
# `cpu_instruction_counter.gd` would be another file: an underscore runs into a file name too.
READER = re.compile(r"(?<![A-Za-z0-9_])instruction_counter\.gd")
NAMES = ("fe_frame_counter*", "libfe_frame_counter*", "*[!A-Za-z0-9]fe_frame_counter*", "frame_counter.gdextension")
TOOL_PATH = re.compile(r"(?:^|/)tools/frame_counter[^/]*")
ALLOW = [{"path": "tests/_perf/instruction_counter.gd",
          "reason": "the one reader: it loads the counter at run time, from the path the test wrapper hands it"}]


def check(root, paths):
    found = []
    reserved_paths = set()
    for path in files(root, PLACES, paths):
        for line, text in lines_matching(root, path, SHIM.pattern):
            named = ", ".join(sorted(set(SHIM.findall(text))))
            found.append(Finding(path, line, f"names the instruction counter ({named}); the game must not know it"))
        if not path.startswith("tests/"):
            found += [Finding(path, line, "names the instruction counter's reader (instruction_counter.gd), a test helper")
                      for line, _text in lines_matching(root, path, READER.pattern)]
        reserved_paths.update(names_matching(path, NAMES))
        tool = TOOL_PATH.search(path)
        if tool:
            reserved_paths.add(path[:tool.end()])
    for path in sorted(reserved_paths):
        found.append(Finding(path, 0, "a file of the instruction counter's: it lives in tools/frame_counter/ alone"))
    return found
