extends GameTest
## Interface 9: `NavWorld.rebake_now` on a district while its re-baker is at work, in the middle of
## a tick and then with the tick's steering tiles and planning gather under way. What was under way
## is dropped: both planning bakes (the district's and its ring's) start in the call, no steering
## tile is left due, `done` is called once and nothing bakes afterwards.

const PlanProbe := preload("res://tests/_general/plan_probe.gd")
const SEED := 7
## How far (px) the piece is shoved: well past the re-baker's move threshold.
const MOVE_BY := 40.0
## How long (sim s) the re-baker may take over what its ticks started.
const WAIT := 12.0

var _nav: NavWorld
var _district: Node2D


func describe() -> Dictionary:
	return {
		"name": "A forced re-bake of a district drops what the re-baker had under way",
		"description": "Called during a tick, and again during its gather: two planning bakes "
			+ "start, no steering tile is left due, done is called once and nothing more bakes.",
		"tags": ["navigation", "district", "bake", "rebake"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", true)


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	_nav = t.world.match_handle.nav
	_district = t.world.district
	var piece: Node2D = null
	for body in PlanProbe.pieces_under(_district):
		var lead := TwinSpace.leader_of(body)
		if lead != null:  # nothing but the shoves below moves
			lead.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			lead.freeze = true
			piece = body
	if not t.require(piece != null, "premise: the district has a free piece"):
		return
	_nav.updater.timer.stop()  # the ticks are driven here
	await t.until(func() -> bool: return not _nav.updater.busy(), WAIT)
	await t.seconds(1.0)  # whatever the first ticks started lands

	await _tick_after_shove(t, piece, Vector2(MOVE_BY, 0.0))
	await t.frames(1)
	if not t.require(_nav.updater.ticking(), "premise: a tick is under way"):
		return
	if not t.require(not _due().is_empty(), "premise: the shove left steering tiles due"):
		return
	await _force(t, "during a tick")

	await _tick_after_shove(t, piece, Vector2(-MOVE_BY, 0.0))
	var gathering := func() -> bool:
		return _nav.updater.busy() and not _nav.updater.ticking()
	if not t.require(await t.until(gathering, WAIT), "premise: the tick's gather is under way"):
		return
	if not t.require(
		not _nav.updater.tiles_in_play().is_empty(),
		"premise: with steering tiles still to land",
	):
		return
	await _force(t, "during a gather")


## Shove `piece` by `by`, then tick the re-baker once the move can be read.
func _tick_after_shove(t: TestContext, piece: Node2D, by: Vector2) -> void:
	TwinSpace.leader_of(piece).global_position += PlanSpace.lift(by)
	piece.global_position += by
	await t.frames(TwinSpace.PARK_SPREAD + 2)
	_nav.updater.timer.timeout.emit()


## The steering tiles due by the footprints of the moment.
func _due() -> Array[Dictionary]:
	return NavTiles.due_tiles(
		_nav.region, _nav.site, NavBuilder.furniture_holes(_district),
		NavBuilder.character_holes(_district.get_parent()),
	)


## Force a re-bake `when` and check what it leaves behind.
func _force(t: TestContext, when: String) -> void:
	var told := [0]  # a lambda captures ints by value
	var started := NavBake.started_total
	var bakes := _nav.rebake_now(func() -> void: told[0] += 1)
	t.expect_eq(bakes.size(), 2, "%s: the district's bake and its ring's" % when)
	t.expect_eq(NavBake.started_total, started + 2, "%s: both started in the call" % when)
	t.check(not _nav.updater.ticking(), "%s: no tick is left under way" % when)
	t.check(_due().is_empty(), "%s: no steering tile is left due" % when)
	t.check(_nav.updater.tiles_in_play().is_empty(), "%s: nor waiting to land" % when)
	if not t.require(
		await t.until(func() -> bool: return told[0] > 0, WAIT),
		"%s: done is called" % when,
	):
		return
	await t.seconds(1.0)  # a gather left running would have been swapped in and baked
	t.expect_eq(told[0], 1, "%s: done is called once" % when)
	t.expect_eq(NavBake.started_total, started + 2, "%s: nothing else bakes" % when)
	t.check(not _nav.updater.busy(), "%s: the re-baker is idle" % when)
