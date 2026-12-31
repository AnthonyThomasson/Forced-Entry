class_name MatchCivilians
extends RefCounted
## Composition-root module (beside `match_builder.gd`): the one way civilians come into a match or a
## test world (`populate`). It stands new ones on the sidewalks outside, dresses them, and binds
## them, and any civilians already standing, to the walking ground of the district or lone house.
## `MatchBuilder.populate` calls it for a match and the Testing world for its civilian actors. It
## takes the clearance, the front door's strip and the way in from the match spawner, so civilians
## keep them as the combatants do.

## What civilians share with the combatants' placement (see match_spawner.gd).
const MATCH_SPAWNER := preload("res://scenes/match_spawner.gd")
## How many new civilians a district has when the count names none (a negative count).
const DISTRICT_CIVILIANS := 100
## Salt mixed into the seed for the new civilians' spots and looks, so a match's combatants are
## placed, armed and styled alike with or without them ("CIVS").
const CIVILIAN_SEED_SALT := 0x43495653
## Candidate points tried for one civilian before no more are placed.
const CIVILIAN_TRIES := 64
## How far (px) off a building's body (a tower's podium band and margin, a lone house's margin) and
## off the sidewalk's edge a civilian's centre keeps where it starts: the character's radius.
const CIVILIAN_BODY := 14.0
## The sides and corners of the square a civilian's body fills, in `CIVILIAN_BODY`s from its centre.
const BODY_RIM := [
	Vector2(-1, -1),
	Vector2.UP,
	Vector2(1, -1),
	Vector2.LEFT,
	Vector2.RIGHT,
	Vector2(-1, 1),
	Vector2.DOWN,
	Vector2(1, 1),
]


## Bring civilians into the staged match `handle`. `count` new ones (negative: `DISTRICT_CIVILIANS`
## in a district, none in a lone house) are stood outside (`_place`: `clearance` px off furniture,
## twice that off each of the match's combatants, the `placed` ones and each other), recorded in
## `handle.civilians`, dressed, and bound to the walking ground (`CivilianGround.of`). Their spots,
## looks and walks are drawn from `match_seed` XOR `CIVILIAN_SEED_SALT`. The `placed` civilians,
## already standing, are bound to the same ground, their walks drawn from `match_seed` itself. All
## bound by one call share their hide spots. Returns the new ones.
static func populate(
	handle: MatchHandle,
	count: int,
	match_seed: int,
	placed: Array = [],
	clearance: float = MATCH_SPAWNER.CLEARANCE,
) -> Array:
	if count < 0:
		count = DISTRICT_CIVILIANS if handle.district != null else 0
	if count == 0 and placed.is_empty():
		return []
	var site := handle.site()
	var holes := NavBuilder.furniture_holes(site)
	var ground := CivilianGround.of(site, holes, NavBuilder.OBSTACLE_MARGIN)
	var spots := CivilianHideSpots.new()
	var added: Array = []
	if count > 0:
		var spawner = MATCH_SPAWNER.new()
		spawner.handle = handle
		spawner.spawn_clearance = clearance
		var rng := RandomNumberGenerator.new()
		rng.seed = match_seed ^ CIVILIAN_SEED_SALT
		added = _place(spawner, ground, count, rng, placed)
		_dress(added, rng)
		_bind(added, ground, rng.randi(), spots)
		handle.civilians.append_array(added)
	_bind(placed, ground, match_seed, spots)
	return added


