class_name ItemUser extends RefCounted
## Items domain: whoever uses an item, the only thing an item, its parts and a throw call on their
## user (interface 6, ADR 0021). The domain that holds items subclasses it and answers from its own
## parts (Character's `CharacterItemUser`); this base is the inert user: no body, no world, nothing
## held. What a reload asks is its `magazines` part (`ItemUserMagazines`). It holds no reference to
## an item. `hand` is 0 (the right as drawn) or 1 (the left).

## The spare magazines it carries, for an item's reload.
var magazines: ItemUserMagazines


## Build the user with the magazines part its kind hands up through `super(...)`, else the inert
## one.
func _init(spares: ItemUserMagazines = null) -> void:
	magazines = spares if spares != null else ItemUserMagazines.new()


# --- The user itself ------------------------------------------------------------------------


## The user's node: who a round, a blow's report and a thrown grenade are credited to, and whose
## twin a throw passes. Null for none, or once it is freed.
func body() -> Node2D:
	return null


## The scene node that what it lets go of spawns into (world space, not under it): rounds, casings,
## a dropped gun, a thrown grenade.
func world_root() -> Node:
	return null


## The unit vector its body points along, toward its aim (the held weapon is drawn along
## `weapon_facing`).
func body_facing() -> Vector2:
	return Vector2.RIGHT


## The pose it is in, how tall it is (`BodyHeights`).
func pose() -> StringName:
	return BodyHeights.STAND


## Whether it has died.
func is_dead() -> bool:
	return false


## The item it holds out, or null.
func held_item() -> Item:
	return null


## A round it fired hit `target` for `damage`.
func report_shot(_target: Node, _damage: float) -> void:
	pass


# --- Its hands ------------------------------------------------------------------------------


## Throw a punch with `hand`.
func punch(_hand: int) -> void:
	pass


## How far `hand` is thrown, 0 (resting) .. 1 (fully punched).
func punch_amount(_hand: int) -> float:
	return 0.0


## The world position of `hand`.
func hand_world(_hand: int) -> Vector2:
	return Vector2.ZERO


# --- The weapon in them ---------------------------------------------------------------------


## The direction the held weapon is drawn along (a unit vector; it may trail `body_facing`).
func weapon_facing() -> Vector2:
	return Vector2.RIGHT


## How far the held weapon is raised off a wall or object, 0 (held to the aim) .. 1 (fully up).
func raise_amount() -> float:
	return 0.0


## Throw `hand` back as a fired weapon does; `strength` scales it (1 = a pistol's).
func recoil(_hand: int, _strength := 1.0) -> void:
	pass


## Whether the held gun is held in one hand.
func one_handed() -> bool:
	return false


## The world point a round leaves the muzzle of the weapon in `hand` at.
func muzzle_origin(_hand: int) -> Vector2:
	return Vector2.ZERO


## How high (px above the floor) a round leaves the muzzle.
func muzzle_height() -> float:
	return 0.0


# --- Its aim --------------------------------------------------------------------------------


## The plan direction a round of the weapon in `hand` leaves in, before its spread.
func shot_direction(_hand: int) -> Vector2:
	return Vector2.RIGHT


## The world point it aims at (a grenade is thrown to it).
func aim_target() -> Vector2:
	return Vector2.ZERO


## How high (px above the floor) a shot is aimed over `aim_target`.
func aim_height() -> float:
	return 0.0


## How far (rad) the aim has swayed up or down.
func aim_sway_lift() -> float:
	return 0.0
