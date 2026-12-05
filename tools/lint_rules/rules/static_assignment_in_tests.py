"""A test changes a script static, an autoload's property or `Engine.time_scale` through `StaticLedger.override`
(interface 11 of the architecture skill), which puts it back after the test. A direct write stays: the next test of
the process starts on it.

What it flags, under tests/:
- an assignment (`=`, `+=`, `-=` and the rest, a subscript or sub-property of one too) whose target is, or goes
  through, a static var, inherited ones too, reached through a `class_name`, a const preload or a `preload()` /
  `load()` of a literal path written in place;
- the same on a static of the script's own (declared in it or in one it extends) named bare or through `self`;
- the same on a property of an autoload (project.godot's [autoload]) and on `Engine.time_scale`;
- `.set("prop", v)` on any of these, `set_deferred` and `set_indexed` too, a name worked out at run time as well
  (but not on `self`), and `Engine.set_time_scale(v)`.
It follows the aliases a scan can resolve: a const of a class, of a preload or of another script's const, and a `var`
or `const` holding one of these (or an autoload), while it is in scope; a declaration wrapped over lines is read whole.

What it does not see:
- a holder a scan cannot tell: one out of a list or a loop, a load of a path that is no literal, a node fetched by its
  path, a parameter, a name given another value after its declaration;
- a change by a call: `append`, `erase`, `clear` and the like on a static container, or a method that writes inside
  (`Settings.set_debug`), a bare `set("prop", v)` and `call("set", ...)`;
- a static of an inner class, and a write whose dotted target is split over lines.
Reads, writes to instance properties, a parameter or local that shadows a static, a static's own setter, ledger calls
and the game under scenes/ pass.
"""
import posixpath
import re

from tools.lint_rules.walk import Finding, gdscript_lines, godot_scripts

NAME = "static_assignment_in_tests"
DESCRIPTION = "under tests/ a static, an autoload prop or Engine.time_scale changes by StaticLedger.override"

SANDBOX_DIRT = ("deliberate plain dirt: written through the ledger, settings_sandbox_b_test would pass though the "
                "sandbox skipped the field")
PROBE_STATE = ("the write under test: the probe dirties itself as a domain makes state, and only the reset it registers "
               "with the ledger may put it back")
ALLOW = [{"path": "tests/_harness/settings_sandbox_a_test.gd", "line": line, "reason": SANDBOX_DIRT} for line in (
    'Settings.setup = { "side": "defenders" }',
    "Settings.debug = true",
    "Settings.debug = false",
    'Settings.path = "user://settings_harness_leak.json"',
)] + [{"path": "tests/_harness/settings_default_test.gd", "line": "Settings.debug = false",
       "reason": "proves the runner puts back a plain write (settings_default_b_test reads it)"}
] + [{"path": "tests/_general/static_ledger_probe.gd", "line": line, "reason": PROBE_STATE} for line in (
    "dirty = true",
    "resets = 0",
    "dirty = false",
    "resets += 1",
)]

SCRIPT_DIRS = ["scenes", "tests", "sandboxes", "addons"]

IDENT = r"[A-Za-z_]\w*"
LOADED = r"(?:pre)?load\([^()]*\)"  # a load in place, as a chain's first name
ANNOTATIONS = r"(?:@\w+(?:\([^)]*\))?[ \t]*)*"
CLASS_NAME = re.compile(rf"^{ANNOTATIONS}class_name[ \t]+({IDENT})", re.M)
EXTENDS = re.compile(rf"^(?:class_name[ \t]+{IDENT}[ \t]+)?extends[ \t]+(\"[^\"]+\"|{IDENT})")
CONST = re.compile(rf"^{ANNOTATIONS}const[ \t]+({IDENT})(.*)")
# A name a line declares (a `var`, a `const`, a loop's), at any depth, and what follows it.
DECLARED = re.compile(rf"^[ \t]*{ANNOTATIONS}(?:static[ \t]+)?(?:var|const|for)[ \t]+({IDENT})(.*)")
VALUE = re.compile(r"[ \t]*(?::[ \t]*[\w.]*)?[ \t]*=[ \t]*(.*?)[ \t]*$")
LOAD = re.compile(r"(?:pre)?load\(\s*[\"']([^\"']+\.gd)[\"']\s*,?\s*\)")
CHAIN = re.compile(rf"{IDENT}(?:\.{IDENT})*")
STATIC_VAR = re.compile(rf"^{ANNOTATIONS}static[ \t]+var[ \t]+({IDENT})")
TYPE = re.compile(rf"^(?:enum|class)[ \t]+({IDENT})")