## Stand `count` new civilians outside through `spawner`, each at a candidate point (`_candidate`)
## out of the straight strip of the front entrance and clear (`is_clear`) of solid furniture, of
## the match's combatants, of the `placed` characters and of each other, and none where one could
## not walk away over `ground` (the controller's `shut_in`). Fewer when `CIVILIAN_TRIES` draws find
## no such point; none where there is no ground outside (`_sidewalks`). Returns them.
##
## Every spot is first drawn from `rng` as if no vehicle stood anywhere; a civilian a vehicle
## displaces then takes one drawn apart, off all of those (the spawner's rule), so vehicles move
## nobody else and shift no other draw.
static func _place(
	spawner: RefCounted,
	ground: CivilianGround,
	count: int,
	rng: RandomNumberGenerator,
	placed: Array,
) -> Array:
	var walks := _sidewalks(spawner.handle.site())
	if walks.is_empty():
		GameLog.say("No ground outside for civilians; none placed")
		return []
	var bodies := _building_bodies(spawner.handle.site())
	var standing: Array = (spawner.handle.combatants + placed).filter(is_instance_valid)
	var stood: Array = standing.map(func(c: Node2D) -> Vector2: return c.global_position)
	var bare: Array = standing.map(MATCH_SPAWNER.bare_spot)
	var fits := _fits(spawner, ground)
	var draw := func(from: RandomNumberGenerator, taken: Array, vehicles: bool) -> Vector2:
		return _spot(walks, bodies, from, fits.bind(taken, vehicles))
	var spots := _first_spots(draw, rng, bare, count)
	var aside: RandomNumberGenerator = MATCH_SPAWNER.aside_of(rng)
	var redraw := func(taken: Array) -> Vector2: return draw.call(aside, taken + bare, true)
	return _stand(spawner, spots, stood, redraw)


## Up to `count` spots drawn from `rng` with no vehicle anywhere, each clear of `bare` and of
## those before it, and each added to `bare`. Fewer when the draws run out.
static func _first_spots(
	draw: Callable,
	rng: RandomNumberGenerator,
	bare: Array,
	count: int,
) -> Array:
	var spots: Array = []
	for i in count:
		var spot: Vector2 = draw.call(rng, bare, false)
		if spot == Vector2.INF:
			GameLog.say("No clear spot outside for civilian %d; %d placed" % [i + 1, i])
			break
		spots.append(spot)
		bare.append(spot)
	return spots


## Add a civilian at each of `spots`, or, where it is displaced (`MatchSpawner.displaced`, `stood`:
## where everyone before it stands), at `redraw.call(stood)`; left out when that is INF.
static func _stand(spawner: RefCounted, spots: Array, stood: Array, redraw: Callable) -> Array:
	var out: Array = []
	for i in spots.size():
		var at: Vector2 = spots[i]
		if spawner.displaced(at, stood):
			at = redraw.call(stood)
		if at == Vector2.INF:
			GameLog.say("No clear spot off the vehicles for civilian %d; left out" % (i + 1))
			continue
		stood.append(at)
		out.append(spawner.add(NpcScenes.CIVILIAN, spawner.npc_name("Civilian", i), at))
	return out


## Whether a civilian may start at a point, as `(p, taken, vehicles)`: out of the front entrance's
## straight strip, clear (`is_clear`, keeping off `taken`, and off the stopped vehicles with
## `vehicles`) and not shut in on `ground`.
static func _fits(spawner: RefCounted, ground: CivilianGround) -> Callable:
	var handle: MatchHandle = spawner.handle
	var door: Dictionary = MATCH_SPAWNER.front_door(
		MATCH_SPAWNER.front_opening(handle.doorways.openings()),
		handle.rooms,
	)
	return func(p: Vector2, taken: Array, vehicles: bool) -> bool:
		return (p != Vector2.INF
				and not MATCH_SPAWNER.in_strip(p, door)
				and spawner.is_clear(p, taken, vehicles)
				and not CivilianController.shut_in(ground, p))


## The first of `CIVILIAN_TRIES` candidate points (`_candidate`) that `fits` (`fits.call(p)`), or
## INF when none does.
static func _spot(
	walks: Array,
	bodies: Array,
	rng: RandomNumberGenerator,
	fits: Callable,
) -> Vector2:
	for attempt in CIVILIAN_TRIES:
		var p := _candidate(walks, bodies, rng)
		if fits.call(p):
			return p
	return Vector2.INF


