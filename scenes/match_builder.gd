class_name MatchBuilder
extends RefCounted
## Composition-root module (beside `main.gd` and `match_spawner.gd`): builds a match for Main and
## for the Testing domain's world alike, so both compose one the same way. A match spec goes in (a
## plain dict `spec` fills with defaults: the house's `seed` / `plan` / `entrance`, or a `house`
## already built, each side's `count`, `loadout` and optional `at`, the `human`, `wait_nav`,
## `spawn_clearance`, `invader_margin`, `overlays`) and a match handle comes out (`MatchHandle`).
## `build` is its two stages: `stage`, the world stage (the house and its nav, `NavWorld`,
## interface 9, started, when asked, once its maps answer with this house; the 3D view lights the
## world, not the stage), and `populate` (each side placed through the match spawner, the human
## joined, the civilians brought in by `MatchCivilians.populate`, everyone armed, styled and ranked,
## one squad per side and the squad-leaders overlay over them, `squads_over`). `enter` is the one
## way an NPC comes into a match: placed, handed the site (the controller's `enter_site`) and only
## then added to the tree. The AI is handed facts and no property of it is written here: what each
## side does is its own (`Squads.build`, `SquadSides`).
## `set_overlay` is the one rule a debug overlay's toggle reaches a match by (interface 22).
## `spec_from_setup` reads the setup window's choices into a spec, `random_spec` draws an endless
## run's next one.
## Like `main.gd` it knows the domains it wires; nothing in them knows it.

## NPC placement for one match (where defenders and invaders start; see match_spawner.gd).
const MATCH_SPAWNER := preload("res://scenes/match_spawner.gd")
## The spec's `civilians` that stands for as many as the world has:
## `MatchCivilians.DISTRICT_CIVILIANS` in a district, none in a lone house (any negative value). A
## count the spec names is placed in either.
const CIVILIANS_BY_WORLD := -1
## Salt mixed into the house seed for the loadout draws, so picking guns never shifts the NPC
## placement that the house seed already pins ("LOAD").
const LOADOUT_SEED_SALT := 0x4c4f4144
## Salt mixed into the house seed for the style draws, so styling the crews never shifts the guns or
## the placement ("LOOK").
const STYLE_SEED_SALT := 0x4c4f4f4b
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
## The debug overlay table (UI): the flags `overlays` and `set_overlay` name.
const OVERLAY_REGISTRY := preload("res://scenes/ui/overlays/overlay_registry.gd")
## The squad-leaders debug overlay (UI, `docs/leadership.md` LD12): a crown over each side's leader.
const LEADER_OVERLAY := preload("res://scenes/ui/overlays/leader_overlay.gd")
## The keys of a side's loadout the setup window chooses (its per-side config, beside `count`).
const SETUP_LOADOUT_KEYS := ["weapon", "magazine", "spares", "stuns", "frags", "outfit"]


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
## `vehicles` (how many vehicles are parked in the district's bays, `MatchVehicles`; 0),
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
		"vehicles": 0,
		"wait_nav": true,
		"spawn_clearance": MATCH_SPAWNER.CLEARANCE,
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
## by `enter`; the human joined to its side (its faction, and its start: the spec's `human.at`, else
## for a defender a clear spot in a random room) under the world, just above the house; the
## civilians stood on the sidewalks outside, dressed and set walking (`MatchCivilians.populate`);
## everyone armed, styled and ranked (`arm`); the squads over them (`squads_over`: the human's stack
## radio, one squad per side and the squad-leaders overlay, shown as the spec's `overlays` says);
## every other debug overlay but the navigation holes (the stage's) started as the spec's `overlays`
## says (`set_overlay`: a flag it does not name off). Placement draws from one RNG seeded with the
## spec's `seed`, so a pinned seed pins the match. The human is watched last (`PlayerView.watch`,
## interface 25: the view of what it sees, drawn for the player; none without a human, nor while
## `VisionConfig.enabled` is off). Fills and returns `handle`: `human` (the spec's, null with none),
## `combatants` (every character in the match in spawn order, the human last), `crowd` (its
## civilians never among the combatants, nor armed, styled with a side or in a squad), `squads`,
## `player_stack`, `leader_overlay` and `view`. Null for a handle torn down (null, or its world
## freed).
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
	handle.combatants = combatants
	MatchCivilians.populate(
		handle,
		int(match_spec["civilians"]),
		int(match_spec["seed"]),
		[],
		float(match_spec["spawn_clearance"]),
	)
	arm(combatants, match_spec)
	_finish(handle, match_spec)
	handle.view = (null if handle.human == null
			else PlayerView.watch(handle.world, handle.human.node))
	return handle


