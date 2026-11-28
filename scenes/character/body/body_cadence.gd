extends RefCounted
## Character BODY CADENCE (the anatomy's `cadence`): on which physics frames a body's limbs are
## worked out. Every frame, for every character but a coarse one (in the group `GROUP`, interface
## 7: a civilian), whose pose is stepped every `CharacterCadenceConfig.pose_every` frames and whose
## hands and legs are swept every `sweep_every` (0, never), counted from its spawn order
## (`WorldRng`) so such bodies take turns. A step that is skipped is owed: the next one covers the
## time of all of them. Only the limbs wait: the walk, the aim, shots and hits run every frame.

## The group of a coarse body, authored on its scene.
const GROUP := &"coarse_body"

## Whether the pose is stepped this frame, and the seconds such a step covers.
var posed := true
var pose_delta := 0.0
## Whether the hands and legs are swept this frame, and the seconds since they last were.
var swept := true
var sweep_delta := 0.0
## Frames stepped, counted from the body's spawn order (-1 before the first).
var _frame := -1


## One physics frame of `delta` for `character`: what is due on it. The first frame is posed.
func step(character: Node, delta: float) -> void:
	pose_delta = delta if posed else pose_delta + delta
	sweep_delta = delta if swept else sweep_delta + delta
	var first := _frame < 0
	if first:
		_frame = WorldRng.order_of(character.get_instance_id())
	_frame += 1
	var coarse := character.is_in_group(GROUP)
	posed = first or not coarse or _frame % CharacterCadenceConfig.pose_every == 0
	var every := CharacterCadenceConfig.sweep_every
	swept = not coarse or (every > 0 and (first or _frame % every == 0))


## A frame of `delta` with everything due, whoever the body is (one held in an interaction or a
## ride).
func whole(delta: float) -> void:
	posed = true
	swept = true
	pose_delta = delta
	sweep_delta = delta