## Where a civilian may start, before the keep-clear rules: a point of the sidewalks `walks`
## (`_sidewalks`) drawn from `rng` by their area, or INF when it falls in one of the buildings
## `bodies` (a district's sidewalk tile runs under its tower) or its body would hang over the
## sidewalk's edge (`_on_walks`). The one choice of a civilian's spawn point.
static func _candidate(walks: Array, bodies: Array, rng: RandomNumberGenerator) -> Vector2:
	var rect: Rect2 = WeightedPick.pick(rng, walks)
	var p := rect.position + Vector2(rng.randf(), rng.randf()) * rect.size
	for body: Rect2 in bodies:
		if body.has_point(p):
			return Vector2.INF
	return p if _on_walks(walks, p) else Vector2.INF


## Whether the sidewalks `walks` (`_sidewalks`) hold a civilian centred at `p` to each side and
## corner of its body (`BODY_RIM`): one starting partly over a kerb is in the road as soon as it
## bends round another.
static func _on_walks(walks: Array, p: Vector2) -> bool:
	return BODY_RIM.all(
		func(way: Vector2) -> bool:
			var at := p + way * CIVILIAN_BODY
			return walks.any(func(row: Array) -> bool: return (row[0] as Rect2).has_point(at)),
	)


## The sidewalks civilians may start on at `site` (a district's root or a lone house), as
## `WeightedPick` rows by their area. Empty with no ground outside (a hand-built house has no
## street).
static func _sidewalks(site: Node2D) -> Array:
	var floors := DistrictReads.get_district_street(site)
	if floors.is_empty():
		floors = WorldGen.get_street(site)
	var walks := floors.filter(func(f: Dictionary) -> bool: return f["kind"] == "sidewalk")
	var rows: Array = []
	for piece: Dictionary in walks:
		rows.append([piece["rect"], (piece["rect"] as Rect2).get_area()])
	return rows


## The rects a civilian's centre keeps out of at `site`: each tower of a district grown by its
## podium band and margin, else the lone house's rooms' bounds grown by the margin (the wall's
## face), both by CIVILIAN_BODY.
static func _building_bodies(site: Node2D) -> Array:
	var out: Array = []
	var reach := WorldGenTowerConfig.podium_depth + WorldGenTowerConfig.margin + CIVILIAN_BODY
	for tower: Dictionary in DistrictReads.get_towers(site):
		out.append((tower["rect"] as Rect2).grow(reach))
	if out.is_empty():
		var house := WorldGen.bounds(WorldGen.get_rooms(site))
		out.append(house.grow(WorldGenTowerConfig.margin + CIVILIAN_BODY))
	return out


## Dress each of `civilians` from `rng`: one of the civilians' styles (`MatchBuilder.styles_of`)
## with a look seed of its own, in the plain clothes of `LoadoutConfig.default_outfit` (no armour).
static func _dress(civilians: Array, rng: RandomNumberGenerator) -> void:
	var looks := MatchBuilder.styles_of(Factions.CIVILIAN)
	for civilian: Node in civilians:
		var drawn := MatchBuilder.drawn_style(rng, CharacterStyleConfig.default_style, looks, true)
		civilian.wardrobe.set_style(drawn["look"], drawn["seed"])
		civilian.wardrobe.outfit.set_ids(LoadoutConfig.default_outfit)


## Hand each of `civilians`' controllers its walk: the `ground`, a seed of its own pace and choices
## drawn from `walk_seed`, and the hide `spots` their crowd shares. Nothing for a character whose
## controller takes no walk.
static func _bind(
	civilians: Array,
	ground: CivilianGround,
	walk_seed: int,
	spots: CivilianHideSpots,
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = walk_seed
	for civilian: Node in civilians:
		var drawn := rng.randi()
		for child in civilian.get_children():
			if child.has_method("walk_on"):
				child.walk_on(ground, drawn, spots)