## The placement helper (`match_spawner.gd`) for the staged match `handle`, with `match_spec`'s
## clearances.
static func _spawner_for(handle: MatchHandle, match_spec: Dictionary) -> RefCounted:
	var spawner = MATCH_SPAWNER.new()
	spawner.handle = handle
	spawner.spawn_clearance = float(match_spec["spawn_clearance"])
	spawner.invader_margin = float(match_spec["invader_margin"])
	return spawner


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
		NpcScenes.DEFENDER,
		"Defender",
		func(count: int) -> void: spawner.spawn_defenders(handle.rooms, rng, count),
	)
	_place_side(
		spawner,
		match_spec["invaders"],
		NpcScenes.INVADER,
		"Invader",
		func(count: int) -> void:
			spawner.spawn_invader_team(
				handle.rooms,
				rng,
				count,
				MATCH_SPAWNER.front_opening(handle.doorways.openings()),
				_start_of(handle.human) if _invading(handle.human) else Vector2.INF,
			),
	)


## The squads over the match handle's `combatants` and human (`squads_over`: the human's stack
## radio, one squad per side and the squad-leaders overlay, shown as `match_spec`'s `overlays`
## says); then every other debug overlay but the navigation holes (the stage's) started as the
## `overlays` say (`set_overlay`: a flag it does not name off).
static func _finish(handle: MatchHandle, match_spec: Dictionary) -> void:
	var overlays: Dictionary = match_spec["overlays"]
	var leaders := bool(overlays.get(OVERLAY_REGISTRY.LEADERS, false))
	squads_over(handle, handle.combatants, handle.human, leaders)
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
## `step` of 0 or a human who starts elsewhere. Its join moves it off a parked vehicle there.
static func _step_out_front(handle: MatchHandle, step: float) -> void:
	var human := handle.human
	if step <= 0.0 or not _invading(human) or human.at != Vector2.INF:
		return
	var door: Dictionary = MATCH_SPAWNER.front_door(
		MATCH_SPAWNER.front_opening(handle.doorways.openings()),
		handle.rooms,
	)
	if not door.is_empty():
		human.at = (door["pos"] as Vector2) + (door["out"] as Vector2) * step
		human.stepped_out = true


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
		var defending: bool = character.get("faction") == Factions.HOUSEHOLD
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
	var units := styles_of(Factions.INVADER)
	var crews := styles_of(Factions.HOUSEHOLD)
	var unit: StringName = (units[looks.randi() % units.size()]
			if not units.is_empty()
			else CharacterStyleConfig.default_style)
	var lead := _leading_invader(characters, match_spec)
	# The unit's first is its lead, the next its sergeant, the rest troopers.
	var rank := 1 if lead != null else 2
	var out: Array = []
	for character in characters:
		var defending: bool = character.get("faction") == Factions.HOUSEHOLD
		var drawn := drawn_style(looks, unit, crews, defending)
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
			and human.node.get("faction") == Factions.INVADER):
		return human.node
	return null


