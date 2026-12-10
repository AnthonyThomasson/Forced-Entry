class_name StaticLedger
extends RefCounted
## General domain (interface 11): one list of what a test changed, undone in one loop. Two verbs:
## `override` sets a property of any object (a script's static, an autoload's property, `Engine`)
## and `on_restore` registers a reset, which a domain does where it makes the state a test must not
## leave behind. It records only while armed (Testing arms it), so a match grows no list: disarmed,
## `override` just sets the value and `on_restore` does nothing.

## The usages of the property-list entries that only head a section.
const HEADINGS := PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP

## What `restore` undoes, oldest first: a reset (a `Callable`), or an override's put-back
## (`[target, prop, old value]`).
static var _entries: Array = []
## The resets listed since the last `mark` or `restore`, as a set: each is listed once among them.
static var _listed: Dictionary = {}
## Whether the ledger records (`arm`).
static var _armed := false
## Guards the list: a bake's helper threads register too (`NavBands`).
static var _lock := Mutex.new()


## Record from now on.
static func arm() -> void:
	_armed = true


## Stop recording; what is listed stays until `restore`.
static func disarm() -> void:
	_armed = false


## Whether the ledger records.
static func is_armed() -> bool:
	return _armed


## Set `target`'s property `prop` to `value`, keeping the old value for `restore`. A name that is
## no property of `target` (a constant's or a method's included) is an error, and so is a value the
## property does not take (it still holds the old one: `Object.set` silently ignores an untyped
## `Array` given to a typed one), never a silent no-op: a renamed or retyped tunable must not leave
## a test passing on the default.
static func override(target: Object, prop: StringName, value: Variant) -> void:
	if not _has_property(target, prop):
		push_error("StaticLedger: %s has no property '%s'" % [_name_of(target), prop])
		return
	var was: Variant = target.get(prop)
	if _armed:
		_append([target, prop, was])
	target.set(prop, value)
	var now: Variant = target.get(prop)
	if _holds(now, was) and not _holds(now, value):
		push_error(
			"StaticLedger: %s did not take the value set for '%s': %s"
			% [_name_of(target), prop, value]
		)


## Run `reset` at the next `restore` that reaches it, once a `restore` however often it is
## registered. Name a method (a lambda is another callable each time it is written).
static func on_restore(reset: Callable) -> void:
	if not _armed:
		return
	_lock.lock()
	if not _listed.has(reset):
		_listed[reset] = true
		_entries.append(reset)
	_lock.unlock()


## A place in the list, for `put_back` (a temporary retune) or `restore` (a world beside another)
## to undo only what comes after it.
## What is registered from here is listed anew, though listed before it too.
static func mark() -> int:
	_lock.lock()
	_listed.clear()
	var at := _entries.size()
	_lock.unlock()
	return at


## Undo what was listed from `since` on (everything, unless given), newest first, overrides and
## resets as one list, and drop it from the list. A reset listed more than once there runs once,
## at its first listing's place.
static func restore(since := 0) -> void:
	_lock.lock()
	var from := mini(since, _entries.size())
	var taken := _entries.slice(from)
	_entries.resize(from)
	_listed.clear()
	_lock.unlock()
	var seen := {}
	var due: Array[Callable] = []
	for entry: Variant in taken:
		if not entry is Callable:
			due.append(_set_back.bindv(entry))
		elif not seen.has(entry):
			seen[entry] = true
			due.append(entry)
	for i in range(due.size() - 1, -1, -1):
		due[i].call()


## Undo the overrides listed from `since` (a `mark`) on, newest first, and drop them: the end of a
## temporary retune. No reset runs; those listed there stay for the `restore` that reaches them, so
## what a domain made meanwhile, or before the mark, lives on (a held `FadedTwins` unit is never
## held again). Ending a world built beside another is `restore(since)`.
static func put_back(since: int) -> void:
	_lock.lock()
	var from := mini(since, _entries.size())
	var taken := _entries.slice(from)
	_entries.resize(from)
	var undone: Array = []
	for entry: Variant in taken:
		if entry is Callable:
			_entries.append(entry)
		else:
			undone.append(entry)
	_lock.unlock()
	for i in range(undone.size() - 1, -1, -1):
		_set_back.callv(undone[i])


## Whether `prop` is a property of `target`: one the object lists (a script lists its static vars),
## or a static var of its script, which an instance does not list.
static func _has_property(target: Object, prop: StringName) -> bool:
	for info in target.get_property_list():
		if info["name"] == prop and not info["usage"] & HEADINGS:
			return true
	var script := target.get_script() as Script
	if script == null:
		return false
	for info in script.get_property_list():
		if info["name"] == prop and info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			return true
	return false


## Whether `held`, what a property holds, is `value` as its type has it: equal, or, across types,
## what `value` converts to with nothing lost (it converts back to itself). Values are compared only
## within a type or with null (`==` across types is an engine error).
static func _holds(held: Variant, value: Variant) -> bool:
	if typeof(held) == typeof(value):
		return held == value
	if typeof(held) == TYPE_NIL or typeof(value) == TYPE_NIL:
		return held == null and value == null
	var converted: Variant = type_convert(value, typeof(held))
	return converted == held and type_convert(converted, typeof(value)) == value


## What the errors call `target`: its script's path (its own, for a script), else
## its class.
static func _name_of(target: Object) -> String:
	var script := target as Script
	if script == null:
		script = target.get_script() as Script
	if script == null or script.resource_path.is_empty():
		return target.get_class()
	return script.resource_path


## Add `entry` to the list.
static func _append(entry: Variant) -> void:
	_lock.lock()
	_entries.append(entry)
	_lock.unlock()


## Undo one `override` (a target freed meanwhile has nothing to put back).
static func _set_back(target: Variant, prop: StringName, value: Variant) -> void:
	if is_instance_valid(target):
		(target as Object).set(prop, value)
