"""The game never loads or names the instruction counter (tools/frame_counter/, the native shim the Mac perf guards
read; docs/adr/0001). It is a dev tool outside the game: only its one reader in the tests' perf helpers knows it, so
deleting it breaks that reader and nothing of the game.

Scanned: scenes/, tests/, addons/ and project.godot. A breach is the text `tools/frame_counter`, `fe_frame_counter`
(the library, the extension file and its entry symbol), `FeFrameCounter` (the class) or `FE_FRAME_COUNTER` on any line
(a comment counts), or a file of the shim's: `*fe_frame_counter*`, `frame_counter.gdextension`, a path
`tools/frame_counter*`. The words "frame counter" otherwise are free.
"""
import re

from tools.lint_rules.walk import Finding, files, lines_matching, names_matching

NAME = "frame_counter_isolation"
DESCRIPTION = "scenes/, addons/, project.godot and tests/ never name the instruction counter (tools/frame_counter/)"

PLACES = ["scenes", "tests", "addons", "project.godot"]
TEXTS = ("tools/frame_counter", "fe_frame_counter", "FeFrameCounter", "FE_FRAME_COUNTER")
NAMES = ("*fe_frame_counter*", "frame_counter.gdextension")
TOOL_PATH = re.compile(r"(?:^|/)tools/frame_counter[^/]*")
ALLOW = [{"path": "tests/_perf/instruction_counter.gd",
          "reason": "the one reader: it loads the counter at run time, from the path the test wrapper hands it"}]


def check(root, paths):
    found = []
    reserved_paths = set()
    pattern = "|".join(re.escape(t) for t in TEXTS)
    for path in files(root, PLACES, paths):
        for line, text in lines_matching(root, path, pattern):
            named = ", ".join(t for t in TEXTS if t in text)
            found.append(Finding(path, line, f"names the instruction counter ({named}); the game must not know it"))
        reserved_paths.update(names_matching(path, NAMES))
        tool = TOOL_PATH.search(path)
        if tool:
            reserved_paths.add(path[:tool.end()])
    for path in sorted(reserved_paths):
        found.append(Finding(path, 0, "a file of the instruction counter's: it lives in tools/frame_counter/ alone"))
    return found