# Where a statement can start: a line's indentation, or after `;` or the `:` of a one-line block.
STARTS = re.compile(r"(?:^|[;:])[ \t]*(?=[A-Za-z_])", re.M)
HEAD = re.compile(rf"{LOADED}|{IDENT}")
MEMBER = re.compile(rf"\.({IDENT})")
ASSIGN = re.compile(r"[ \t]*(?:\*\*|<<|>>|[-+*/%&|^])?=(?!=)")
# A `set` call on a chain of names, and its first argument when that is a literal name.
SET = re.compile(rf"(?<![\w.$%@/])((?:{LOADED}|{IDENT})(?:\.{IDENT})*)\.(set|set_deferred|set_indexed|set_time_scale)[ \t]*\(")
# The `(` opening the parameters of a function or a lambda, and a parameter's name.
FUNC = re.compile(rf"\bfunc\b[ \t]*(?:{IDENT})?[ \t]*\(")
PARAMETER = re.compile(rf"\s*({IDENT})")
LITERAL = re.compile(r"\s*[&^]?([\"'])([^\"'\n]*)\1\s*[,)]")
AUTOLOADS = re.compile(r"^\[autoload\]\n(.*?)(?=^\[|\Z)", re.M | re.S)
AUTOLOAD_LINE = re.compile(rf'^({IDENT})="\*?(?:res://)?([^"]*)"', re.M)

# What a name stands for is a (kind, key) pair: a script and its path, an autoload and its name, or the engine.
SCRIPT, AUTOLOAD, ENGINE = "script", "autoload", ("engine", "Engine")


def script_at(path):
    return (SCRIPT, path) if path else None


class Script:
    """What the rule reads off the script at `path`, from its `lines`: its static vars, its consts' values, the enums
    and inner classes it declares and what it extends."""

    def __init__(self, path, lines):
        self.path = path
        self.statics, self.consts, self.types, self.extends = set(), {}, set(), None
        for at, line in enumerate(lines):
            if not line.starts:
                continue
            if found := STATIC_VAR.match(line.bare):
                self.statics.add(found[1])
            elif CONST.match(line.code):
                found = CONST.match(statement(lines, at))
                self.consts[found[1]] = value_of(found[2])
            elif found := TYPE.match(line.bare):
                self.types.add(found[1])
            elif found := EXTENDS.match(line.code):
                self.extends = found[1]


def statement(lines, at, field="code"):
    """The `field` (`code` or `bare`) of the statement that starts on `lines[at]`, on one line: what an open bracket or
    a trailing `\\` carries on is joined to it."""
    joined, depth = "", 0
    for line in lines[at:]:
        continued = line.bare.rstrip().endswith("\\")
        part = getattr(line, field).rstrip()
        part = part[:-1].rstrip() if continued else part
        if joined:
            part = part.lstrip()
            joined += part if part.startswith(".") else " " + part
        else:
            joined = part
        depth += sum(line.bare.count(c) for c in "([{") - sum(line.bare.count(c) for c in ")]}")
        if depth <= 0 and not continued:
            break
    return joined


def value_of(rest):
    """The value a declaration gives its name, from the text `rest` after the name ("" for none)."""
    found = VALUE.match(rest)
    return found[1] if found else ""


