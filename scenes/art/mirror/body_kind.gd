class_name BodyKind
extends RefCounted
## Art domain, what the 3D mirror is told of one kind of body (interface 27): a domain fills one in
## per kind of body it owns and adds it to the carrier's `MeshRegistry` beside the builder of its
## mesh; a follower's group may be given one too. The mirror reads a body through these alone. A
## `Callable` left invalid means "never" (no finer key, never rides, never dies).

## The key its meshes' builder is registered under (`MeshRegistry.builders`).
var key: StringName
## `(body: Node) -> bool`: whether `body` is of this kind. No two kinds claim one body.
var claims: Callable
## `(body: Node) -> StringName`: the finer builder key of one body (`&""`: none); a builder under it
## wins over `key`'s.
var finer_key := Callable()
## Its mesh holds the turn of the 2D body (a twin that never turns).
var turns := false
## The player's view shows a body of it only once it has been in the cone, then where it is, even
## outside it again.
var seen_first := false
## The wall fade thins its meshes when they stand in the way.
var fades := false
## A body of it can be moved (walked, driven, shoved, swung): its mesh's shown state is watched, and
## the wall fade looks for it where it is now.
var movable := true
## How far round its origin (px) a body of it that moves reaches, for the player's view; 0 or less:
## `MirrorVisionConfig.moving_reach`.
var reach := 0.0
## `(body: Node) -> bool`: whether `body` rides a vehicle, its mesh hidden while it does.
var rides := Callable()
## `(body: Node) -> Signal`: the signal `body` dies by.
var death_signal := Callable()


func _init(builder_key: StringName = &"", claim: Callable = Callable()) -> void:
	key = builder_key
	claims = claim


## The finer builder key of `body`, or `&""`.
func finer_of(body: Node) -> StringName:
	return finer_key.call(body) if finer_key.is_valid() else &""
