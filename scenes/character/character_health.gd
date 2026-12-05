class_name CharacterHealth extends RefCounted
## A character's health, hit handling, armour and death (`character.gd`'s `health`): its hit points,
## the hittable contract's surface, strike and burst (interface 3: reached through `Hittable.of`),
## the zone and side a blow lands on, the wound, the armour worn, and the death that lets the body
## fall. Tuning: CharacterHitConfig.

## Emitted once when health drops to zero.
signal died

const CharacterRagdoll = preload("res://scenes/character/body/character_ragdoll.gd")

## Hit points left; set to `maximum` when the body is ready.
var current := 0.0
## The most the character has: it starts at this (a test sets it as `health:maximum`).
var maximum := 50.0
## True once the character has died; gates all movement and action permanently.
var is_dead := false
## The character whose health this is.
var character: Node2D


## The health of `host`.
func _init(host: Node2D) -> void:
	character = host


## The character's ballistic surface: low penetration, flesh material and a base color for debris
## styling. Read by the Projectile System (what the body covers is its twin's real height).
func get_surface() -> Dictionary:
	return {
		"penetration": CharacterHitConfig.flesh_penetration,
		"material": CharacterHitConfig.flesh_material,
		"color": CharacterHitConfig.flesh_color,
	}


## The surface a round flying at `height` (px above the floor) along `direction` meets (the
## Projectile System asks before it resolves): the body's own (`get_surface()`) where nothing
## protects it, else the armour over that zone and side (`Outfit.layer`): its `penetration`,
## `material` and `color`, plus `stop_power` (a round below it is stopped) and `inner_material` (the
## flesh a round that gets through strikes). A `height` below 0 is the plain surface.
func get_surface_at(height: float, direction: Vector2) -> Dictionary:
	var surface := get_surface()
	if height < 0.0:
		return surface
	var armour: Dictionary = character.wardrobe.outfit.layer(
		_hit_zone(height), _hit_side(direction))
	if armour.is_empty():
		return surface
	surface["inner_material"] = surface["material"]
	surface.merge(
		{
			"penetration": armour["penetration"], "material": armour["material"],
			"color": armour["color"], "stop_power": armour["stop_power"],
		},
		true,
	)
	return surface


## Take a hit: shove along the impact (folded into locomotion via the pushable path), then hurt by
## where it struck (the striker fills in a HitInfo; `docs/outfits.md` O2 to O9). A round's zone
## (`_hit_zone` of its `height`) scales its damage (`CharacterHitConfig.zone_damage`). Where armour
## covers that zone and side (`Outfit.layer`), the hit wears its plate, and a round that did not get
## through it (`penetrated` false: stopped or glanced off) deals only the armour's `blunt` share: no
## wound, no blood, its debris the armour's; one that got through deals all but the armour's
## `reduction`. A hit with no height (a frag's blast) strikes the whole body, cut by the torso
## armour's `blast`. A wound counts the damage taken (`damage_taken`), sprays blood debris and
## starts the bleeding (BloodWound).
func take_hit(hit: HitInfo) -> void:
	character.apply_impulse(Physics.impact_impulse(hit))
	var side := _hit_side(hit.direction)
	var outfit: Outfit = character.wardrobe.outfit
	if hit.height < 0.0:
		_wound_by(hit, hit.damage * (1.0 - float(outfit.layer(&"torso", side).get("blast", 0.0))))
		return
	var zone := _hit_zone(hit.height)
	var damage := hit.damage * float(CharacterHitConfig.zone_damage.get(zone, 1.0))
	var armour := outfit.layer(zone, side)
	if armour.is_empty():
		_wound_by(hit, damage)
		return
	outfit.wear(zone, side, hit.damage)
	if hit.penetrated:
		_wound_by(hit, damage * (1.0 - float(armour["reduction"])))
		return
	Physics.spawn_debris(
		character.get_parent(),
		hit,
		get_surface().merged({ "material": armour["material"], "color": armour["color"] }, true),
	)
	_apply_damage(damage * float(armour["blunt"]), hit.direction)


## A grenade's burst on the character (interface 3). A dead body takes no strike, no stun and no
## damage: a shove throws and wakes its ragdoll. A living one takes, in this order: the strike
## (`take_hit`), the shove (a knockback, or its ragdoll thrown when the strike killed it), the stun
## (`stun.take`, the blind seconds scaled by how it faces the burst: `stun.flash_share`) and the
## point-blank damage.
func take_blast(hit: BlastHit) -> void:
	if not is_dead and hit.strike != null:
		take_hit(hit.strike)
		hit.struck = true
	if hit.impulse > 0.0:
		_shove(hit)
	if is_dead:
		return
	character.stun.take(hit.blind * character.stun.flash_share(hit.from), hit.deaf)
	if hit.damage > 0.0:
		take_damage(hit.damage)


