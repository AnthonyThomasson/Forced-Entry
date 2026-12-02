extends Node2D

## Character domain: a generic top-down character. It owns its aim-based "facing" and the push
## contract, and holds a typed component per topic (`health`, `movement`, `posture`, `inventory`,
## `weapon` and its `weapon.ammo`, `stun`, `use`, `anatomy`, `wardrobe`).
## It reads its intent from a pluggable controller child (any node with a
## `control(character, delta)` method): the controller writes `movement.move_input` /
## `movement.aim_point` and calls `weapon.melee` / `weapon.shoot` / `inventory.select_slot`. The 3D
## body mesh shows it (`BodyMesh`); the body's animate parts (the living motion, the rig, the hands,
## the legs, the kick, the footsteps, the wounds, the shadow and the fall on death) are its
## `anatomy` (character_anatomy.gd), stepped here each physics frame.
## Emitted once when health drops to zero. TEMPORARY (job callers removes): `health.died` is the
## signal; this one relays it.
signal died
## Emitted when a blow lands on a body. `hand` is 0/1 for a melee punch, `KICK_HAND` for a leg kick,
## -1 for a shot; `damage` is the amount dealt (a punch scales it by its range of motion). Melee vs
## shot is told apart by `hand`, not by the damage value.
signal hit_landed(body: Node, damage: float, hand: int)

## The `hit_landed` hand code of a leg kick (0/1 are the punching hands, -1 a shot).
const KICK_HAND := 2

## Radius of the placeholder circle. Matches chair size (28x28 → 14 radius).
## Body circle radius (px).
@export var radius: float = 14.0
## Slot the character starts holding.
@export var start_slot: int = 1
## Allegiance tag, read by AI perception to tell allies from potential hostiles.
@export var faction: StringName = &"player"
## Maximum health: `health.maximum`. TEMPORARY (job callers removes): a forwarder for the old name,
## so a prop set before `_ready` reaches the component.
@export var max_health: float:
	get:
		return health.maximum
	set(value):
		health.maximum = value

## True once the character has died: `health.is_dead`. TEMPORARY (job callers removes): a forwarder
## for the old name.
var is_dead: bool:
	get:
		return health.is_dead
	set(value):
		health.is_dead = value
## Unit vector from the character toward its aim point; read by the hands and the 3D body.
var facing := Vector2.RIGHT
## The hit points, the hittable contract's surface and strike, the armour and the death
## (`character_health.gd`; reached by a striker through `Hittable.of`).
var health := CharacterHealth.new(self)
## The controller's intent, running and stamina, knockback and the push slow
## (`character_movement.gd`).
var movement := CharacterMovement.new(self)
## The stance, the rise to fire, the headroom check and the drawn ease and fold
## (`character_posture.gd`).
var posture := CharacterPosture.new(self)
## The items carried and the held slot (`character_inventory.gd`).
var inventory := CharacterInventory.new(self)
## The held item's use: firing, melee, the raise, recoil and aim, and its magazines and reload
## (`character_weapon.gd`).
var weapon := CharacterWeapon.new(self)
## The stun (a grenade's flash and bang; `take_stun`; `character_stun.gd`).
var stun := CharacterStun.new(self)
## What occupies the body: an object interaction, a vehicle ride, and the collision exceptions
## both leave behind (`character_use.gd`).
var use := CharacterUse.new(self)
## The body's animate parts: the pose, the rig, the hands, the legs, the kick, the footsteps, the
## wounds, the shadow and the fall (`body/character_anatomy.gd`).
var anatomy := CharacterAnatomy.new(self)
## How it is drawn and what it wears: its style, look seed and rank, and its `Outfit` (the
## `Wardrobe` child, `character_wardrobe.gd`; found in `_enter_tree`, before any child's `_ready`).
var wardrobe: CharacterWardrobe


func _init() -> void:
	# The relay of `health.died` to this body's `died` (temporary, with `died`).
	health.died.connect(func() -> void: died.emit())


