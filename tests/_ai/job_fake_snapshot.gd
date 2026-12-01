extends Snapshot
## Test helper: the built snapshot of the decision job's fakes (`job_build_fakes.gd`), whose steps
## are scripted: it hands out `perception.prepared` once (or none) as its prepare steps and
## `perception.stalled` for a stall, notes what it was asked and counts its rereads on the
## perception.

var _perception: RefCounted


## `parts` as `Snapshot` takes them, over the fake perception that scripts the steps.
func _init(parts: Dictionary, perception: RefCounted) -> void:
	super(parts)
	_perception = perception


func prepare(root: bool) -> RefCounted:
	_perception.roots.append(root)
	var prepared: RefCounted = _perception.prepared
	_perception.prepared = null
	return prepared


func steps_for(need: Dictionary) -> RefCounted:
	_perception.needs.append(need)
	return _perception.stalled


func reread(_callouts: Array) -> void:
	_perception.rereads += 1
