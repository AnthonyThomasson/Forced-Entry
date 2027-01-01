extends GameTest
## Performance guard for the player's view on an NPC in the largest match the game means to carry
## (`docs/player-vision.md`, Perf): the 10v10 of `perf/match_10v10_stress` (a generated downtown
## district whose centre house is the largest plan, `Perf.MATCH_PLAN`, `Perf.configure_match`, built
## as Main builds one), but with the view drawn of
## one invader (`TestSetup.view`) while it fights, the cone rebuilt whenever its inputs changed
## (`ViewWatch`), the live and seen masks painted. The viewed invader is
## the tenth: a declared invader beside the nine of the match (the match's own NPCs are no test
## actors for the view to name), moved to stand with the invaders' group before the warm-up. After
## the warm-up the match runs on until the sides are in contact (`Perf.warm_until_contact`), then
## 300 frames are measured: the average frame fits in one 60 fps frame (16.7 ms), the 95th
## percentile stays under `P95_BUDGET_MS` (23 ms, not the standard 20: see the parking lots
## paragraph below) and no frame takes over 33.4 ms. Headless measures CPU only (the cone's physics
## queries and its polygons, the painters' work);
## the GPU cost is measured by hand, windowed (`docs/lighting.md`, "Measured cost").
## Where main-thread instructions are counted the frames are judged on them, and on the ms
## only in a quiet run (`perf-instructions.md`).
## History of its ms. They were red on the district; in ADR 0024's ten quiet samples they were
## within budget (in busy runs they have been over it since). 2026-11-02: avg 25.0, p95 48.7,
## max 70.1 ms against 16.7, 20 and 33.4. It was red with
## `perf/match_10v10_stress` on a house (#98). 2026-11-07, #192, two runs (not
## `--quiet`: the gate was bypassed, `perf-district.md`; load 3.2 to 5.6, six other Godot processes
## that were no test's): avg 22.53 and 20.13, p95 35.97 and 31.25, max 46.69 and 42.67 ms. What it
## adds to the 10v10's own tail (the grenades' escape search, `match_10v10_stress_test.gd`) is the
## view's cone rebuilt almost every frame while its viewer moves (about 11 ms a frame in
## `perf/match_npc_vision_relative`'s moving rounds): a follow-up. The budgets were not loosened
## then (the p95 one was later, for the parking lots: see below) and the test is neither skipped nor
## tagged. #203: the numbers above are seed 7's fight, another fight than this guard plays now (not
## a baseline to read a change by, nor a sign of the guard getting faster or slower). The match
## plays one fight per seed, seed 23 now (`perf_probe.gd`).
## Where the viewed invader stands decides what the window shows of it, and the guard means the
## view of an invader while it fights, alive (the premise below). The match's nine invaders start
## in a pack in the street, the defenders in the house to the south. Placed 40 px east of each:
## beside the first, second, third, fourth, sixth or eighth the viewed invader is shot dead;
## beside the fifth and the ninth it lives but never fights (retreat, evade and investigate acts,
## never nearer than 255 px to a defender); beside the seventh the sides make no contact in 30 s.
## Beside the fourth, 40 px west, it lived through the window (health 26.7 of 50), engaged in 243
## of the 300 frames (`engage/fire_east`, then `advance`), knew a hostile in all of them and came
## within 97 px of a defender; contact was at 8.2 s, the window 8.2 to 13.2 s. Sight by real heights
## (#194, eye rays from the postures' eyes) changed the fight: beside the fourth it is shot dead
## now, and beside the first, 40 px west, it lives (full health), holds, moves, enters and engages.
## So it stands `BESIDE` the invader `BESIDE_INVADER` of the match. Only where it stands is set
## here: the seed,
## `Perf.configure_match` and the budgets are those of every match guard.
## Three `--quiet` runs (load 3.7 to 4.4): avg 20.06, 20.06 and 20.11, p95 26.73, 26.74 and 26.62,
## max 33.86, 32.71 and 33.14 ms. The budgets stay red (accepted, #223).
## AI cover on real heights (#194), 2026-11-18, not `--quiet`: the commit
## before it (`aa484b5c`) in plain runs p95 22.24 and 20.27 ms (contact at 13.1 s of sim); with it
## p95 27.3, 26.7, 27.8 and 27.2, max 34 to 37 ms (contact at 17.9 s: the fight differs from frame
## 206). `perf_ab.sh --different-fights`, four rounds, medians avg / p95 / max: 16.41 / 21.86 /
## 26.23 then 16.09 / 27.38 / 35.80 ms. The average is not worse (-2.0%); the tail is a different
## fight's (the viewer's cone rebuilds as it moves), within the spread this guard has had (p95 23 to
## 28, max 35 to 41 ms), not a cost of the cover rule: the 10v10 and 5v5 stress guards, whose fights
## the same change leaves alike, moved -2.0% and -2.1% avg.
## Real-height fragments and escape judgments (#194), `perf_ab.sh --different-fights`, six
## rounds: this fight is the same on both revisions, avg 17.13 / 17.19 ms (+0.3%), p95 23.41 /
## 23.88, max 29.54 / 28.80; the 5v5, grenade and 10v10 guards +1.5%, -1.7% and +0.3% avg. Still
## over budget (accepted, #223). A seed re-pick (1 to 28) found none that holds every guard and
## replay: `perf_probe.gd` has the sweep (seed 5 holds this guard at avg 13.0 to 13.3, p95 17.9 to
## 18.9 ms).
## Parking lots (#295), user decision: this guard's p95 budget is `P95_BUDGET_MS` (23), not the
## standard 20; the average and the worst frame keep theirs. The solid lot fences make seed 23's
## fight hotter (a fence is hit, so more chips fly and more casings fall, and its pieces add to the
## view's cone work: the live cone 1.2 to 2.0 ms a frame). `perf_ab.sh --different-fights`, six
## rounds, origin/main against the branch, medians avg / p95 / max: 13.71 / 19.32 / 25.34 then
## 14.74 / 21.46 / 29.26 ms. Direct runs on the branch, lots on: avg 13.1 to 14.6, p95 19.5 to 21.8,
## max 26.3 to 30.2 ms; lots off: avg 12.3 to 12.6, p95 17.1 to 18.1; with the fences non-solid the
## cost is the lots-off cost (floors, lamps and the wider district cost nothing); with chips off
## (`PhysicsConfig.debris_enabled`) the all-fence fight falls 15.3 to 13.7 ms avg.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Probe := preload("res://tests/_vision/vision_probe.gd")
const PER_SIDE := 10
const MEASURE_FRAMES := 300
## The p95 frame budget (ms): the standard 20 plus the solid lot fences' share, see above.
const P95_BUDGET_MS := 23.0
const NODE_GROWTH := 5000
## The viewed invader stands this far (px) beside the invader `BESIDE_INVADER` of the match.
const BESIDE := Vector2(-40.0, 0.0)
## Which of the match's nine invaders (spawn order, from 0) it stands beside: the first.
const BESIDE_INVADER := 0