func _enter_tree() -> void:
	# a plan handle the twin space twins (and the game finds bodies by)
	add_to_group(TwinSpace.BODIES)
	wardrobe = $Wardrobe as CharacterWardrobe
	# Its place in its world's spawn order and its gait phase off the world's stream (`WorldRng`,
	# interface 11).
	WorldRng.enrol(self)
	anatomy.pose.gait.place(WorldRng.of(self))


func _ready() -> void:
	# The group every domain finds the world's characters by (interface 7).
	add_to_group(&"characters")
	# The living move: drawn only inside the player's view cone (interface 11, `ViewLayers`).
	ViewLayers.set_moving(self, true)
	health.current = health.maximum

	movement.controller = _find_controller()
	inventory.stock()
	weapon.ammo.restock(weapon.ammo.spare_magazine_types)
	anatomy.attach()
	# Re-emit the hands' punch as a unified hit_landed (melee → hand 0/1, with its dealt damage).
	anatomy.hands.punched.connect(_on_punched)
	anatomy.kick.kicked.connect(_on_kicked)
	use.attach()


func _physics_process(delta: float) -> void:
	_physics_step(delta)
	use.restore_cleared()


## One physics frame of the body: a dead one's ragdoll, else the controller's intent, the ride or
## interaction, and the walk.
func _physics_step(delta: float) -> void:
	if health.is_dead:
		anatomy.step(delta)
		return

	posture.tick(delta)
	stun.update(delta)
	# Items keep their own clocks (a gun's time between rounds, a grenade's wind-up); tick them
	# before the controller pulls the trigger, so a round that is due this frame can leave this
	# frame.
	inventory.tick(delta)
	# Pull intent from the controller first, so facing/movement use this frame's input.
	movement.pull(delta)
	weapon.tick()
	# A ride in a vehicle overrides the controller's intent: it walks the character to the door,
	# poses it in and out, and hands its keys on to the vehicle from the driver's seat.
	use.control(delta)
	weapon.ammo.update(delta)
	# A ride or an interaction holds the body still: no move_and_slide, aim, knockback or push.
	if use.hold_frame(delta):
		return
	_walk_frame(delta)


## One physics frame on foot: the aim turned, the walk moved and slid, the pushes, then the body
## (`anatomy.step`: the kick, the pose, the legs and the footsteps).
func _walk_frame(delta: float) -> void:
	# Aim toward the aim point. Guard the degenerate zero-length case.
	var to_aim := movement.aim_point - global_position
	if to_aim.length() > 0.001:
		facing = _turned_toward(to_aim.normalized(), delta)
	# A parent's _physics_process runs before its children's, so the hands see this fresh
	# facing on the same frame.
	anatomy.hands.facing = facing
	weapon.update_raise(delta)
	movement.walk(delta)
	anatomy.step(delta)


## `facing` turned toward the unit vector `want`: at once standing, but no faster than the posture's
## `turn` rate (rad/s) crouched, so a low body takes longer to come round. The aim point itself is
## never held back.
func _turned_toward(want: Vector2, delta: float) -> Vector2:
	var rate: float = CharacterPostureConfig.postures[posture.stance()]["turn"]
	if rate <= 0.0:
		return want
	var step := rate * delta
	return facing.rotated(clampf(facing.angle_to(want), -step, step)).normalized()


## A punch landed: surface it as hit_landed and post a world `&"hit"` event (like a projectile's)
## so listeners such as the AI learn who struck whom. The event is a `punch` outcome on the struck
## `material` (what its surface reports; "" for a wall or anything without one).
func _on_punched(hand: int, body: Node, damage: float) -> void:
	_post_melee_hit(hand, body, damage)


## A kick landed: the same `hit_landed` and `&"hit"` event as a punch (hand code `KICK_HAND`,
## outcome `punch`).
func _on_kicked(body: Node, damage: float) -> void:
	_post_melee_hit(KICK_HAND, body, damage)


