class_name StaticLedger
extends RefCounted
## General domain (interface 11): one list of what a test changed, undone in one loop. Two verbs:
## `override` sets a property of any object (a script's static, an autoload's property, `Engine`)
## and `on_restore` registers a reset, which a domain does where it makes the state a test must not
## leave behind. It records only while armed (Testing arms it), so a match grows no list: disarmed,
## `override` just sets the value and `on_restore` does nothing.

## What `restore` undoes, oldest first.
static var _entries: Array[Callable] = []
## The resets in the list, as a set: each is listed once.
static var _resets: Dictionary = {}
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


## Set `target`'s property `prop` to `value`, keeping the old value for `restore`. A name `target`
## has no property by is an error, never a silent no-op: a renamed or moved tunable must not leave a
## test passing on the default.
static func override(target: Object, prop: StringName, value: Variant) -> void:
	if not prop in target:
		var what: String = (
			(target as Script).resource_path.get_file() if target is Script else target.get_class()
		)
		push_error("StaticLedger: %s has no property '%s'" % [what, prop])
		return
	if _armed:
		_append(_put_back.bind(target, prop, target.get(prop)))
	target.set(prop, value)


## Run `reset` at the next `restore`, once however often it is registered. Name a method (a lambda
## is another callable each time it is written).
static func on_restore(reset: Callable) -> void:
	if not _armed:
		return
	_lock.lock()
	if not _resets.has(reset):
		_resets[reset] = true
		_entries.append(reset)
	_lock.unlock()


## A place in the list, for `restore` to undo only what comes after it (a world beside another).
static func mark() -> int:
	_lock.lock()
	var at := _entries.size()
	_lock.unlock()
	return at


## Undo what was listed from `since` on (everything, unless given), newest first, overrides and
## resets as one list, and drop it from the list.
static func restore(since := 0) -> void:
	_lock.lock()
	var from := mini(since, _entries.size())
	var undone := _entries.slice(from)
	_entries.resize(from)
	for entry in undone:
		_resets.erase(entry)
	_lock.unlock()
	for i in range(undone.size() - 1, -1, -1):
		undone[i].call()


## Add `entry` to the list.
static func _append(entry: Callable) -> void:
	_lock.lock()
	_entries.append(entry)
	_lock.unlock()


## Undo one `override` (a target freed meanwhile has nothing to put back).
static func _put_back(target: Variant, prop: StringName, value: Variant) -> void:
	if is_instance_valid(target):
		(target as Object).set(prop, value)