## Reduce health by `amount`; called by the punch path (projectile path goes through take_hit).
func take_damage(amount: float) -> void:
	_apply_damage(amount)


## Where this body's blood leaves it (world): its position while alive; once fallen, the middle of
## the trunk where it lies. Blood pools sample it, so they spill from the body, not where it stood.
func blood_origin() -> Vector2:
	var ragdoll: Object = character.anatomy.ragdoll
	if ragdoll == null:
		return character.global_position
	var mid: Vector3 = ((ragdoll.point(CharacterRagdoll.CHEST)
			+ ragdoll.point(CharacterRagdoll.PELVIS)) * 0.5)
	return character.global_position + Vector2(mid.x, mid.y)


## Total accumulated hit damage this character has taken, read from its `Deformable`. Lets a
## controller sense how hurt the character is (0 when unscathed, or before `_ready` builds it).
func damage_taken() -> float:
	var deformable: Object = character.anatomy.deformable
	return deformable.damage_total if deformable else 0.0


## The hit zone (`&"feet"`, `&"legs"`, `&"torso"`, `&"head"`) a round at `height` (px above the
## floor) strikes: where that height falls in the bands of the posture's body
## (`BodyHeights.zone_at`: the same height is a standing body's legs and a ducked one's torso).
## `&""` for no height (below 0: a blast, the whole body).
func _hit_zone(height: float) -> StringName:
	if height < 0.0:
		return &""
	return BodyHeights.zone_at(character.posture.pose(), height)


## The side (`&"front"`, `&"flank"`, `&"back"`) a blow travelling along `direction` strikes: the
## angle between the way back along it and the shoulders' facing (`pose.torso_angle`) against
## `CharacterHitConfig.side_front_deg` / `side_back_deg`.
func _hit_side(direction: Vector2) -> StringName:
	if direction.length() < 0.001:
		return &"front"
	var shoulders := Vector2.from_angle(character.anatomy.pose.torso_angle)
	var off := rad_to_deg(absf(shoulders.angle_to(-direction)))
	if off <= CharacterHitConfig.side_front_deg:
		return &"front"
	return &"back" if off >= CharacterHitConfig.side_back_deg else &"flank"


## A burst's shove on the body, capped by its mass: a knockback while it lives, else its ragdoll
## thrown (and woken, if it had come to rest).
func _shove(hit: BlastHit) -> void:
	var mass: float = character.get_mass()
	var impulse := hit.shove_for(mass)
	if is_dead:
		character.anatomy.ragdoll.blast(impulse / mass)
	else:
		character.apply_impulse(impulse)


## A hit that wounds: the damage count, the blood debris and the bleeding (`anatomy.wound_by`), and
## `damage` off health.
func _wound_by(hit: HitInfo, damage: float) -> void:
	character.anatomy.wound_by(hit)
	_apply_damage(damage, hit.direction)


## Apply `amount` of damage to health (shared by the punch and projectile paths), dying at zero;
## `direction` is the blow's (zero when unknown), which the body falls along.
func _apply_damage(amount: float, direction := Vector2.ZERO) -> void:
	if is_dead:
		return
	current = maxf(current - amount, 0.0)
	if current == 0.0:
		_die(direction)


## Mark the character dead and let the body fall: the ragdoll takes over from the live pose with the
## momentum it had (walk + any shove, including the killing blow's), toppling along `direction`, and
## the hand lets go of what it held. Emits `died` for observers.
func _die(direction: Vector2) -> void:
	is_dead = true
	character.weapon.ammo.cancel()
	# The body stops bleeding, is drawn beneath the living and casts no shadow.
	character.anatomy.die()
	# A corpse is just a body on the floor: its twin leaves the character layer (`is_dead`, read by
	# `CharacterTwin.twin_update`) so the living (and bullets, punches, sight lines and the dropped
	# item) pass right over it instead of being blocked.
	character.use.end_interaction()
	character.use.abandon()  # Killed boarding or getting out: the ride ends where the body is.
	var momentum: Vector2 = character.movement.momentum()
	# The body falls from the standing skeleton, whatever it was doing.
	character.posture.stand_up()
	character.posture.fold(0.0)
	character.stun.clear()  # A dead body sees and hears nothing more to fade.
	character.anatomy.fall(momentum, direction)
	character.inventory.drop_held(momentum)
	character.movement.velocity = Vector2.ZERO
	EventBus.post(&"death", { "character": character, "position": character.global_position })
	died.emit()