## Surface a landed blow (`hand`: 0/1 punch, `KICK_HAND` kick) as `hit_landed` and the `&"hit"`
## event.
func _post_melee_hit(hand: int, body: Node, damage: float) -> void:
	hit_landed.emit(body, damage, hand)
	var pos: Vector2 = body.global_position if body is Node2D else global_position
	var surface_material := ""
	var struck := Hittable.of(body)
	if struck.has_method("get_surface"):
		surface_material = String(struck.get_surface().get("material", ""))
	EventBus.post(&"hit", {
		"position": pos, "victim": body, "attacker": self,
		"direction": facing, "damage": damage, "outcome": &"punch", "material": surface_material,
	})


# --- Item-facing API (what an Item may call on its user) --------------------------------


## The scene node transient projectiles/casings/debris spawn into (world space, not under us).
func world_root() -> Node:
	return get_parent()


## An item forwards a projectile hit here so the character can surface it (HUD).
func report_shot(body: Node, damage: float) -> void:
	hit_landed.emit(body, damage, -1)


# --- Sight (the Vision domain's read of any character) ---------------------------------------


## What this character sees by, for a view made for it: `fov_degrees`, `view_distance`,
## `awareness_radius` (`CharacterVisionConfig`), the numbers the NPCs see by too, and `eye_height`,
## the height (px) of its eye in the posture it is in (`BodyHeights`): a piece taller than that
## breaks the line of sight, a lower one is looked over. Read duck-typed by the Vision domain.
func sight() -> Dictionary:
	return {
		"fov_degrees": CharacterVisionConfig.fov_degrees,
		"view_distance": CharacterVisionConfig.view_distance,
		"awareness_radius": CharacterVisionConfig.awareness_radius,
		"eye_height": BodyHeights.eye(posture.pose()),
	}


# --- The stun (a grenade's flash and bang; docs/grenades.md G13) -------------------------


## An explosion's stun (interface 3): blind and deafen the character for `blind` and `deaf` seconds
## (`stun.take`).
func take_stun(blind: float, deaf: float) -> void:
	stun.take(blind, deaf)


# --- Hittable contract: `health` (interface 3) ---------------------------------------------------
# TEMPORARY (job callers removes): forwarders for the old names, so a caller not yet moved to
# `health` still works.


## `health.get_surface()`.
func get_surface() -> Dictionary:
	return health.get_surface()


## `health.get_surface_at(height, direction)`.
func get_surface_at(height: float, direction: Vector2) -> Dictionary:
	return health.get_surface_at(height, direction)


## `health.take_hit(hit)`.
func take_hit(hit: HitInfo) -> void:
	health.take_hit(hit)


## `health.take_damage(amount)`.
func take_damage(amount: float) -> void:
	health.take_damage(amount)


## `health.blood_origin()`.
func blood_origin() -> Vector2:
	return health.blood_origin()


## `health.damage_taken()`.
func damage_taken() -> float:
	return health.damage_taken()


# --- Pushable contract (interface 5: a sliding piece, a vehicle, a blast, a walk, punch, kick) ---


## Take a shove; divided by mass and folded into locomotion. `_at` (the contact offset from the
## origin) is the pushable contract's; a character does not turn, so a shove anywhere on it is a
## central one.
func apply_impulse(impulse: Vector2, _at := Vector2.ZERO) -> void:
	movement.knock(impulse)


## An explosion's shove: away from the blast point `from`, `impulse` hard (the units of
## `apply_impulse`). A living character is knocked back like any shove; a dead one's ragdoll is
## thrown (and woken, if it had come to rest).
func blast_push(from: Vector2, impulse: float) -> void:
	var away := ((global_position - from).normalized()
			if global_position.distance_squared_to(from) > 0.01
			else Vector2.RIGHT)
	if health.is_dead:
		anatomy.ragdoll.blast(away * impulse / get_mass())
	else:
		apply_impulse(away * impulse)


## The character's mass, used by pushers to scale their shove.
func get_mass() -> float:
	return Knockback.mass_of(CharacterPushConfig.player_mass)


## First child that can drive this character (has a `control` method).
func _find_controller() -> Node:
	for child in get_children():
		if child.has_method("control"):
			return child
	return null
