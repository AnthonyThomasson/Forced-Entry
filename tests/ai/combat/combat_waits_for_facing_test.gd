extends GameTest
## Desired (docs/gaze-and-fire.md W2): the fight shoots once the NPC faces its contact, and a peek
## ducks only after a shot. `Combat` is driven here with a stand-in character and perception (no
## world): a peek with the body turned away holds its fire and stays in the peek phase; facing the
## contact it fires and ducks to cover; a shot the gun refuses (a reload under way) keeps it
## peeking; the click of an empty gun ducks (the cover phase reloads); an ambush waits for the
## facing as well. Both of its pulls, a single shot's and a burst's, pass the gun `latch` false
## (interface 07: the AI fires on its own beat and counts its rounds).

const Combat := preload("res://scenes/ai/behavior/combat.gd")
const CONTACT := Vector2(400, 0)

## The stand-in nodes built so far, freed when the test ends.
var _nodes: Array = []


func describe() -> Dictionary:
	return {
		"name": "A fight shoots only once the NPC faces its contact",
		"description": "Combat driven with a stand-in character: a peek and an ambush hold fire "
			+ "until the facing settles, and a peek ducks only after a shot (or an empty click).",
		"tags": ["ai", "gaze", "combat", "unit"],
		"timeout": 5.0,
	}


func run(t: TestContext) -> void:
	# Peek-and-cover.
	var rig := _rig()
	var combat: RefCounted = rig[0]
	var me: FakeCharacter = rig[1]
	me.facing = Vector2.LEFT
	combat.peek_cover(0.016, null, CONTACT)
	t.expect_eq(me.shots, 0, "peek: turned away, it holds its fire")
	t.expect_eq(combat.phase, "peek", "peek: and keeps peeking")
	me.facing = Vector2.RIGHT
	combat.peek_cover(0.016, null, CONTACT)
	t.expect_eq(me.shots, 1, "peek: facing the contact, it fires")
	t.expect_eq(combat.phase, "cover", "peek: and ducks to cover after the shot")

	# A shot the gun refuses (a reload under way) is not a shot: it keeps peeking.
	rig = _rig()
	combat = rig[0]
	me = rig[1]
	me.reloading = true
	combat.peek_cover(0.016, null, CONTACT)
	t.expect_eq(combat.phase, "peek", "peek: a refused shot does not send it ducking")
	me.reloading = false
	combat.peek_cover(0.016, null, CONTACT)
	t.expect_eq(combat.phase, "cover", "peek: it ducks once the shot leaves")

	# An empty gun ducks: the cover phase is where it is reloaded.
	rig = _rig()
	combat = rig[0]
	me = rig[1]
	me.rounds = 0
	combat.peek_cover(0.016, null, CONTACT)
	t.expect_eq(combat.phase, "cover", "peek: the click of an empty gun ducks to reload")

	# Ambush.
	rig = _rig()
	combat = rig[0]
	me = rig[1]
	me.facing = Vector2.UP
	combat.ambush(null, CONTACT)
	t.expect_eq(me.shots, 0, "ambush: turned away, it holds its fire")
	me.facing = Vector2.RIGHT
	combat.ambush(null, CONTACT)
	t.expect_eq(me.shots, 1, "ambush: facing the contact, it fires")
	_check_latch(t)
	for n in _nodes:
		n.free()


## Neither pull asks the gun to keep it through a rise: it fires on the AI's own beat.
func _check_latch(t: TestContext) -> void:
	var rig := _rig()
	var combat: RefCounted = rig[0]
	var me: FakeCharacter = rig[1]
	me.automatic = true
	combat.ambush(null, CONTACT)
	t.expect_eq(me.latches, [false], "latch: a single pull is not kept")
	me.latches.clear()
	combat.continue_burst()
	t.expect_eq(me.latches, [false], "latch: a burst's pull is not kept")


## A fresh `Combat` wired to the stand-ins and the default tuning, with a stand-in character at the
## origin.
func _rig() -> Array:
	var loco := FakeLoco.new()
	var perception := FakePerception.new()
	var me := FakeCharacter.new()
	var tuning := NpcTuning.defaults()
	_nodes.append_array([loco, perception, me, tuning])
	var combat := Combat.new()
	combat.setup(loco, perception, tuning)
	combat.bind(me)
	return [combat, me]


## A character with just what `Combat` asks of one: where it stands and faces, and a gun that can be
## loaded, refused or empty.
class FakeCharacter extends Node:
	var global_position := Vector2.ZERO
	var facing := Vector2.RIGHT
	var rounds := 12
	var reloading := false
	var shots := 0
	var automatic := false
	## The `latch` each trigger pull passed.
	var latches: Array[bool] = []
	var inventory := FakeParts.new(self)
	var weapon: FakeParts = inventory
	var movement: FakeParts = inventory


## The stand-in character's components, one object in every role `Combat` reads: its inventory (a
## gun in slot 3, always held), its magazines (the character's `rounds` loaded, its `reloading`
## flag), its gun (never blocked, automatic when the character says so, firing while loaded and not
## reloading, each round counted in the character's `shots`, each pull's `latch` in `latches`) and
## its movement (the intent `Combat` writes, never running).
class FakeParts extends RefCounted:
	var move_input := Vector2.ZERO
	## The weapon's magazines: this same object.
	var ammo: FakeParts:
		get:
			return self
	var _me: FakeCharacter

	func _init(me: FakeCharacter) -> void:
		_me = me

	func gun_slot() -> int:
		return 3

	func select_slot(_slot: int) -> void:
		pass

	func rounds(_slot := -1) -> int:
		return _me.rounds

	func is_reloading() -> bool:
		return _me.reloading

	func blocked() -> bool:
		return false

	func is_automatic() -> bool:
		return _me.automatic

	func shoot(latch := true) -> bool:
		_me.latches.append(latch)
		if _me.reloading or _me.rounds == 0:
			return false
		_me.rounds -= 1
		_me.shots += 1
		return true

	func is_running() -> bool:
		return false


## Perception with a clear line to everything.
class FakePerception extends Node:
	func has_fire_line_to(_node: Node2D, _point: Vector2) -> bool:
		return true

	func note_engaged() -> void:
		pass


## Locomotion that goes nowhere.
class FakeLoco extends Node:
	func move_to(_dest: Vector2) -> void:
		pass
