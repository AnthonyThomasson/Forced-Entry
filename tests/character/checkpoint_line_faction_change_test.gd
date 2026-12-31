extends GameTest
## Ticket #344 rule 7: the unseen line judges a character by the faction it has now. One whose
## faction changes at run time is stopped, or let through, from the very next physics tick.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
## Where a body's centre stops: the line's city face and its radius.
const STOP_Y := -250.0 + 16.0 + 14.0
## How far (px) a stopped body's centre may sit past that.
const GIVE := 0.5
## How far (px) short of it the body is put for the tick that is watched: less than a running step.
const SHORT := 0.25
const LANE := 75.0


func describe() -> Dictionary:
	return {
		"name": "The unseen line follows a faction changed at run time",
		"description": "A civilian walking the line turns invader and is stopped on the next "
			+ "tick; a stopped invader turns civilian and walks through.",
		"tags": ["checkpoint", "character", "line"],
		"timeout": 15.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.actor(&"turncoat", &"puppet", Maps.at(0, -60), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var who := t.actor(&"turncoat")
	t.puppet(&"turncoat").walk(Maps.dir(0, -1))
	t.puppet(&"turncoat").set_run(true)

	await _step_from_the_line(t)
	if not t.require(
			_own(who).y < STOP_Y - GIVE,
			"a civilian's one step takes it over the line's face (y %.2f)" % _own(who).y,
	):
		return

	who.faction = Factions.INVADER
	await _step_from_the_line(t)
	t.check(
		_own(who).y >= STOP_Y - GIVE,
		"turned invader, it is stopped on the next tick (y %.2f)" % _own(who).y,
	)
	await t.seconds(1.0)
	t.check(
		absf(_own(who).y - STOP_Y) <= GIVE,
		"and stays stopped at the line (y %.2f)" % _own(who).y,
	)

	# the way the match builder writes it
	who.set(&"faction", Factions.CIVILIAN)
	var before := _own(who).y
	await t.frames(1)
	t.check(
		_own(who).y < before - GIVE,
		"turned civilian again, it moves on by the next tick (y %.2f)" % _own(who).y,
	)
	await t.seconds(0.2)
	t.check(_own(who).y < STOP_Y - 10.0, "and walks through (y %.2f)" % _own(who).y)

	who.set(&"faction", Factions.HOUSEHOLD)
	await _step_from_the_line(t)
	t.check(
		_own(who).y >= STOP_Y - GIVE,
		"turned defender, it is stopped on the next tick (y %.2f)" % _own(who).y,
	)


## Put the walking body just short of where the line stops one, and let one physics tick pass.
func _step_from_the_line(t: TestContext) -> void:
	t.actor(&"turncoat").global_position = Maps.at(LANE, STOP_Y + SHORT)
	await t.frames(1)


func _own(who: Node) -> Vector2:
	return Maps.frame().affine_inverse() * (who as Node2D).global_position
