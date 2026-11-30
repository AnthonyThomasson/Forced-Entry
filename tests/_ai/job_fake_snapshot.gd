extends Snapshot
## Test helper: the built snapshot of the decision job's fakes (`job_build_fakes.gd`), whose steps
## are scripted: it hands out `perception.groups`, `.search` and `.grenades` once each (or none) as
## its group, throw search and grenade steps, and counts its rereads on the perception.

var _perception: RefCounted


## `parts` as `Snapshot` takes them, over the fake perception that scripts the steps.
func _init(parts: Dictionary, perception: RefCounted) -> void:
	super(parts)
	_perception = perception


func group_steps() -> RefCounted:
	var groups: RefCounted = _perception.groups
	_perception.groups = null
	return groups


func throw_search(_block: int) -> RefCounted:
	var search: RefCounted = _perception.search
	_perception.search = null
	return search


func grenade_steps() -> RefCounted:
	var grenades: RefCounted = _perception.grenades
	_perception.grenades = null
	return grenades


func reread(_callouts: Array) -> void:
	_perception.rereads += 1
