class_name MeshRegistry
extends RefCounted
## Art domain, what the 3D mirror knows of the other domains' bodies (interface 27): the kinds they
## add (`BodyKind`) and the builders of their meshes. Held by `MeshCarrier.registry`; each domain's
## meshes file registers into it, before `carry()`.

## The mesh hook: key (a kind's, or a finer one) -> `Callable(body: Node2D) -> Node3D`.
var builders: Dictionary = {}
## The kinds added.
var kinds: Array[BodyKind] = []


## Know `kind` from now on.
func add(kind: BodyKind) -> void:
	kinds.append(kind)


## The kind that claims `body`, or null for a body no domain claims.
func kind_of(body: Node) -> BodyKind:
	for kind: BodyKind in kinds:
		if kind.claims.call(body):
			return kind
	return null


## The builder of `body`: the one under its finer key, else its kind's; an invalid `Callable` for
## none.
func builder_for(body: Node) -> Callable:
	var kind := kind_of(body)
	return builder_of(kind, body) if kind != null else Callable()


## `builder_for` of a `body` already known to be of `kind`.
func builder_of(kind: BodyKind, body: Node) -> Callable:
	var finer := kind.finer_of(body)
	if finer != &"" and builders.has(finer):
		return builders[finer]
	return builders.get(kind.key, Callable())
