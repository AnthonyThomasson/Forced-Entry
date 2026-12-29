class_name FadeTraits
extends RefCounted
## Art domain, what the wall fade is told of the meshes of one kind of body (`BodyKind.fade`,
## interface 27). A mesh of a kind that says nothing here fades as one unit of all its instances. A
## `Callable` left invalid means "never" (no segments, never hung).

## `(mesh: Node3D) -> Variant`: the separable segments of `mesh` (index -> `MeshInstance3D`),
## each faded as a unit of its own; null for a mesh that fades as one.
var segments := Callable()
## `(mesh: Node3D) -> Signal`: for a mesh with segments, the signal `(index: int,
## part: MeshInstance3D)` it emits when it has rebuilt one.
var segment_replaced := Callable()
## `(mesh: Node3D) -> bool`: whether `mesh` hangs on the wall behind it, and so fades with that
## wall.
var hangs_on_wall := Callable()


## The segments of `mesh`, or null when it fades as one.
func segments_of(mesh: Node3D) -> Variant:
	return segments.call(mesh) if segments.is_valid() else null


## Whether `mesh` hangs on a wall.
func hangs(mesh: Node3D) -> bool:
	return hangs_on_wall.is_valid() and hangs_on_wall.call(mesh)
