class_name MeshKinds
extends RefCounted
## Art domain, the names of the keys a mesh builder is registered under (`MeshRegistry.builders`,
## interface 27): a kind's own, and `furniture_key` and `floor_key` for one art id; `art_of` reads
## that id. `row_of` makes the row the carrier keeps for a mesh.

## The keys of the kinds the game's domains add.
const WALL := &"wall"
const DOOR := &"door"
const CHARACTER := &"character"
const VEHICLE := &"vehicle"
const FURNITURE := &"furniture"
const FLOOR := &"floor"


## The hook key of the furniture painted by `art` (an `ObjectArt` id): a builder under it wins over
## the `FURNITURE` kind's, for a piece of that art alone.
static func furniture_key(art: String) -> StringName:
	return StringName("%s:%s" % [FURNITURE, art])


## The hook key of the floor painted by `art`: a builder under it wins over `FLOOR`'s.
static func floor_key(art: String) -> StringName:
	return StringName("%s:%s" % [FLOOR, art])


## The art id of `node`, read duck-typed: a piece's `look.art`, a floor's `art`; "" for a node that
## names none.
static func art_of(node: Node) -> String:
	var look: Variant = node.get("look")
	if look is Object and (look as Object).get("art") is String:
		return (look as Object).get("art")
	var own: Variant = node.get("art")
	return own if own is String else ""


## The row of a mesh a domain's builder made for `body`: `node` the mesh, `body` the plan handle it
## shows, `kind` its `BodyKind` (what the carrier and `MirrorSight` decide by), `update` the mesh's
## `mirror_update(body)` when it has one (else an invalid `Callable`), `reach` its `mirror_reach()`
## likewise, `shown` whether it shows now.
static func row_of(body: Node2D, node: Node3D, kind: BodyKind) -> Dictionary:
	return {
		"node": node, "body": body, "id": body.get_instance_id(), "shown": true,
		"moving": false, "kind": kind,
		"update": Callable(node, &"mirror_update") if node.has_method(&"mirror_update")
		else Callable(),
		"reach": Callable(node, &"mirror_reach") if node.has_method(&"mirror_reach")
		else Callable(),
	}


## Whether `row` is the mesh of a body that rides a vehicle now (the vehicle's is the one shown).
static func seated(row: Dictionary) -> bool:
	var kind := row["kind"] as BodyKind
	return kind.rides.is_valid() and kind.rides.call(row["body"])