func describe() -> Dictionary:
	return {
		"name": "A 10v10 match runs without frame loss with the view on an NPC",
		"description": "Ten defenders and ten invaders fight in a generated downtown district, the "
			+ "view drawn of one invader; once they are in contact the average frame stays under "
			+ "16.7 ms and no frame takes over two.",
		"tags": ["match", "ai", "scripted", "crowd", "vision"],
		"timeout": 60.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	Perf.configure_match(s, PER_SIDE)
	# Nine invaders in the match and the viewed one beside them: ten a side.
	s.declared_match({
		"defenders": { "count": PER_SIDE },
		"invaders": { "count": PER_SIDE - 1 },
	})
	s.switch(&"vision.enabled", true)
	s.actor(&"viewed", &"invader", Vector2.ZERO)
	s.view(&"viewed")


func run(t: TestContext) -> void:
	Perf.warm_sounds()
	var viewed: Node2D = t.actor(&"viewed")
	var characters: Array = t.world.match_handle.combatants.duplicate()
	if not t.require(
			characters.size() == PER_SIDE * 2 - 1,
			"nineteen combatants spawned beside the viewed one (%d)" % characters.size(),
	):
		return
	var views := Probe.views(t)
	if not t.require(
			views.size() == 1 and views[0].viewer() == viewed,
			"premise: one view, of the viewed invader (%d views)" % views.size(),
	):
		return
	var invaders := characters.filter(func(c): return c.get("faction") == &"invader")
	var beside: Node2D = invaders[BESIDE_INVADER]
	viewed.global_position = beside.global_position + BESIDE
	characters.append(viewed)
	Perf.record_fight(t, self, characters)
	if not await Perf.warm_until_contact(t, "10v10 match, viewed NPC", characters):
		return
	var nodes_before := Perf.nodes()
	var stats := await Perf.frame_stats(t, MEASURE_FRAMES)
	GameLog.say(
		"PERF 10v10 viewed NPC match window: the view alive %s, the viewed NPC dead %s"
			% [is_instance_valid(views[0]), viewed.health.is_dead],
	)
	t.check(not viewed.health.is_dead, "premise: the viewed invader lived through the window")
	Perf.within_frames(t, "10v10 match, viewed NPC", stats, P95_BUDGET_MS)
	var grown := Perf.nodes() - nodes_before
	t.trace("node growth", grown)
	t.check(grown <= NODE_GROWTH, "node growth over the run: %d, budget %d" % [grown, NODE_GROWTH])
