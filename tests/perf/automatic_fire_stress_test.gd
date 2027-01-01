extends GameTest
## Performance guard: four SMGs and four rifles hold the trigger for five seconds into a furnished
## arena — the sustained rate of an automatic gun (13 and 9 rounds a second each), spread and all —
## while four pistols click off a round every fourth frame. Every round runs the ballistic
## resolution (the rifle's goes on through what it hits), dents furniture, sprays debris and drops a
## casing. Frame cost stays within budget, the Despawner cap holds, the pistols' rounds really land,
## and once the firing ends the world does not keep growing.
## Where main-thread instructions are counted the frames are judged on them, and on the ms
## only in a quiet run (`perf-instructions.md`).

const Perf := preload("res://tests/_perf/perf_probe.gd")
# The SMGs and pistols on the left wall, the rifles on the right one, each firing across the room at
# its own lane.
const SMGS := [Vector2(60, 150), Vector2(60, 350), Vector2(60, 550), Vector2(60, 750)]
const PISTOLS := [Vector2(60, 200), Vector2(60, 400), Vector2(60, 600), Vector2(60, 800)]
const RIFLES := [Vector2(1340, 250), Vector2(1340, 450), Vector2(1340, 650), Vector2(1340, 850)]
const TARGETS := 24
const FIRE_FRAMES := 300
## A pistol press every this many frames.
const PISTOL_EVERY := 4
# Frame budgets are the smooth-match standard (Perf.SMOOTH_*). (The shooters' lanes interleave and
# the SMGs' spread lands rounds on each other, which also guards BloodWound under a sustained stream
# of hits. The pistols hold a standard 12-round magazine and do not reload, so they add load for the
# first ~50 frames only; the automatic guns carry the rest.) Each tracked chip carries a visuals
# child, so a full Despawner (1000) is ~2000 nodes; baseline ~2200.
const NODE_GROWTH_AFTER_DRAIN := 4000


func describe() -> Dictionary:
	return {
		"name": "Sustained gunfire stays cheap",
		"description": "Four SMGs and four rifles hold the trigger for 5 s while four pistols fire "
			+ "every 4th frame, into a furnished arena; frame cost stays within budget and the "
			+ "Despawner cap holds.",
		"tags": ["gun", "automatic", "smg", "rifle", "pistol", "projectile", "debris", "casing"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 900))
	s.switch(&"physics.debris", true)
	# shot pieces can overlap; nav re-baking is covered by perf/bake_and_path_stress
	s.switch(&"nav.rebake", false)
	# first-play synthesis is a one-off the game pre-warms away; sound is costed in
	# perf/match_5v5_stress
	s.switch(&"audio.sound", false)
	# Magazines big enough that no automatic gun runs dry in the window: the guard is for sustained
	# fire.
	var deep: Dictionary = MagazineConfig.types.duplicate(true)
	deep[&"smg_standard"]["capacity"] = 1000
	deep[&"rifle_standard"]["capacity"] = 1000
	s.set_static(MagazineConfig, "types", deep)
	# The pistols guard the cost of resolving a click's shot, not the pistol's fire rate: with no
	# interval the pistol fires on every press (the automatic guns' rates are asserted below).
	var uncapped: Dictionary = GunConfig.guns.duplicate(true)
	uncapped[&"pistol"]["fire_interval"] = 0.0
	s.set_static(GunConfig, "guns", uncapped)
	for i in SMGS.size():
		s.actor(
			StringName("smg%d" % i),
			&"puppet",
			SMGS[i],
			{ "start_slot": 5, "health:maximum": 100_000.0 },
		)
	for i in PISTOLS.size():
		s.actor(
			StringName("pistol%d" % i),
			&"puppet",
			PISTOLS[i],
			{ "start_slot": 3, "health:maximum": 100_000.0 },
		)
	for i in RIFLES.size():
		s.actor(
			StringName("rifle%d" % i),
			&"puppet",
			RIFLES[i],
			{ "start_slot": 6, "health:maximum": 100_000.0 },
		)
	var kinds := ["chair", "bookshelf", "armchair", "side_table"]
	for i in TARGETS:
		s.object(StringName("target%d" % i), kinds[i % kinds.size()],
			Vector2(450 + (i % 6) * 100, 150 + (int(i / 6.0)) * 200))


