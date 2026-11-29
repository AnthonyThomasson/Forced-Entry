class_name MatchBuilder
extends RefCounted
## Composition-root module (beside `main.gd` and `match_spawner.gd`): builds a match for Main and
## for the Testing domain's world alike, so both compose one the same way. A match spec goes in (a
## plain dict `spec` fills with defaults: the house's `seed` / `plan` / `entrance`, or a `house`
## already built, each side's `count`, `loadout` and optional `at`, the `human`, `wait_nav`,
## `spawn_clearance`, `invader_margin`, `overlays`) and a match handle comes out (`MatchHandle`).
## `build` is its two stages: `stage`, the world stage (the house, its navigation map with the
## holes overlay and the re-baker, interface 9, then, when asked, a wait until both navigation maps
## answer with this house; the 3D view lights the world, not the stage), and `populate` (each side
## placed through the match spawner, the human joined, everyone armed, styled and ranked, one squad
## per side and the squad-leaders overlay over them). `enter` is the one way an NPC comes into a
## match: placed, handed the house (`bind_npc`) and only then added to the tree. `bind_squad` /
## `bind_player` / `callout_ttl_of` are the squad's and the human's (interfaces 17, 21).
## `set_overlay` is the one rule a debug overlay's toggle reaches a match by (interface 22).
## `spec_from_setup` reads the setup window's choices into a spec, `random_spec` draws an endless
## run's next one.
## Like `main.gd` it knows the domains it wires; nothing in them knows it.

## NPC placement for one match (where defenders and invaders start; see match_spawner.gd).
const MATCH_SPAWNER := preload("res://scenes/match_spawner.gd")
## One side's squad: its leader, succession and the orders its leader gives (`docs/leadership.md`,
## interface 21).
const SQUAD := preload("res://scenes/ai/team/squad.gd")
const CIVILIAN_CONTROLLER := preload("res://scenes/ai/civilian/civilian_controller.gd")
const AGENT_HOSTILITY := preload("res://scenes/ai/perception/agent_hostility.gd")
## Faction tags the two NPC scenes carry (authored on the scenes); a human joining a side takes its
## tag so that side's NPCs treat them as an ally.
const DEFENDER_FACTION := &"household"
const INVADER_FACTION := &"invader"
## The civilians' faction, authored on their scene: on no side, so no squad, arming or verdict
## counts them, and no NPC ever takes one as hostile (`AgentHostility`).
const CIVILIAN_FACTION := AGENT_HOSTILITY.CIVILIAN_FACTION
## The spec's `civilians` that stands for as many as the world has: `DISTRICT_CIVILIANS` in a
## district, none in a lone house (any negative value). A count the spec names is placed in either.
const CIVILIANS_BY_WORLD := -1
## How many civilians a district match has when its spec names no count.
const DISTRICT_CIVILIANS := 100
## Salt mixed into the house seed for the loadout draws, so picking guns never shifts the NPC
## placement that the house seed already pins ("LOAD").
const LOADOUT_SEED_SALT := 0x4c4f4144
## Salt mixed into the house seed for the style draws, so styling the crews never shifts the guns or
## the placement ("LOOK").
const STYLE_SEED_SALT := 0x4c4f4f4b
## Salt mixed into the house seed for the civilians' spots and looks, so a match's combatants are
## placed, armed and styled alike with or without them ("CIVS").
const CIVILIAN_SEED_SALT := 0x43495653
## What the invaders (and a human invading) carry and wear by default: a stun grenade and a frag
## grenade each, in a helmet, a shirt, a plate carrier with a steel III plate front and back,
## tactical pants and boots (`docs/outfits.md` O11). The rest (the gun, its magazine and spares) is
## the `LoadoutConfig` default: one random gun with its own magazine and spares.
const INVADER_LOADOUT := {
	"stuns": 1, "frags": 1,
	"outfit": {
		"head": &"helmet", "body": &"shirt", "vest": &"plate_carrier", "pants": &"tactical_pants",
		"feet": &"boots", "front_plate": &"steel_iii", "back_plate": &"steel_iii",
	},
}
## What the defenders (and a human defending) carry and wear by default: the `LoadoutConfig`
## default, a random gun with its own magazine and spares, no grenades, and
## `LoadoutConfig.default_outfit`'s plain clothes (a t-shirt, jeans and shoes).
const DEFENDER_LOADOUT := {}
## Draw-only overlay for the baked navmesh's holes, furniture and characters at rest (Navigation
## domain).
const NAV_DEBUG := preload("res://scenes/navigation/nav_debug.gd")
## Periodic navmesh re-baker: re-carves furniture holes as pieces are shoved around (Navigation
## domain).
const NAV_UPDATER := preload("res://scenes/navigation/nav_updater.gd")
## The human's side of the entry radio: it reserves the human a slot in an AI stack near it
## (`docs/tactical-entry.md` E16).
const PLAYER_STACK := preload("res://scenes/ai/team/player_stack.gd")
## The debug overlay table (UI): the flags `overlays` and `set_overlay` name.
const OVERLAY_REGISTRY := preload("res://scenes/ui/overlays/overlay_registry.gd")
## The squad-leaders debug overlay (UI, `docs/leadership.md` LD12): a crown over each side's leader.
const LEADER_OVERLAY := preload("res://scenes/ui/overlays/leader_overlay.gd")
## The keys of a side's loadout the setup window chooses (its per-side config, beside `count`).
const SETUP_LOADOUT_KEYS := ["weapon", "magazine", "spares", "stuns", "frags", "outfit"]
## Most wall-clock ms `stage` waits for the navigation maps to answer with the house's navmesh (a
## map synchronizes on a worker thread, so a loaded machine is slow in real time, not in frames).
const NAV_SYNC_MS := 5000
## The `claim_ttl` (`SquadsSpec`) that `build_squads` and `squads_over` read as "as long as the
## side's NPCs keep a callout" (`callout_ttl_of`): any negative value.
const CLAIM_TTL_OF_NPCS := -1.0