## One character's style drawn from `looks`: the unit's `unit` look, or for a `defending` one one of
## the `crews` looks (when there are any); then its look seed and one of that look's weapon styles.
## `{ look, seed, weapon }`. The civilians are dressed by it too (`MatchCivilians`).
static func drawn_style(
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


## The squad-leaders debug overlay (`docs/leadership.md` LD12) of the squads `squads` (by faction,
## as `Squads.build` returns them) under `world`: a `LeaderOverlay` watching every squad's `view()`,
## hidden until `set_overlay` shows it. Returned, for the match handle's `leader_overlay`.
static func _build_leader_overlay(world: Node, squads: Dictionary) -> Node2D:
	var overlay: Node2D = LEADER_OVERLAY.new()
	overlay.name = "LeaderOverlay"
	world.add_child(overlay)
	overlay.watch(squads.values().map(func(squad): return squad.view))
	return overlay


## Turn the debug overlay `flag` (an `OverlayRegistry` row) on or off on the match `handle` (null:
## no match, so only `extra`): the navigation holes on its `nav` (`NavWorld.show_holes`), the
## squad leaders on its `leader_overlay` (a world with no squads has none: nothing happens), and
## any NPC's own overlay on each NPC among its `combatants` and `extra` (the caller's own, beside
## the match's) by the rule of `apply_overlays`, on the NPCs of `scope` only: the rest stay off. The
## performance flag is the caller's own overlay: nothing here.
static func set_overlay(
	handle: MatchHandle,
	flag: String,
	on: bool,
	scope: String,
	extra: Array = [],
) -> void:
	if flag == OVERLAY_REGISTRY.NAV_HOLES:
		if handle != null and is_instance_valid(handle.nav):
			handle.nav.show_holes(on)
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
## stands elsewhere. Then its nav (`NavWorld.add`, which bakes the maps in the call), started.
## `world` is also registered as the match's world (`WorldRng`, 11: its random stream seeded by
## `seed`, its characters' spawn order). With `wait_nav` the nav's start waits until its maps are
## settled (`NavWorld.start`), so an NPC placed afterwards never plans or walks on a map still
## showing another navmesh. The stage lights nothing: the 3D view does (interface 20). A coroutine:
## await it. Returns the match handle with `world`, `house`, `rooms`, `site_rooms`, `doorways`,
## `nav`, `twins` and, when the world is a district, `district`; or null when `world` was freed
## during the wait (the match torn down).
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
	# Before the twin space watches and the nav bakes, so the first bake carves them.
	MatchVehicles.populate(world, root, int(match_spec["vehicles"]), int(match_spec["seed"]))
	# Before the nav bake: it reads the twins, not the 2D colliders.
	handle.twins = _twin_space(world)
	handle.nav = NavWorld.add(world, {
		"root": root,
		"rooms": handle.site_rooms,
		"focus": handle.rooms,
		"bounds": site["bounds"],
	})
	var holes := bool((match_spec["overlays"] as Dictionary).get(OVERLAY_REGISTRY.NAV_HOLES, false))
	set_overlay(handle, OVERLAY_REGISTRY.NAV_HOLES, holes, OVERLAY_REGISTRY.SCOPE_ALL)
	await handle.nav.start(bool(match_spec["wait_nav"]))
	if not is_instance_valid(world):
		return null
	# One per house, the object every NPC, squad and human stack in it shares.
	handle.doorways = Doorways.new(world, WorldGen.get_openings(handle.house), handle.rooms)
	return handle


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


## The squads of the match `handle` over `members` (a match's characters in spawn order, after
## `arm` has ranked them) and its house: `Squads.build` with the handle's site and the `human`
## (null: none; it leads its side when it says `lead`), each squad keeping its members' claims
## `claim_ttl` s (`Squads.CLAIM_TTL_OF_NPCS`: as long as its NPCs keep a callout), then the
## squad-leaders overlay over them (`_build_leader_overlay`), shown when `leaders`. Fills the
## handle's `squads`, `player_stack` (null with no human) and `leader_overlay`. `populate` ends with
## it, and the Testing world builds the squads a test declares through it.
static func squads_over(
	handle: MatchHandle,
	members: Array,
	human: MatchHuman,
	leaders := false,
	claim_ttl := Squads.CLAIM_TTL_OF_NPCS,
) -> void:
	var built := Squads.build(
		handle.world, members, _site_info(handle), _squad_human(human), claim_ttl,
	)
	handle.squads = built.squads
	handle.player_stack = built.player_stack
	handle.leader_overlay = _build_leader_overlay(handle.world, handle.squads)
	set_overlay(handle, OVERLAY_REGISTRY.LEADERS, leaders, OVERLAY_REGISTRY.SCOPE_ALL)


## Bring `character` into the match `handle` at `at` (world space): the one way an NPC is placed,
## handed the site and added. It is positioned first (a body added at the world origin and moved
## afterwards overlaps whatever stands there for a moment, and the physics launches that piece, or
## the NPC, across the map), then its controller takes the site (`enter_site`, `_site_info`), then
## it is added under the match's `world`, so its first tick already knows the house. A character
## with no AI controller is only placed and added.
static func enter(handle: MatchHandle, character: Node2D, at: Vector2) -> void:
	character.position = handle.world.to_local(at)
	var brain := _controller_of(character)
	if brain != null:
		brain.enter_site(_site_info(handle))
	handle.world.add_child(character)


## The facts of the match `handle`'s house as the AI takes them: its doorways and the world point of
## its front entrance (ZERO with none).
static func _site_info(handle: MatchHandle) -> SiteInfo:
	var site := SiteInfo.new()
	site.doorways = handle.doorways
	site.entrance = MATCH_SPAWNER.front_opening(handle.doorways.openings()).get("pos", Vector2.ZERO)
	return site


## Put the match's human in the staged match `handle` on its side: that side's faction (so its NPCs
## treat it as an ally) and its start: its `at` when given (not INF), else for a defender a clear
## spot in a random room drawn from `rng` through `spawner` (an invader starts where it stands). It
## is moved under the match's world, keeping where it stands, just above the district (the house, in
## a lone-house match) so the draw order stays house < human < NPCs.
static func _join(handle: MatchHandle, spawner: RefCounted, rng: RandomNumberGenerator) -> void:
	var human := handle.human
	var node := human.node
	var invading := _invading(human)
	node.set("faction", Factions.INVADER if invading else Factions.HOUSEHOLD)
	# A spot an earlier match left on the node is not read.
	node.remove_meta(MATCH_SPAWNER.BARE_SPOT)
	if human.at != Vector2.INF:
		node.set_meta(MATCH_SPAWNER.BARE_SPOT, human.at)
		if human.stepped_out:
			human.at = spawner.out_of_vehicles(human.at, handle.rooms)
		node.global_position = human.at
	elif not invading and not handle.rooms.is_empty():
		var room: Dictionary = handle.rooms[rng.randi() % handle.rooms.size()]
		spawner.drop_in(node, room["rect"], rng)
	var world := handle.world
	if node.get_parent() != world:
		node.reparent(world, true)
	# Just above what stands under the world.
	world.move_child(node, handle.site().get_index() + 1)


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


## `human` as the AI takes it, or null when there is none (or its character was freed).
static func _squad_human(human: MatchHuman) -> SquadHuman:
	var node := _node_of(human)
	if node == null:
		return null
	var out := SquadHuman.new()
	out.character = node
	out.leads = human.lead
	return out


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