class Project:
    """The scripts and autoloads of the tree at `root`, read as they are asked for. A name resolves to what it stands
    for, or to None when a scan cannot tell."""

    def __init__(self, root):
        self.root = root
        self.parsed, self.read = {}, {}
        self.classes = {}
        self.autoloads = autoloads_of(root)
        for path in godot_scripts(root, SCRIPT_DIRS):
            text = (root / path).read_text(encoding="utf-8", errors="ignore")
            if found := CLASS_NAME.search(text):
                self.classes[found[1]] = path

    def lines(self, path):
        if path not in self.parsed:
            self.parsed[path] = gdscript_lines(self.root, path)
        return self.parsed[path]

    def script(self, path):
        if path not in self.read:
            self.read[path] = Script(path, self.lines(path))
        return self.read[path]

    def loaded(self, written_path, beside):
        """The script a load of `written_path` in the script at `beside` names, else None."""
        if written_path.startswith("res://"):
            path = written_path.removeprefix("res://")
        else:
            path = posixpath.normpath(posixpath.join(posixpath.dirname(beside), written_path))
        return path if (self.root / path).is_file() else None

    def lineage(self, path):
        """The script at `path` and every script it extends, nearest first."""
        seen = set()
        while path and path not in seen:
            seen.add(path)
            script = self.script(path)
            yield script
            base = script.extends or ""
            path = self.loaded(base[1:-1], path) if base.startswith('"') else self.classes.get(base)

    def writes(self, ref, prop):
        """Whether writing `prop` of `ref` is a write the ledger should make."""
        kind, key = ref
        if kind == SCRIPT:
            return any(prop in script.statics for script in self.lineage(key))
        if kind == AUTOLOAD:
            # its consts, enums and classes are no properties: what names one is a type annotation
            path = self.autoloads[key]
            return not any(prop in script.consts or prop in script.types
                           for script in (self.lineage(path) if path else ()))
        return prop == "time_scale"

    def member(self, ref, name, seen=()):
        """What `ref.name` stands for: the const `name` of a script (or of one it extends), else None."""
        if not ref or ref[0] != SCRIPT:
            return None
        for script in self.lineage(ref[1]):
            if name in script.consts:
                if (script.path, name) in seen:
                    return None
                seen = (*seen, (script.path, name))
                return self.resolve(script.consts[name], script.path, lambda n: self.named(script.path, n, seen))
        return None

    def named(self, path, name, seen=()):
        """What `name` means in the script at `path`: it for `self`, a const of it, else a `class_name`, an autoload or
        `Engine`."""
        if name == "self":
            return (SCRIPT, path)
        if any(name in script.consts for script in self.lineage(path)):
            return self.member((SCRIPT, path), name, seen)
        if name in self.classes:
            return (SCRIPT, self.classes[name])
        if name in self.autoloads:
            return (AUTOLOAD, name)
        return ENGINE if name == "Engine" else None

    def resolve(self, value, beside, lookup):
        """What the expression `value`, in the script at `beside`, stands for; `lookup` resolves its first name."""
        if found := LOAD.fullmatch(value):
            return script_at(self.loaded(found[1], beside))
        if not CHAIN.fullmatch(value):
            return None
        first, *rest = value.split(".")
        ref = lookup(first)
        for name in rest:
            ref = self.member(ref, name)
        return ref


def autoloads_of(root):
    """The autoloads project.godot declares under [autoload]: {name: its script's path, or None for a scene}."""
    settings = root / "project.godot"
    text = settings.read_text(encoding="utf-8", errors="ignore") if settings.is_file() else ""
    section = AUTOLOADS.search(text)
    return {name: path if path.endswith(".gd") and (root / path).is_file() else None
            for name, path in AUTOLOAD_LINE.findall(section[1])} if section else {}


class Scope:
    """The names the lines of the script at `path` declare, as far as they are in scope where the scan stands."""

    def __init__(self, project, path):
        self.project, self.path = project, path
        # (indentation, name, what it stands for or None, whether it hides a static of that name), innermost last
        self.declared = []

    def at(self, line):
        """Move to `line`: a statement drops the names declared deeper than it is indented."""
        if line.starts and line.bare.strip():
            indent = indentation(line.bare)
            while self.declared and self.declared[-1][0] > indent:
                self.declared.pop()

    def parameters(self, lines, at):
        """Take up the parameters of the functions and lambdas that open on `lines[at]`: they are in scope from it, as
        far as the lines are indented deeper."""
        if not FUNC.search(lines[at].bare):
            return
        joined = statement(lines, at, "bare")
        for found in FUNC.finditer(joined, 0, len(lines[at].bare)):
            for part in parts(joined, found.end() - 1):
                if name := PARAMETER.match(part):
                    self.declared.append((indentation(lines[at].bare) + 1, name[1], None, True))

    def declare(self, lines, at):
        """Take up the name `lines[at]` declares, if it does."""
        line = lines[at]
        if not DECLARED.match(line.code):
            return
        found = DECLARED.match(statement(lines, at))
        ref = self.project.resolve(value_of(found[2]), self.path, self.lookup)
        if STATIC_VAR.match(line.bare):
            # the script's static itself, hidden only in the block under it: its own setter writes it
            self.declared += [(0, found[1], ref, False), (1, found[1], ref, True)]
        else:
            self.declared.append((indentation(line.bare), found[1], ref, True))

    def lookup(self, name):
        """What `name` (or a load in place) means here, else None."""
        if "(" in name:
            return self.project.resolve(name, self.path, self.lookup)
        for _indent, declared, ref, _hides in reversed(self.declared):
            if declared == name:
                return ref
        return self.project.named(self.path, name)

    def own_static(self, name):
        """The script declaring the static that the bare `name` is here, the script's own or inherited, else None."""
        if any(hides and declared == name for _indent, declared, _ref, hides in self.declared):
            return None
        return next((script.path for script in self.project.lineage(self.path) if name in script.statics), None)