## A match spec: `overrides` over the defaults. `seed` (the house's, which also pins the placement,
## the guns and the styles; 0 by default), `plan` (a floorplan key, "" = picked by the seed),
## `entrance` (where the front entrance lands), `house` (a house already built, a hand-laid layout
## or an arena with its objects placed, staged in place of a generated one; null = generate one),
## `defenders` / `invaders` (each `{ count, loadout, at }`: how many NPCs, what they carry
## (`INVADER_LOADOUT` / `DEFENDER_LOADOUT`), and optional explicit start points, one NPC each, in
## place of placement; a side given in `overrides` keeps the defaults of what it does not name),
## `human` (`{ node, side, lead, at }`: the human's character, the side it joins, `&"defender"` or
## `&"invader"`, whether it leads that side's squad, and optionally where it starts in place of its
## side's placement; `{}` = no human), `civilians` (how many civilians stand on the sidewalks
## outside; `CIVILIANS_BY_WORLD`, the default: 100 in a district, none in a lone house),
## `wait_nav` (`stage` waits for the navigation maps; on),
## `spawn_clearance` (px a character is dropped clear of furniture, twice that of another combatant;
## 20), `invader_margin` (px out of the house the invaders' group point is drawn; 80), `front_step`
## (px out of the house's front door, along its way out, an invading human with no `at` starts; 0:
## where it stands) and `overlays`
## (the debug overlays the match starts with, `{ show_<x>: bool }` by `OverlayRegistry` flag: the
## navigation holes, the squad leaders and each NPC's own; a flag it does not name starts off;
## `{}`).
static func spec(overrides: Dictionary = {}) -> Dictionary:
	var out := {
		"seed": 0,
		"plan": "",
		"entrance": Vector2.ZERO,
		"house": null,
		"defenders": { "count": 1, "loadout": DEFENDER_LOADOUT.duplicate(true), "at": [] },
		"invaders": { "count": 1, "loadout": INVADER_LOADOUT.duplicate(true), "at": [] },
		"human": {},
		"civilians": CIVILIANS_BY_WORLD,
		"wait_nav": true,
		"spawn_clearance": 20.0,
		"invader_margin": 80.0,
		"front_step": 0.0,
		"overlays": {},
	}
	for key in overrides:
		if (key == "defenders" or key == "invaders") and overrides[key] is Dictionary:
			out[key] = (out[key] as Dictionary).merged(overrides[key], true)
		else:
			out[key] = overrides[key]
	return out


## The match spec of the setup window's `config` (`SetupMenu`'s `{ mode, side, seed, lead,
## defenders, invaders }`, each side `{ count, weapon, magazine, spares, stuns, frags, outfit }`)
## laid over `base` (a spec, e.g. the one Main builds from its `run`): the config's `seed`; each
## side's `count` and the loadout keys it names (`SETUP_LOADOUT_KEYS`) over the base side's loadout,
## a side the config leaves out keeping the base's; and the human: in a played match (`mode` "play")
## the base's human on the config's `side`, leading it with `lead`; in any other mode none; a config
## with no `mode` keeps the base's human. An endless run (`mode` "endless") of no NPC at all is one
## a side, since there would be nothing to watch.
static func spec_from_setup(config: Dictionary, base: Dictionary = {}) -> Dictionary:
	var out := spec(base)
	out["seed"] = int(config.get("seed", out["seed"]))
	for side in ["defenders", "invaders"]:
		var chosen: Variant = config.get(side)
		if not chosen is Dictionary:
			continue
		var into: Dictionary = (out[side] as Dictionary).duplicate()
		into["count"] = int(chosen.get("count", into.get("count", 0)))
		var loadout: Dictionary = (into.get("loadout", {}) as Dictionary).duplicate()
		for key in SETUP_LOADOUT_KEYS:
			if chosen.has(key):
				loadout[key] = chosen[key]
		into["loadout"] = loadout
		out[side] = into
	var mode := str(config.get("mode", ""))
	if mode != "" and mode != "play":
		out["human"] = {}
	elif out["human"] is Dictionary and not (out["human"] as Dictionary).is_empty():
		var human: Dictionary = (out["human"] as Dictionary).duplicate()
		human["side"] = StringName(config.get("side", human.get("side", &"defender")))
		human["lead"] = bool(config.get("lead", false))
		out["human"] = human
	if (mode == "endless"
			and int(out["defenders"]["count"]) + int(out["invaders"]["count"]) == 0):
		out["defenders"]["count"] = 1
		out["invaders"]["count"] = 1
	return out


## An endless run's next match spec, drawn from `rng` over `base` (the match before it): a fresh
## seed (0, which the caller resolves), each side's count drawn from 1..its most in `most` (`{
## defenders, invaders }`: the counts chosen in setup; a side whose most is 0 stays empty), in that
## order, then a random gun and outfit for each side (`LoadoutConfig.random`), defenders first, with
## the grenade counts its base loadout carries.
static func random_spec(
	rng: RandomNumberGenerator,
	base: Dictionary,
	most: Dictionary,
) -> Dictionary:
	var out := spec(base)
	out["seed"] = 0
	for side in ["defenders", "invaders"]:
		var top := int(most.get(side, 0))
		out[side] = (out[side] as Dictionary).duplicate()
		out[side]["count"] = 0 if top <= 0 else rng.randi_range(1, top)
	for side in ["defenders", "invaders"]:
		var kept := LoadoutConfig.grenade_counts(out[side].get("loadout", {}))
		# Laid over the draw, which names no grenades of its own (0 + 0).
		out[side]["loadout"] = LoadoutConfig.random(rng).merged(kept, true)
	return out


## Build the whole match of `match_spec` under `world`: `stage`, then `populate`. A coroutine (the
## stage may wait for the navigation maps): await it. Returns the match handle, or null when `world`
## was freed during the wait (the match torn down).
static func build(match_spec: Dictionary, world: Node2D) -> MatchHandle:
	var staged: MatchHandle = await stage(match_spec, world)
	return null if staged == null else populate(staged, match_spec)