func run(t: TestContext) -> void:
	var guns := _aim_automatics(t)  # the automatic guns, which hold the trigger
	var pistols := _aim_pistols(t)
	var pistol_bodies: Array = []
	for i in PISTOLS.size():
		pistol_bodies.append(t.actor(StringName("pistol%d" % i)))
	await t.seconds(0.5)
	var nodes_before := Perf.nodes()

	for gun in guns:
		gun.hold_fire(true)
	var click := func(frame: int):
		if frame % PISTOL_EVERY == 0:
			for gun in pistols:
				gun.shoot()
	var stats := await Perf.frame_stats(t, FIRE_FRAMES, click)
	for gun in guns:
		gun.hold_fire(false)
	Perf.within_frames(t, "gunfire", stats)

	_check_rates(t)
	_check_pistol_hits(t, pistol_bodies)
	t.check(
		Despawner.count() <= Despawner.max_scene_objects,
		"the Despawner cap holds (%d tracked)" % Despawner.count(),
	)

	await t.seconds(8.0)  # let projectiles, casings and chips drain
	_check_drained(t, nodes_before)


## The SMG and rifle puppets, each aimed across the room at its row.
func _aim_automatics(t: TestContext) -> Array:
	var guns: Array = []
	for i in SMGS.size():
		var gun := t.puppet(StringName("smg%d" % i))
		gun.aim_at(Vector2(700, SMGS[i].y))
		guns.append(gun)
	for i in RIFLES.size():
		var gun := t.puppet(StringName("rifle%d" % i))
		gun.aim_at(Vector2(700, RIFLES[i].y))
		guns.append(gun)
	return guns


## The pistol puppets, each aimed across the room at its row.
func _aim_pistols(t: TestContext) -> Array:
	var pistols: Array = []
	for i in PISTOLS.size():
		var gun := t.puppet(StringName("pistol%d" % i))
		gun.aim_at(Vector2(700, PISTOLS[i].y))
		pistols.append(gun)
	return pistols


## The automatic guns fired at their rates over the window: at least 80 % of the rounds their
## `fire_interval`s allow.
func _check_rates(t: TestContext) -> void:
	var seconds := float(FIRE_FRAMES) / float(Engine.physics_ticks_per_second)
	var wanted := 0.0
	for gun_id in [&"smg", &"rifle"]:
		wanted += 4.0 * seconds / float(GunConfig.row(gun_id)["fire_interval"])
	var fired := 0
	for i in SMGS.size():
		fired += (t.actor(StringName("smg%d" % i)).weapon.ammo.capacity(5)
				- t.actor(StringName("smg%d" % i)).weapon.ammo.rounds(5))
	for i in RIFLES.size():
		fired += (t.actor(StringName("rifle%d" % i)).weapon.ammo.capacity(6)
				- t.actor(StringName("rifle%d" % i)).weapon.ammo.rounds(6))
	t.check(
		float(fired) >= wanted * 0.8,
		"the guns really fired at their rates (%d rounds, wanted about %.0f)" % [fired, wanted],
	)


## Every pistol round ends at furniture or a wall, so each one that left the barrel of
## `pistol_bodies` is at least one hit.
func _check_pistol_hits(t: TestContext, pistol_bodies: Array) -> void:
	var pistol_rounds := 0
	for body in pistol_bodies:
		pistol_rounds += body.weapon.ammo.capacity(3) - body.weapon.ammo.rounds(3)
	var pistol_hits := t.events_of(
		&"hit",
		func(data: Dictionary) -> bool: return data.get("attacker") in pistol_bodies,
	).size()
	t.check(
		pistol_rounds > 0 and pistol_hits >= pistol_rounds,
		"the pistols' rounds landed hits (%d hits for %d rounds)" % [pistol_hits, pistol_rounds],
	)


## After the drain, the nodes grown since `nodes_before` are within budget and the Despawner cap
## still holds.
func _check_drained(t: TestContext, nodes_before: int) -> void:
	var grown := Perf.nodes() - nodes_before
	GameLog.say("PERF gunfire node growth after drain %d (Despawner tracks %d)"
			% [grown, Despawner.count()])
	t.trace("node growth after drain", grown)
	t.check(
		grown <= NODE_GROWTH_AFTER_DRAIN,
		"node growth after firing drains: %d, budget %d" % [grown, NODE_GROWTH_AFTER_DRAIN],
	)
	t.check(
		Despawner.count() <= Despawner.max_scene_objects,
		"the Despawner cap still holds (%d tracked)" % Despawner.count(),
	)
