extends Node2D
## Test double (a probe, not a test): a character as an NPC's sight reads it, with no world of its
## own but the physics space it stands in. Alive or `is_dead`, a `faction`, nothing held, not
## reloading, standing, unhurt and never blinded; `facing` and `world_root()` as the sight's list
## reads them. The cadence tests (`tests/ai/perception/`) place these around a perception.

const SightHealth := preload("res://tests/_ai/sight_health_probe.gd")

## Where the body faces.
var facing := Vector2.RIGHT
## Dead characters are skipped by sight (`health.is_dead`); no wounds (`health.damage_taken()`).
var health := SightHealth.new()
## Which side it is on.
var faction: StringName = &"household":
	get:
		faction_reads += 1
		return faction
## How many times its side has been read.
var faction_reads := 0
## What sight reads off it.
var stun := Stun.new()
var weapon := Weapon.new()
var inventory := Inventory.new()
var movement := RefCounted.new()  # What marks it as a character.
var posture := Posture.new()


## The world this body's sight list is scoped to.
func world_root() -> Node:
	return get_parent()


## Never blinded.
class Stun:
	extends RefCounted

	func is_blind() -> bool:
		return false


## Its magazines.
class Weapon:
	extends RefCounted

	var ammo := Ammo.new()


## Never reloading.
class Ammo:
	extends RefCounted

	func is_reloading() -> bool:
		return false


## Nothing held.
class Inventory:
	extends RefCounted

	func current_item() -> Variant:
		return null


## Always standing.
class Posture:
	extends RefCounted

	func stance() -> StringName:
		return &"stand"