## Populate the staged match `handle` (the handle `stage` returned) by `match_spec`: the defenders,
## each at a clear spot in a random room (or at the side's `at` points), then the invader team in
## one group outside the house (round the human's start when the human invades), each NPC brought in
## by `enter` (an invader heading for the front entrance first); the human joined to its side (its
## faction, and its start: the spec's `human.at`, else for a defender a clear spot in a random room)
## under the world, just above the house; the civilians stood on the sidewalks outside and dressed
## (`_place_civilians`); everyone armed, styled and ranked (`arm`); the squads over them
## (`squads_over`: the human's stack radio, one squad per side and the squad-leaders overlay, shown
## as the spec's `overlays` says); every other debug overlay but the navigation holes (the stage's)
## started as the spec's `overlays` says (`set_overlay`: a flag it does not name off). Placement
## draws from one RNG seeded with the spec's `seed`, so a pinned seed pins the match. The human is
## watched last (`PlayerView.watch`, interface 25: the view of what it sees, drawn for the player;
## none without a human, nor while `VisionConfig.enabled` is off). Fills and returns `handle`:
## `human` (the spec's, null with none), `combatants` (every character in the match in spawn order,
## the human last), `civilians` (never among them, nor armed, styled with a side or in a squad),
## `squads`, `player_stack`, `leader_overlay` and `view`. Null for a handle torn down (null, or its
## world freed).
static func populate(handle: MatchHandle, match_spec: Dictionary) -> MatchHandle:
	if handle == null or not is_instance_valid(handle.world):
		return null
	match_spec = spec(match_spec)
	var spawner := _spawner_for(handle, match_spec)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(match_spec["seed"])
	handle.human = _human_of(match_spec)
	_step_out_front(handle, float(match_spec["front_step"]))
	_place_sides(spawner, match_spec, handle, rng)
	var combatants: Array = spawner.combatants.filter(func(c): return is_instance_valid(c))
	if handle.human != null:
		_join(handle, spawner, rng)
		combatants.append(handle.human.node)
	handle.civilians = _place_civilians(spawner, handle, match_spec)
	arm(combatants, match_spec)
	handle.combatants = combatants
	_finish(handle, match_spec)
	handle.view = (null if handle.human == null
			else PlayerView.watch(handle.world, handle.human.node))
	return handle


## The one rule civilians' controllers are handed their walk by, for the `site` they stand at (a
## district's root, or a lone house; null: neither): a district's walkway graph
## (`DistrictWalkways.of`; any other site has none, and they stand), the rects of its towers' rooms,
## which they never walk into calmly, the footprints of what is solid on its streets (read once:
## `NavBuilder.furniture_holes`, and the towers' walls), for a flight the rooms of every tower but
## the house, the house's rect (a lone house's own rooms' bounds) and the district's, and a seed for
## each, drawn from `walk_seed`, of its own pace and choices. Nothing for a character whose
## controller takes no walk.
static func bind_civilians(civilians: Array, site: Node2D, walk_seed: int) -> void:
	_bind(civilians, _walking_ground(site), walk_seed)


