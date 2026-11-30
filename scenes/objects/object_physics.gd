extends RefCounted
## Objects domain (private): a piece's physics, `piece.physics`: the Physics components it composes
## — a Deformable child (the damage it has taken) and, on a solid piece, a BloodSmear child (drags
## blood out of a puddle) — and a cloth piece's BloodSurface. It holds its piece (a Node, built
## once with it); the force MATH lives in the Physics domain. A piece has no collider: its body is
## its 3D twin, built from the parts of `PieceHeights` (`ObjectTwins`). Nothing is dented.

## The damage taken; read by the furniture rig (its tint).
var deformable: Deformable
## The EnvironmentObject whose physics this is.
var _piece: Node2D
## Drags blood out of a puddle as the piece slides through it (solid pieces only).
var _smear: BloodSmear
## BloodSurface registration of a non-solid piece (a rug soaks blood up).
var _surface_id := -1
## Whether the footprint is the hull of a tipped 3D body (`set_tipped_footprint`): the upright
## one is laid again when the piece stands (`restore_footprint`).
var _tipped := false


func _init(piece: Node2D) -> void:
	_piece = piece


## Add the Deformable child. Created in the piece's _ready() (runtime-shape convention).
func compose() -> void:
	deformable = Deformable.new()
	_piece.add_child(deformable)


## Add the BloodSmear child of a solid piece, fed its footprint.
func add_smear() -> void:
	_smear = BloodSmear.new()
	_piece.add_child(_smear)
	_smear.set_footprint(_outline())


## A non-solid piece never moves, so its footprint is fixed: blood that reaches cloth (a rug, a mat)
## sinks in (Physics blood); it runs past the rest of the walk-over decor (litter, cables, a puddle,
## a neon tube).
func soak() -> void:
	if _piece.object_material == "fabric":
		_surface_id = BloodSurface.register(
			Rect2(_piece.global_position - _piece.size / 2.0, _piece.size),
			_no_groove,
			true,
		)


## The piece leaves the tree: drop its BloodSurface.
func release() -> void:
	BloodSurface.unregister(_surface_id)


## A rug has no grooves (BloodSurface callback; a porous surface never asks).
func _no_groove(_at: Vector2, _half_width: float) -> float:
	return 0.0


# --- The smear's footprint ---------------------------------------------------------------


## The piece's outline (its own frame): that of its shape and size, whatever damage it has taken.
func _outline() -> PackedVector2Array:
	return Deformation.base_ring(_piece.shape_type, _piece.size)


## The footprint is the single convex polygon `hull` (the projection of the tipped piece's 3D shape,
## in the piece's frame) in place of the outline. (A nav re-bake finds the piece's new footprint
## from its twin's pose: `NavPieces`.)
func set_tipped_footprint(hull: PackedVector2Array) -> void:
	_piece.footprint_stamp += 1
	_tipped = true
	_smear.set_footprint(hull)


## The piece is upright again: its footprint is its outline.
func restore_footprint() -> void:
	if not _tipped:
		return
	_tipped = false
	_piece.footprint_stamp += 1
	_smear.set_footprint(_outline())
