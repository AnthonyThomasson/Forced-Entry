extends RefCounted
## Testing domain: the declared defaults of every `Settings` static, found by reflection, so the
## test world can put each one back before every test (`TestWorld`) without a list of field names.
## A new `Settings` field is reset with no edit here.
##
## The engine reads no static var's default (`get_property_default_value` is empty for one), so the
## defaults come from a second compile of settings.gd's own source, which starts every static at its
## initializer and leaves the real `Settings` alone. So an initializer in settings.gd must be a
## literal or built from constants: one that names `Settings.` itself would read the real class's
## live values, not a default.

## name -> declared default, read once.
static var _defaults: Dictionary = {}


## Every static var of `Settings` by name, each at the value its declaration gives, as a fresh copy
## (a test that edits a dict in place edits its own, never the cached default). Empty with an error
## when settings.gd does not compile a second time.
static func defaults() -> Dictionary:
	if _defaults.is_empty():
		_defaults = _declared()
	return _defaults.duplicate(true)


## Compile settings.gd again, without the `class_name` the real one holds, and read each static var
## `Settings` lists off it.
static func _declared() -> Dictionary:
	var settings: Script = Settings
	var fresh := GDScript.new()
	fresh.source_code = settings.source_code.replace("class_name Settings", "")
	if fresh.reload() != OK:
		push_error("SettingsSandbox: settings.gd does not compile a second time")
		return {}
	var out := {}
	for info in settings.get_property_list():
		if info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[info["name"]] = fresh.get(info["name"])
	return out