## `bind_civilians` with the walking `ground` already read.
static func _bind(civilians: Array, ground: Dictionary, walk_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = walk_seed
	for civilian: Node in civilians:
		var drawn := rng.randi()
		for child in civilian.get_children():
			if child.has_method("walk_on"):
				child.walk_on(ground, drawn)


## What a civilian of `site` walks (`bind_civilians`): `{ nodes, neighbours, blocks, buildings,
## solids, rooms, house, bounds }`, empty for null.
static func _walking_ground(site: Node2D) -> Dictionary:
	var ground := DistrictWalkways.of(site)
	var towers := DistrictReads.get_towers(site)
	var buildings := towers.map(func(tower: Dictionary) -> Rect2: return tower["rect"])
	var solids: Array = []
	if not towers.is_empty():
		for hole: PackedVector2Array in NavBuilder.furniture_holes(site):
			var rect := Rect2(hole[0], Vector2.ZERO)
			for point in hole:
				rect = rect.expand(point)
			if not buildings.any(func(body: Rect2) -> bool: return body.encloses(rect)):
				solids.append(rect)
	# The walls are no furniture: each tower's, grown by the margin a hole has, is solid too.
	for tower: Dictionary in towers:
		var past: float = tower["wall"] * 0.5 + NavBuilder.OBSTACLE_MARGIN
		solids.append((tower["rect"] as Rect2).grow(past))
	ground["buildings"] = buildings
	ground["solids"] = solids
	var house := WorldGen.house_of(site)
	var rooms: Array = []
	for tower: Dictionary in towers:
		if tower["node"] == house:
			ground["house"] = tower["rect"]
		else:
			rooms.append_array(WorldGen.get_rooms(tower["node"]).map(
				func(room: Dictionary) -> Rect2: return room["rect"],
			))
	# A lone house is the house, though it stands among no towers.
	if towers.is_empty() and not WorldGen.get_rooms(site).is_empty():
		ground["house"] = WorldGen.bounds(WorldGen.get_rooms(site))
	ground["rooms"] = rooms
	ground["bounds"] = WorldGen.district_bounds(site)
	return ground


## The civilians of `match_spec` over the staged match `handle`: its `civilians` count
## (`CIVILIANS_BY_WORLD`: `DISTRICT_CIVILIANS` in a district, none in a lone house), stood outside
## through `spawner` (`spawn_civilians`: on the district's sidewalks or the lone house's, clear of
## the front entrance, the match's human and every NPC, and never shut in) and dressed
## (`_dress_civilians`), all drawn from the spec's `seed` XOR `CIVILIAN_SEED_SALT`.
static func _place_civilians(
	spawner: RefCounted,
	handle: MatchHandle,
	match_spec: Dictionary,
) -> Array:
	var count := int(match_spec["civilians"])
	if count < 0:
		count = DISTRICT_CIVILIANS if handle.district != null else 0
	if count == 0:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(match_spec["seed"]) ^ CIVILIAN_SEED_SALT
	var taken: Array = [] if handle.human == null else [handle.human.node.global_position]
	var door: Dictionary = MATCH_SPAWNER.front_door(
		_front_opening(handle.openings),
		handle.rooms,
	)
	var site := _site_of(handle)
	var ground := _walking_ground(site)
	spawner.shut_in = func(at: Vector2) -> bool: return CIVILIAN_CONTROLLER.shut_in(ground, at)
	spawner.spawn_civilians(site, count, rng, door, taken)
	_dress_civilians(spawner.civilians, rng)
	_bind(spawner.civilians, ground, rng.randi())
	return spawner.civilians


## Dress each of `civilians` from `rng`: one of the civilians' styles (`styles_of`) with a look
## seed of its own, in the plain clothes of `LoadoutConfig.default_outfit` (no armour).
static func _dress_civilians(civilians: Array, rng: RandomNumberGenerator) -> void:
	var looks := styles_of(CIVILIAN_FACTION)
	for civilian: Node in civilians:
		var drawn := _drawn_style(rng, CharacterStyleConfig.default_style, looks, true)
		civilian.wardrobe.set_style(drawn["look"], drawn["seed"])
		civilian.wardrobe.outfit.set_ids(LoadoutConfig.default_outfit)


## The placement helper (`match_spawner.gd`) for the staged match `handle`, with `match_spec`'s
## clearances.
static func _spawner_for(handle: MatchHandle, match_spec: Dictionary) -> RefCounted:
	var spawner = MATCH_SPAWNER.new()
	spawner.handle = handle
	spawner.spawn_clearance = float(match_spec["spawn_clearance"])
	spawner.invader_margin = float(match_spec["invader_margin"])
	return spawner


## What stands under the match's world and holds its house: the district, or the lone house.
static func _site_of(handle: MatchHandle) -> Node2D:
	return handle.district if handle.district != null else handle.house


## Place both sides of `match_spec` through `spawner` from `rng` (`_place_side`: a side with `at`
## points at those): the defenders each in a random room, then the invader team beside the front
## entrance of `handle`'s house, round its human when it invades.
static func _place_sides(
	spawner: RefCounted,
	match_spec: Dictionary,
	handle: MatchHandle,
	rng: RandomNumberGenerator,
) -> void:
	_place_side(
		spawner,
		match_spec["defenders"],
		MATCH_SPAWNER.DEFENDER_SCENE,
		"Defender",
		func(count: int) -> void:
			for i in count:
				spawner.spawn_defender(handle.rooms, rng, i),
	)
	_place_side(
		spawner,
		match_spec["invaders"],
		MATCH_SPAWNER.INVADER_SCENE,
		"Invader",
		func(count: int) -> void:
			spawner.spawn_invader_team(
				handle.rooms,
				rng,
				count,
				_front_opening(handle.openings),
				_start_of(handle.human) if _invading(handle.human) else Vector2.INF,
			),
	)


## The squads over the match handle's `combatants` and human (`squads_over`: the human's stack
## radio, one squad per side and the squad-leaders overlay, shown as `match_spec`'s `overlays`
## says); then every other debug overlay but the navigation holes (the stage's) started as the
## `overlays` say (`set_overlay`: a flag it does not name off).
static func _finish(handle: MatchHandle, match_spec: Dictionary) -> void:
	var overlays: Dictionary = match_spec["overlays"]
	var squads_spec := SquadsSpec.new()
	squads_spec.members = handle.combatants
	squads_spec.openings = handle.openings
	squads_spec.rooms = handle.rooms
	squads_spec.human = handle.human
	squads_over(handle, squads_spec, bool(overlays.get(OVERLAY_REGISTRY.LEADERS, false)))
	for flag in OVERLAY_REGISTRY.defaults():
		if flag != OVERLAY_REGISTRY.NAV_HOLES and flag != OVERLAY_REGISTRY.LEADERS:
			var on := bool(overlays.get(flag, false))
			set_overlay(handle, flag, on, OVERLAY_REGISTRY.SCOPE_ALL)


## Place the side `side` (the spec's `defenders` / `invaders`) through `spawner`: at its `at`
## points, each a `scene` named from `base` (`npc_name`), or, when it names none, its `count` by the
## side's own rule, `place` (called with the count).
static func _place_side(
	spawner: RefCounted,
	side: Dictionary,
	scene: PackedScene,
	base: String,
	place: Callable,
) -> void:
	var at: Array = side.get("at", [])
	if at.is_empty():
		place.call(int(side.get("count", 0)))
	for i in at.size():
		spawner.add_npc(scene, spawner.npc_name(base, i), at[i])


## Start the match's human, when it invades and names no start, `step` px out of the house's front
## door along the way out of its room: its `at` becomes that point. Nothing with no front door, a
## `step` of 0 or a human who starts elsewhere.
static func _step_out_front(handle: MatchHandle, step: float) -> void:
	var human := handle.human
	if step <= 0.0 or not _invading(human) or human.at != Vector2.INF:
		return
	var door: Dictionary = MATCH_SPAWNER.front_door(
		_front_opening(handle.openings),
		handle.rooms,
	)
	if not door.is_empty():
		human.at = (door["pos"] as Vector2) + (door["out"] as Vector2) * step


## The world point of the front entrance among `openings` (`WorldGen.get_openings`), or ZERO when
## the house has none.
static func _front_entrance(openings: Array) -> Vector2:
	return _front_opening(openings).get("pos", Vector2.ZERO)


## The opening of the front entrance among `openings` (`WorldGen.get_openings`: `{ pos, width,
## front, exit, rooms, outward }`), or `{}` when the house has none.
static func _front_opening(openings: Array) -> Dictionary:
	for o: Dictionary in openings:
		if o.get("front", false):
			return o
	return {}


## Where an NPC of `faction` heads first while outside every room (`bind_npc`'s `entry_point`): an
## invader the front entrance among `openings` (`_front_entrance`), a defender nowhere (ZERO).
static func _entry_point_for(faction: Variant, openings: Array) -> Vector2:
	return Vector2.ZERO if faction == DEFENDER_FACTION else _front_entrance(openings)


## Arm `characters` (the match's combatants, the human included) with their side's loadout from
## `match_spec` (`defenders` / `invaders` `loadout`, by each one's faction) through
## `LoadoutConfig.apply`: the chosen gun with its magazine and spares, or for "random" one gun drawn
## per character, its grenades and its outfit; and style each as it is armed (`style`). The guns are
## drawn from an RNG seeded with the spec's `seed` XOR `LOADOUT_SEED_SALT`, so a pinned seed pins
## them without shifting the placement.
static func arm(characters: Array, match_spec: Dictionary) -> void:
	match_spec = spec(match_spec)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(match_spec["seed"]) ^ LOADOUT_SEED_SALT
	var styles := style(characters, match_spec)
	for i in characters.size():
		var character: Node = characters[i]
		var defending: bool = character.get("faction") == DEFENDER_FACTION
		var side: Dictionary = match_spec["defenders" if defending else "invaders"]
		var gun := LoadoutConfig.apply(character, side["loadout"], rng, styles[i])
		if gun != &"":
			GameLog.say(
				"%s is armed with the %s" % [character.name, character.inventory.item_name()],
			)


## How each of `characters` is drawn (`docs/outfits.md`, styles), one `LoadoutConfig.apply` style
## each (`{ look, seed, weapon, rank? }`), from an RNG seeded with the spec's `seed` XOR
## `STYLE_SEED_SALT` (so the styles never shift the guns): its first draw is the match's police
## unit, one of the invaders' styles, worn by every invader, the human invader too, the first of
## them its lead (rank 2) and the second its sergeant (1), the rest troopers (0); each defender, the
## human defender too, draws one of the defenders' styles; then each draws a look seed and one of
## its style's weapon styles. A human invader who leads (the spec's `human.lead`) is the unit's lead
## instead, and the NPC invaders are ranked from the sergeant down; the draws are the same.
static func style(characters: Array, match_spec: Dictionary) -> Array:
	match_spec = spec(match_spec)
	var looks := RandomNumberGenerator.new()
	looks.seed = int(match_spec["seed"]) ^ STYLE_SEED_SALT
	var units := styles_of(INVADER_FACTION)
	var crews := styles_of(DEFENDER_FACTION)
	var unit: StringName = (units[looks.randi() % units.size()]
			if not units.is_empty()
			else CharacterStyleConfig.default_style)
	var lead := _leading_invader(characters, match_spec)
	# The unit's first is its lead, the next its sergeant, the rest troopers.
	var rank := 1 if lead != null else 2
	var out: Array = []
	for character in characters:
		var defending: bool = character.get("faction") == DEFENDER_FACTION
		var drawn := _drawn_style(looks, unit, crews, defending)
		if not defending and lead != null and character == lead:
			drawn["rank"] = 2
		elif not defending:
			drawn["rank"] = rank
			rank = maxi(rank - 1, 0)
		out.append(drawn)
	return out


## The spec's human when it leads the unit (`human.lead`, an invader among `characters`), else null.
static func _leading_invader(characters: Array, match_spec: Dictionary) -> Node:
	var human := _human_of(match_spec)
	if (human != null
			and human.lead
			and characters.has(human.node)
			and human.node.get("faction") == INVADER_FACTION):
		return human.node
	return null


## One character's style drawn from `looks`: the unit's `unit` look, or for a `defending` one one of
## the `crews` looks (when there are any); then its look seed and one of that look's weapon styles.
## `{ look, seed, weapon }`.
static func _drawn_style(
	looks: RandomNumberGenerator,
	unit: StringName,
	crews: Array[StringName],
	defending: bool,
) -> Dictionary:
	var look: StringName = unit
	if defending and not crews.is_empty():
		look = crews[looks.randi() % crews.size()]
	var weapons: Array = CharacterStyleConfig.styles[look].get("weapons", [&"police"])
	return {
		"look": look,
		"seed": looks.randi(),
		"weapon": weapons[looks.randi() % weapons.size()],
	}


## The styles (`CharacterStyleConfig.styles` keys) of the side `faction` fights on, in table order;
## a side with none of its own wears another's (`CharacterStyleConfig.borrowed_looks`).
static func styles_of(faction: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var side: StringName = CharacterStyleConfig.borrowed_looks.get(faction, faction)
	for key: StringName in CharacterStyleConfig.styles:
		if CharacterStyleConfig.styles[key].get("side", &"") == side:
			out.append(key)
	return out


## One squad per side over `squads_spec`'s `members` (in spawn order), the house's `openings` and
## `rooms`, under `world`, each member handed its own (`bind_squad`; `docs/leadership.md` LD3): the
## leader by the squad's rule (rank, then spawn order), so after `arm` has ranked the unit; the
## human's side is led by the human when its `human` (the spec's `{ node, side, lead }`) says it
## leads. The human is handed its squad through `stack`, its stack radio, with `own_claims` on the
## invaders' side only (D29), and the defenders' squad runs the ambush rule (`ambush_attacks`,
## `squad_ambush.gd`). Each squad keeps its members' claims `claim_ttl` s, or, at
## `CLAIM_TTL_OF_NPCS`, as long as the side's NPCs keep a callout (`callout_ttl_of`). Returns the
## squads by faction.
static func build_squads(world: Node, squads_spec: SquadsSpec, stack: Node = null) -> Dictionary:
	var squads := {}
	var human := squads_spec.human
	var human_node: Node = _node_of(human)
	for faction in [DEFENDER_FACTION, INVADER_FACTION]:
		var members: Array = squads_spec.members.filter(
			func(c): return is_instance_valid(c) and c.get("faction") == faction,
		)
		if members.is_empty():
			continue
		var squad: Node = SQUAD.new()
		squad.name = "Squad_%s" % faction
		world.add_child(squad)
		var roster := SquadRoster.new()
		roster.faction = faction
		roster.members = members
		roster.human = (human_node
				if human_node != null and human.lead and members.has(human_node)
				else null)
		var ttl := squads_spec.claim_ttl
		roster.claim_ttl = ttl if ttl >= 0.0 else callout_ttl_of(members)
		roster.ambush_attacks = faction == DEFENDER_FACTION
		squad.setup(roster, squads_spec.openings, squads_spec.rooms)
		for member in members:
			bind_squad(
				member,
				squad,
				stack if stack != null and member == human_node else null,
				faction == INVADER_FACTION,
			)
		squads[faction] = squad
	return squads


## The squad-leaders debug overlay (`docs/leadership.md` LD12) of the squads `squads` (by faction,
## as `build_squads` returns them) under `world`: a `LeaderOverlay` watching every squad's `view()`,
## hidden until `set_overlay` shows it. Returned, for the match handle's `leader_overlay`.
static func _build_leader_overlay(world: Node, squads: Dictionary) -> Node2D:
	var overlay: Node2D = LEADER_OVERLAY.new()
	overlay.name = "LeaderOverlay"
	world.add_child(overlay)
	overlay.watch(squads.values().map(func(squad): return squad.view))
	return overlay


## Turn the debug overlay `flag` (an `OverlayRegistry` row) on or off on the match `handle` (null:
## no match, so only `extra`): the navigation holes on its `nav_debug` (redrawn, since a paused
## overlay's own `_process` may not run), the squad leaders on its `leader_overlay` (a world with no
## squads has none: nothing happens), and any NPC's own overlay on each NPC among its `combatants`
## and `extra` (the caller's own, beside the match's) by the rule of `apply_overlays`, on the NPCs
## of `scope` only: the rest stay off. The performance flag is the caller's own overlay: nothing
## here.
static func set_overlay(
	handle: MatchHandle,
	flag: String,
	on: bool,
	scope: String,
	extra: Array = [],
) -> void:
	if flag == OVERLAY_REGISTRY.NAV_HOLES:
		if handle != null and is_instance_valid(handle.nav_debug):
			handle.nav_debug.show_holes = on
			handle.nav_debug.queue_redraw()
	elif flag == OVERLAY_REGISTRY.LEADERS:
		if handle != null and is_instance_valid(handle.leader_overlay):
			handle.leader_overlay.show_leaders = on
	elif not OVERLAY_REGISTRY.is_global(flag):
		apply_overlays(_npcs_of(handle, extra), { flag: on }, scope)


## Show the per-NPC overlays `flags` (`{ show_<x>: bool }`) on the NPCs of `scope` only
## (`OverlayRegistry.SCOPES`: `all`, `defenders` or `invaders`) among the match `handle`'s
## `combatants` and `extra`, and every other NPC's off, at once (a paused overlay is redrawn by
## `apply`). The scope is the caller's to keep and to hand to later `set_overlay`s.
static func set_overlay_scope(
	handle: MatchHandle,
	flags: Dictionary,
	scope: String,
	extra: Array = [],
) -> void:
	apply_overlays(_npcs_of(handle, extra), flags, scope)


## Apply the per-NPC overlay `flags` (`{ show_<x>: bool }`) to each of `npcs` by the scope rule: as
## given to one in `scope` (`OverlayRegistry.in_scope`), all off to one that is not, and nothing at
## all to a character with no AI controller (the human) or one freed. The one gate every router goes
## through.
static func apply_overlays(npcs: Array, flags: Dictionary, scope: String) -> void:
	for npc: Variant in npcs:
		if not is_instance_valid(npc) or _controller_of(npc) == null:
			continue
		var shown := flags
		if not OVERLAY_REGISTRY.in_scope(npc, scope):
			shown = {}
			for flag: String in flags:
				shown[flag] = false
		OVERLAY_REGISTRY.apply(npc, shown)


## Build the world stage of a match under `world`, the node everything the match builds lives under,
## from `match_spec` (`seed`, `plan`, `entrance`, `house`, `wait_nav`, and `overlays` for the holes
## overlay's start). With no `house` it generates one (`WorldGen.generate` from the spec's `seed`,
## `plan` and front `entrance`); a caller that built its own (a hand-laid layout or an arena, its
## objects already placed so the bake carves them) names it, and it is moved under `world` when it
## stands elsewhere. Then the nav map (`NavBuilder.build`), its holes overlay and its re-baker.
## `world` is also registered as the match's world (`WorldRng`, 11: its random stream seeded by
## `seed`, its characters' spawn order). With `wait_nav` the world is stepped two physics frames
## (the walls' twins go live on a step), then until `NavBuilder.ready` holds on the planning map and
## on the steering map, so an NPC placed afterwards never plans or walks on a map still showing
## another navmesh (at most `NAV_SYNC_MS` of real time; an error past it). The stage lights nothing:
## the 3D view does (interface 20). A coroutine: await it. Returns the match handle with `world`,
## `house`, `rooms`, `site_rooms`, `openings`, `nav_debug`, `twins` and, when the world is a
## district, `district`; or null when `world` was freed during the wait (the match torn down).
static func stage(match_spec: Dictionary, world: Node2D) -> MatchHandle:
	match_spec = spec(match_spec)
	WorldRng.register(world, int(match_spec["seed"]))
	var site := _build_site(match_spec, world)
	var root: Node2D = site["root"]
	var handle := MatchHandle.new()
	handle.world = world
	handle.house = site["house"]
	handle.district = root if root != handle.house else null
	handle.rooms = WorldGen.get_rooms(handle.house)
	handle.site_rooms = site["site_rooms"]
	# Before the nav bake: it reads the twins, not the 2D colliders.
	handle.twins = _twin_space(world)
	var nav_region := NavBuilder.build(
		root,
		handle.site_rooms,
		world,
		NavBuilder.AGENT_RADIUS,
		site["bounds"],
	)
	if handle.district != null and nav_region != null:
		# A district plans in the building the match is fought in, on a small map of its own.
		NavBuilder.plan_ring(nav_region, root, handle.rooms)
	handle.nav_debug = NAV_DEBUG.new()
	handle.nav_debug.name = "NavDebug"
	world.add_child(handle.nav_debug)
	handle.nav_debug.setup(root)
	var holes := bool((match_spec["overlays"] as Dictionary).get(OVERLAY_REGISTRY.NAV_HOLES, false))
	set_overlay(handle, OVERLAY_REGISTRY.NAV_HOLES, holes, OVERLAY_REGISTRY.SCOPE_ALL)
	var nav_updater := _rebaker(world, nav_region, root, handle.site_rooms, handle.nav_debug)
	await _settle(match_spec, world, nav_updater)
	if not is_instance_valid(world):
		return null
	handle.openings = WorldGen.get_openings(handle.house)
	return handle


## The re-baker that keeps `world`'s navmesh in step with shoved furniture and refreshes the
## `nav_debug` overlay, set up over `nav_region` and not yet ticking (`_settle` starts it).
static func _rebaker(
	world: Node2D,
	nav_region: NavigationRegion3D,
	root: Node2D,
	site_rooms: Array,
	nav_debug: Node2D,
) -> Node:
	var nav_updater: Node = NAV_UPDATER.new()
	nav_updater.name = "NavUpdater"
	world.add_child(nav_updater)
	nav_updater.setup(nav_region, root, site_rooms, nav_debug)
	return nav_updater


## With `wait_nav`, wait until `world`'s navigation maps answer (`_wait_nav`); then start its
## re-baker's ticks. That is the frame the match's bodies are placed on, a continuation of a physics
## step's signal whatever point of a frame the stage began at, so the ticks fall the same against
## the fight in every run (`NavUpdater.start`). Without `wait_nav` they start at once, in the phase
## the stage began in.
static func _settle(match_spec: Dictionary, world: Node2D, nav_updater: Node) -> void:
	if bool(match_spec["wait_nav"]):
		await _wait_nav(world)
	if is_instance_valid(world):
		nav_updater.start()


## The twin space of `world` (`TwinSpace`, interface 29): a 3D twin of every solid body under it,
## built by each domain's own hook (Objects' walls, doors, floors and furniture, Vehicles', the
## characters'), kept in step with the 2D bodies, and watching for the ones that join (the vehicles
## and characters a test or a match places later). Built here, so a match and a test world both
## have one, headless too.
static func _twin_space(world: Node2D) -> TwinSpace:
	var twins := TwinSpace.new()
	ObjectTwins.register(twins)
	VehicleTwins.register(twins)
	CharacterTwin.register(twins)
	world.add_child(twins)
	twins.watch(world)
	return twins


## What `stage` builds the world on, under `world`: the spec's `house` moved under `world` when it
## stands elsewhere, else a generated downtown district (`WorldGen.generate_district` from the
## spec's `seed`, `plan` and front `entrance`). `{ house, root, site_rooms, bounds }`: `house` the
## building the match is fought over (the district's centre tower), `root` the node the nav bake
## parses (the district, or the house itself), `site_rooms` every room that map covers (all the
## district's towers', world space) and `bounds` the walkable rect it must cover (the streets out
## to the shells; an empty Rect2 for a house, whose map is its rooms and a ring round them).
static func _build_site(match_spec: Dictionary, world: Node2D) -> Dictionary:
	var house: Node2D = match_spec["house"]
	if house != null:
		if house.get_parent() == null:
			world.add_child(house)
		elif house.get_parent() != world:
			house.reparent(world, true)
		return {
			"house": house,
			"root": house,
			"site_rooms": WorldGen.get_rooms(house),
			"bounds": Rect2(),
		}
	var district := WorldGen.generate_district(
		int(match_spec["seed"]),
		String(match_spec["plan"]),
		match_spec["entrance"],
		world,
	)
	return {
		"house": WorldGen.house_of(district),
		"root": district,
		"site_rooms": WorldGen.district_rooms(district),
		"bounds": WorldGen.district_bounds(district),
	}


## Step `world` two physics frames, then until its navigation map and the steering map that goes
## with it (`NavBuilder.steering_map`, when it has one) are `NavBuilder.ready`, at most
## `NAV_SYNC_MS` of real time. Ends early when `world` leaves the tree or is freed.
static func _wait_nav(world: Node2D) -> void:
	for i in 2:
		if not (is_instance_valid(world) and world.is_inside_tree()):
			return
		await world.get_tree().physics_frame
	var deadline := Time.get_ticks_msec() + NAV_SYNC_MS
	while is_instance_valid(world) and world.is_inside_tree():
		var map: RID = NavWorld.map_of(world)
		var steering := NavBuilder.steering_map(map)
		if NavBuilder.ready(map) and (not steering.is_valid() or NavBuilder.ready(steering)):
			return
		if Time.get_ticks_msec() > deadline:
			push_error("MatchBuilder: the navigation maps did not take in the house within %d ms"
					% NAV_SYNC_MS)
			return
		await world.get_tree().physics_frame


## The squads of the match `handle` over `squads_spec` (its `members`, a match's characters in
## spawn order after `arm` has ranked them, and the house's `openings` and `rooms`): its `human`
## (leading its side when it says `lead`; null: none) first handed its stack radio (`bind_player`),
## then one squad per side under the handle's `world` (`build_squads`, each keeping its members'
## claims `claim_ttl` s, or, at `CLAIM_TTL_OF_NPCS`, as long as its NPCs keep a callout) and the
## squad-leaders overlay over them (`_build_leader_overlay`), shown when `leaders`. Fills the
## handle's `squads`, `player_stack` (null with no human) and `leader_overlay`. `populate` ends with
## it, and the Testing world builds the squads a test declares through it.
static func squads_over(handle: MatchHandle, squads_spec: SquadsSpec, leaders := false) -> void:
	var human_node := _node_of(squads_spec.human)
	handle.player_stack = (bind_player(human_node, squads_spec.rooms, squads_spec.openings)
			if human_node != null
			else null)
	handle.squads = build_squads(handle.world, squads_spec, handle.player_stack)
	handle.leader_overlay = _build_leader_overlay(handle.world, handle.squads)
	set_overlay(handle, OVERLAY_REGISTRY.LEADERS, leaders, OVERLAY_REGISTRY.SCOPE_ALL)


## Bring `character` into the match `handle` at `at` (world space): the one way an NPC is placed,
## bound and added. It is positioned first (a body added at the world origin and moved afterwards
## overlaps whatever stands there for a moment, and the physics launches that piece, or the NPC,
## across the map), then handed the house (`bind_npc`, with `_entry_point_for` its faction), then
## added under the match's `world`, so its first tick already knows the house. A character with no
## AI controller is only placed and added.
static func enter(handle: MatchHandle, character: Node2D, at: Vector2) -> void:
	character.position = handle.world.to_local(at)
	var entry_point := _entry_point_for(character.get("faction"), handle.openings)
	bind_npc(character, handle.rooms, handle.openings, entry_point)
	handle.world.add_child(character)


## Hand an NPC's controller the house: its `rooms` (world-space rects), its `openings` (the
## doorways, for tactical entry) and, when given, an `entry_point` it heads for first while outside
## every room. Called BEFORE the NPC joins the tree, so its first tick already knows them; the
## controller is found by the group `npc_controllers` (interface 7), authored on the scene so it
## holds before the tree. An NPC with no such child is left alone.
static func bind_npc(
	npc: Node,
	rooms: Array,
	openings: Array,
	entry_point := Vector2.ZERO,
) -> void:
	var brain := _controller_of(npc)
	if brain == null:
		return
	brain.rooms = rooms
	brain.openings = openings
	if entry_point != Vector2.ZERO:
		brain.entry_point = entry_point


## Hand a member its side's squad (`ai/team/squad.gd`, `docs/leadership.md` LD3), as `bind_npc`
## hands it the house: an NPC's controller's `squad`, found by the same contract, and the human's
## `stack`, the stack radio `bind_player` returned for it (its `squad`, LD17), with `own_claims`
## (LD24, D29: true for the invaders' side only, whose leader's own claim at a doorway rallies the
## team).
static func bind_squad(npc: Node, squad: Node, stack: Node = null, own_claims := false) -> void:
	if stack != null and "squad" in stack:
		stack.squad = squad
		stack.own_claims = own_claims
	var brain := _controller_of(npc)
	if brain != null:
		brain.squad = squad


## How long the NPCs among `members` keep a callout they heard: the `tuning.radio.callout_ttl` of
## the first one's controller (0 with no NPC among them). Handed to the side's squad
## (`Squad.setup`), which keeps its members' entry claims as long.
static func callout_ttl_of(members: Array) -> float:
	for m in members:
		if not (m is Node and is_instance_valid(m)):
			continue
		var brain := _controller_of(m)
		if brain != null:
			return float(brain.tuning.radio.callout_ttl)
	return 0.0


## Give the human the stack radio, as `bind_npc` hands an NPC its doorways: a `PlayerStack` child of
## `player` that knows the house's `rooms` and `openings`. Returned, for the stack markers to watch.
static func bind_player(player: Node, rooms: Array, openings: Array) -> Node:
	return PLAYER_STACK.attach(player, rooms, openings)


## Put the match's human in the staged match `handle` on its side: that side's faction (so its NPCs
## treat it as an ally) and its start: its `at` when given (not INF), else for a defender a clear
## spot in a random room drawn from `rng` through `spawner` (an invader starts where it stands). It
## is moved under the match's world, keeping where it stands, just above the district (the house, in
## a lone-house match) so the draw order stays house < human < NPCs.
static func _join(handle: MatchHandle, spawner: RefCounted, rng: RandomNumberGenerator) -> void:
	var human := handle.human
	var node := human.node
	var invading := _invading(human)
	node.set("faction", INVADER_FACTION if invading else DEFENDER_FACTION)
	if human.at != Vector2.INF:
		node.global_position = human.at
	elif not invading and not handle.rooms.is_empty():
		var room: Dictionary = handle.rooms[rng.randi() % handle.rooms.size()]
		node.global_position = spawner.clear_spot(room["rect"], rng)
	var world := handle.world
	if node.get_parent() != world:
		node.reparent(world, true)
	# Just above what stands under the world.
	world.move_child(node, _site_of(handle).get_index() + 1)


## Whether there is a `human` and it joins the invaders.
static func _invading(human: MatchHuman) -> bool:
	return human != null and human.side != &"defender"


## The match spec's `human` as a `MatchHuman`, the one reading of it: null when it names none (or
## its node was freed, or is no `Node2D`); `at` stays INF when it names no start.
static func _human_of(match_spec: Dictionary) -> MatchHuman:
	var given: Variant = match_spec.get("human")
	var named: Dictionary = given if given is Dictionary else {}
	var node: Variant = named.get("node")
	if not (is_instance_valid(node) and node is Node2D):
		return null
	var human := MatchHuman.new()
	human.node = node
	human.side = StringName(named.get("side", &"defender"))
	human.lead = bool(named.get("lead", false))
	var at: Variant = named.get("at")
	if at is Vector2:
		human.at = at
	return human


## The character of `human`, or null when there is none (or it was freed).
static func _node_of(human: MatchHuman) -> Node2D:
	return human.node if human != null and is_instance_valid(human.node) else null


## Where the `human` starts: its `at`, else where it stands.
static func _start_of(human: MatchHuman) -> Vector2:
	return human.at if human.at != Vector2.INF else human.node.global_position


## The characters an overlay reaches: the match `handle`'s `combatants` (none with no handle) and
## the caller's `extra`.
static func _npcs_of(handle: MatchHandle, extra: Array) -> Array:
	return extra if handle == null else handle.combatants + extra


## The controller of `npc` (interface 7): its child in the group `npc_controllers`, else null.
static func _controller_of(npc: Node) -> Node:
	for child in npc.get_children():
		if child.is_in_group(&"npc_controllers"):
			return child
	return null