def indentation(text):
    return len(text) - len(text.lstrip())


def chain_at(text, code, at):
    """The target chain starting at `at` of the bare `text` (`code` the same with its strings): its names (None for a
    subscript) and where it ends."""
    head = HEAD.match(text, at)
    names, at = [code[at:head.end()]], head.end()
    while True:
        if member := MEMBER.match(text, at):
            names.append(member[1])
            at = member.end()
        elif text.startswith("[", at) and (end := closing(text, at)):
            names.append(None)
            at = end
        else:
            return names, at


def closing(text, at):
    """The offset past the `]` closing the `[` at `at`, or None."""
    depth = 0
    for i in range(at, len(text)):
        if text[i] == "[":
            depth += 1
        elif text[i] == "]":
            depth -= 1
            if depth == 0:
                return i + 1
    return None


def parts(text, at):
    """What the commas split the brackets opening at `at` of the bare `text` into."""
    found, depth, start = [], 0, at + 1
    for i in range(at, len(text)):
        if text[i] in "([{":
            depth += 1
        elif text[i] in ")]}":
            depth -= 1
            if depth == 0:
                return [*found, text[start:i]]
        elif text[i] == "," and depth == 1:
            found.append(text[start:i])
            start = i + 1
    return found


def assigned(scope, names):
    """What an assignment to the chain `names` writes, as (receiver, property), else None."""
    ref = scope.lookup(names[0])
    if not ref and (declaring := scope.own_static(names[0])):
        return f'load("res://{declaring}")', names[0]
    for i, name in enumerate(names[1:], start=1):
        if not ref or not name:
            return None
        if scope.project.writes(ref, name):
            return ".".join(names[:i]), name
        ref = scope.project.member(ref, name)
    return None


def set_call(scope, receiver, method, argument):
    """What a call of the setter `method` on `receiver` writes, `argument` the literal name it gives or None:
    (receiver, property or None for a name worked out at run time), else None."""
    head = HEAD.match(receiver)[0]
    ref = scope.lookup(head)
    for name in receiver[len(head):].split(".")[1:]:
        ref = scope.project.member(ref, name)
    if method == "set_time_scale":
        return (receiver, "time_scale") if ref == ENGINE else None
    if not ref or argument is None and receiver == "self":  # an instance property, as likely as not
        return None
    if argument is None:
        return receiver, None
    prop = argument.split(":")[0]
    return (receiver, prop) if scope.project.writes(ref, prop) else None


def message(receiver, prop):
    what = f"{receiver}.{prop}" if prop else f"{receiver}, by a name worked out at run time"
    name = f"&\"{prop}\"" if prop else "name"
    return (f"a direct write to {what}: use StaticLedger.override({receiver}, {name}, value), "
            "which puts it back after the test")


def writes_of(project, path):
    """(line number, (receiver, property)) for every direct write of the script at `path`."""
    lines = project.lines(path)
    bare = "\n".join(line.bare for line in lines)
    code = "\n".join(line.code for line in lines)  # as long as `bare`, line for line, with the strings
    scope, offset = Scope(project, path), 0
    for at, line in enumerate(lines):
        scope.at(line)
        scope.parameters(lines, at)
        for start in STARTS.finditer(line.bare):
            names, end = chain_at(bare, code, offset + start.end())
            if ASSIGN.match(bare, end) and (target := assigned(scope, names)):
                yield line.number, target
        for call in SET.finditer(line.bare):
            literal = LITERAL.match(code, offset + call.end())
            receiver = code[offset + call.start(1):offset + call.end(1)]
            if target := set_call(scope, receiver, call[2], literal[2] if literal else None):
                yield line.number, target
        scope.declare(lines, at)
        offset += len(line.bare) + 1


def check(root, paths):
    scripts = godot_scripts(root, ["tests"], paths)
    if not scripts:
        return []
    project = Project(root)
    return [Finding(path, number, message(*target)) for path in scripts
            for number, target in writes_of(project, path)]
