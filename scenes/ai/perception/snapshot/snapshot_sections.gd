extends RefCounted
## AI PERCEPTION sub-domain — SNAPSHOT SECTIONS. Writes the state text Von reads: the situation,
## loadout, odds, contact lines, exposure, allies, flank digest and awareness lines. A pure read of
## the event memory, the tactics geometry and the shared vocabulary; it holds no state of its own.
## `agent_snapshot.gd` calls it from `build()`.

const SnapshotVocab = preload("res://scenes/ai/perception/snapshot/snapshot_vocab.gd")
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const StackClaim = preload("res://scenes/ai/perception/stack/stack_claim.gd")
## `primary_id` with no hostile given full analysis.
const NO_PRIMARY := -1

## The shared vocabulary and tuning; see snapshot_vocab.gd.
var _v: SnapshotVocab
## The agent's event memory (read-only here); see agent_memory.gd.
var _memory: RefCounted
## The combat geometry; see agent_tactics.gd.
var _tactics: RefCounted
## The NPC's body, handed in once by `bind`.
var _character: Node


## The id of the nearest hostile given full analysis: the first of `hostiles` (nearest first) that
## `analysed` holds by id, `NO_PRIMARY` with none. The sections no hostile is bound for are framed
## round it.
static func primary_id(hostiles: Array, analysed: Dictionary) -> int:
	for h: Dictionary in hostiles:
		if analysed.has(h["id"]):
			return h["id"]
	return NO_PRIMARY


## Whether the stack of the decision of context `ctx` has a stun: the NPC carries one, or a call
## on the radio says an ally does.
static func stun_stack(ctx: Dictionary) -> bool:
	return (DecisionScope.combat_of(ctx).carried_grenades.has(&"stun")
			or ctx["callouts"].any(func(c): return int(StackClaim.decode(c).get("stuns", 0)) > 0))


## Capture the collaborators the sections read. Called once by `AgentSnapshot.setup()`.
func setup(vocab: SnapshotVocab, memory: RefCounted, tactics: RefCounted) -> void:
	_v = vocab
	_memory = memory
	_tactics = tactics


## Hand in the NPC's body. Called once by `AgentSnapshot.bind()`.
func bind(character: Node) -> void:
	_character = character


## Where the NPC is, whether it is free, what it holds and how hurt it is (`dmg`, the damage it
## has taken: the build's start read it).
func situation_text(rooms: Array, dmg: float) -> String:
	var room := HouseRooms.at(_character.global_position, rooms)
	var where := (("in the %s, inside the house" % _v.room_name(room["type"]))
			if not room.is_empty()
			else "outside the house")
	var busy := ((" You are busy: %s." % _character.use.interaction_label())
			if _character.use.is_busy()
			else "")
	return "You are %s, holding a %s.%s%s You are %s." % [
		where, _character.inventory.current_item().display_name, busy,
		_v.own_posture_text(_character.posture.stance()),
		_v.health_band(dmg),
	]


## The order the NPC's leader gave it, in one sentence Von reads at every level while it holds one
## (`docs/leadership.md` LD6; measured with tools/von_probe.py): "Your leader ordered you to defend
## the kitchen." / "... to go into the kitchen by its doorway quietly." (or "with a stun grenade
## first", "with a frag grenade first", LD14; a held stack adds " when they give the go", LD13,
## since "and wait for my go" moved a combat level's top pick; a join, the leader's own stack:
## "... by its doorway with them.", LD24, and a human leader's held rally "... with them when they
## give the go.", D38; held while its stack is: `keep_out`, the room its held stack is to enter, is
## the order's) / "... to ambush the doorway into the hall from the living room." (LD15; an
## exterior door's: "... to ambush the outside doorway of the kitchen from inside"). Empty with no
## order, so an NPC that holds none reads exactly what it read before.
func order_text(order: Dictionary, rooms: Array, keep_out: String) -> String:
	match String(order.get("kind", "")):
		"defend_room":
			return _defend_order_text(order, rooms)
		"stack":
			return _stack_order_text(order, rooms, keep_out)
		"ambush":
			return _ambush_order_text(order, rooms)
	return ""


## `order_text` of a `defend_room` order: "Your leader ordered you to defend the kitchen."; "" for a
## room it does not know.
func _defend_order_text(order: Dictionary, rooms: Array) -> String:
	var room := HouseRooms.by_key(rooms, String(order.get("room", "")))
	if room.is_empty():
		return ""
	return "Your leader ordered you to defend the %s." % _v.room_name(room["type"])


## `order_text` of a `stack` order: into the room by its doorway quietly, with a grenade first or,
## for a join, with them; a stack still held for its leader's go (`keep_out` its room: no go on the
## order nor off the radio, the leader stepping in too), a join too, adds " when they give the go".
## "" for a room it does not know.
func _stack_order_text(order: Dictionary, rooms: Array, keep_out: String) -> String:
	var into := HouseRooms.by_key(rooms, String(order.get("into", "")))
	if into.is_empty():
		return ""
	var mode := String(order["mode"])
	var held := " when they give the go" if keep_out == into["key"] else ""
	if StackClaim.is_join(order):
		# The leader's own stack (LD24): its team goes in with it.
		return ("Your leader ordered you to go into the %s by its doorway with them%s."
				% [_v.room_name(into["type"]), held])
	return "Your leader ordered you to go into the %s by its doorway %s%s." % [
		_v.room_name(into["type"]),
		"with a %s grenade first" % mode if mode != "quiet" else "quietly",
		held,
	]


## `order_text` of an `ambush` order: the doorway into the room beyond from the ordered room, or an
## exterior door's from inside. "" for a room it does not know.
func _ambush_order_text(order: Dictionary, rooms: Array) -> String:
	var room := HouseRooms.by_key(rooms, String(order.get("room", "")))
	if room.is_empty():
		return ""
	var beyond := HouseRooms.by_key(rooms, String(order.get("beyond", "")))
	if beyond.is_empty():
		return (("Your leader ordered you to ambush the outside doorway of the %s from "
				+ "inside.") % _v.room_name(room["type"]))
	return ("Your leader ordered you to ambush the doorway into the %s from the %s."
			% [_v.room_name(beyond["type"]), _v.room_name(room["type"])])


## The gun's state in the bands Von reads (never a round count): loaded, nearly empty, empty or
## being reloaded; once it runs low, whether spare magazines are carried. Then the grenades carried
## (`grenades`: the kinds, a frag first): "You carry a frag grenade and a stun grenade." Empty
## without a gun or a grenade.
func loadout_text(gun: int, ammo: int, grenades: Array = []) -> String:
	var lines: Array = []
	if ammo >= 0:
		lines.append(_gun_text(gun, ammo))
	if not grenades.is_empty():
		lines.append("You carry %s."
				% " and ".join(grenades.map(func(k): return "a %s grenade" % k)))
	return " ".join(lines)


## The gun's state, as `loadout_text` words it.
func _gun_text(gun: int, ammo: int) -> String:
	var noun := _v.gun_noun(gun)
	if _character.weapon.ammo.is_reloading():
		return "You are reloading your %s." % noun
	var spares := ("You carry spare magazines."
			if _character.weapon.ammo.spare_magazines() > 0
			else "You are out of spare magazines.")
	if ammo == 0:
		return "Your %s is empty. %s" % [noun, spares]
	if ammo <= ceili(_character.weapon.ammo.capacity(gun) * _v.tuning.context.low_ammo_fraction):
		return "Your %s is nearly empty. %s" % [noun, spares]
	return "Your %s is loaded." % noun


## Whether the NPC knows no hostile and nobody is firing at it: the only time `odds_text` reads
## its `trouble`.
func is_quiet(hostiles: Array) -> bool:
	return hostiles.is_empty() and not _memory.under_fire()


## How many hostiles the NPC knows of against which allies it has. With none known it says whether
## it is quiet or there is trouble out of sight (`trouble`: there are leads to investigate) — "All
## quiet" must not be said while gunfire is fresh, since the SEARCH situation echoes it.
func odds_text(hostiles: Array, allies: Array, callouts: Array, trouble: bool) -> String:
	var names: Array = allies.map(func(a): return a["name"])
	for c in callouts:
		if not names.has(c["name"]):
			names.append(c["name"])
	var ally_text := ", ".join(names) if not names.is_empty() else "none"
	if hostiles.is_empty():
		var lead := "All quiet so far."
		if _memory.under_fire():
			lead = "Someone you cannot see is shooting at you."
		elif trouble:
			lead = "There is trouble nearby, out of your sight."
		return "%s Allies near you: %s." % [lead, ally_text]
	var in_sight := hostiles.filter(func(c): return c["visible"]).size()
	return ("Known hostiles: %d (%d in sight). Allies near you: %s."
			% [hostiles.size(), in_sight, ally_text])


## One line per known non-ally contact (hostiles first, up to
## `tuning.context.max_contacts_in_state`).
func contacts_text(self_pos: Vector2, known: Array) -> String:
	var others: Array = known.filter(func(c): return not c["ally"] or c["hostile"])
	if others.is_empty():
		return "Nobody else is in sight or known."
	var lines: Array = []
	for c in others.slice(0, _v.tuning.context.max_contacts_in_state):
		lines.append(_contact_line(c, self_pos, known))
	return "\n".join(lines)


## The line between the NPC and hostile `t`: whether each can shoot the other, what blocks it, and
## which other hostiles can see the NPC here. `throws` are the kinds of grenade it can throw onto
## their spot ("You can throw a frag grenade onto their spot."), `held` the room they hold that the
## NPC is outside of, when that is why ("X holds the kitchen, a room you are outside of.",
## docs/grenades.md G17).
func exposure_text(
	ctx: Dictionary,
	t: Dictionary,
	a: Dictionary,
	throws: Array = [],
	held := "",
) -> String:
	var line: Dictionary = a["line"]
	var text := ""
	if line["clear"] and line["in_range"]:
		var over: String = "" if line["over"] == "" else " over the %s" % line["over"]
		text = ("You have a clear shot at %s%s from where you stand. You are exposed to their fire."
				% [t["name"], over])
	elif line["clear"]:
		text = "%s is too far to shoot. They can see you." % t["name"]
	elif line["cover"] != "":
		text = ("You are behind cover from %s (the %s): your line to them is blocked."
				% [t["name"], line["cover"]])
	else:
		text = ("A %s is between you and %s: your line to them is blocked."
				% [line["blocker"], t["name"]])
	if not throws.is_empty():
		if held != "":
			text += " %s holds the %s, a room you are outside of." % [t["name"], held]
		text += (" You can throw %s onto their spot."
				% " or ".join(throws.map(func(k): return "a %s grenade" % k)))
	if t.get("blind", false):
		text += " %s is blinded by a flash and cannot see you." % t["name"]
	if t["visible"] and _v.aim_text(t, ctx["self_pos"], []) == "aiming at you":
		text += " They are aiming at you."
	var others: Array = _tactics.exposed_to(ctx, ctx["self_pos"], ctx["hostiles"], t["id"])
	if not others.is_empty():
		text += " You are also exposed to the fire of %s." % ", ".join(others)
	return text


## Exposure when under fire from someone the NPC cannot see; with `throws` (the kinds of grenade it
## can throw where the shots came from, into room `held`, which the NPC is outside of) "The shots
## came from the kitchen, a room you are outside of. You can throw a stun grenade where the shots
## came from."
func unseen_fire_text(throws: Array = [], held := "") -> String:
	if not _memory.under_fire():
		return ""
	var text := (("You are being shot at by someone you cannot see, from the %s; you are exposed "
				+ "to their fire.") % _v.compass(_memory.under_fire_from()))
	if not throws.is_empty():
		var kinds := " or ".join(throws.map(func(k): return "a %s grenade" % k))
		text += ((" The shots came from the %s, a room you are outside of. You can throw %s where "
				+ "the shots came from.") % [held, kinds])
	return text


## The NPC's allies: where each perceived ally is — and which side of hostile `t` it holds, in `t`'s
## frame — plus what each ally last said on the radio. Empty when it knows of no ally.
func allies_text(ctx: Dictionary, t: Dictionary, a: Dictionary) -> String:
	var self_pos: Vector2 = ctx["self_pos"]
	var lines: Array = []
	for ally in ctx["allies"]:
		var parts: Array = [
			"%s (ally)" % ally["name"],
			"in sight" if ally["visible"] else "last seen %s" % _v.recency(ally["age"]),
			"%s of you, %s" % [_v.compass(ally["pos"] - self_pos), _v.where(ally)],
		]
		if not t.is_empty():
			var tpos: Vector2 = t["pos"]
			if (ally["pos"] as Vector2).distance_to(tpos) <= _v.tuning.tactics.flank_ally_radius:
				var side: String = _tactics.side_of(tpos, a["front"], ally["pos"])
				var where: String = SnapshotVocab.SIDE_WORDS[side].trim_prefix("their ")
				parts.append("on %s's %s" % [t["name"], where])
			else:
				parts.append("far from %s" % t["name"])
		parts.append(_v.move_text(ally, self_pos))
		var ally_wound := _v.wound_band(ally.get("wound_dmg", 0.0))
		if ally_wound != "":
			parts.append(ally_wound)
		lines.append(" — ".join(parts) + ".")
	for c in ctx["callouts"]:
		var status: String = c.get("status", "")
		lines.append("%s (radio, %s): %s%s." % [
			c["name"],
			_v.recency(c["age"]),
			c.get("label", "?"),
			("; " + status) if status != "" else "",
		])
	return "\n".join(lines)


## The sections re-framed around hostile `t` (geometry `a`) that need no throw: flanks and allies.
## Its exposure, which says what grenades it can throw, is written when it is first read.
func target_sections(ctx: Dictionary, t: Dictionary, a: Dictionary) -> Dictionary:
	return {
		"flanks": flanks_text(t, a),
		"allies": allies_text(ctx, t, a),
	}


## A one-line digest of hostile `t`'s flanks: which side the NPC is on and, per other side, whether
## it is open, has a shot and cover, and how long and exposed the route is.
func flanks_text(t: Dictionary, a: Dictionary) -> String:
	if a["flanks"].is_empty():
		return "Every side of %s is out of reach." % t["name"]
	var parts: Array = []
	for s in a["flanks"]:
		parts.append("%s — %s, %s, %s, %s route" % [
			SnapshotVocab.SIDE_WORDS[s["side"]], _v.side_status(s),
			"clear shot" if s["clear_shot"] else "line blocked",
			"cover" if s["cover"] != "" else "in the open",
			_v.route_text(s["route_len"], s["route_exposed"]),
		])
	return ("Flanks on %s (you are on %s): %s."
			% [t["name"], SnapshotVocab.SIDE_WORDS[a["own_side"]], "; ".join(parts)])


## Being shot at or hit (and from where), and gunfire and footsteps heard nearby (only while no
## hostile is known — in a fight it is just the fight).
func awareness_text(ctx: Dictionary, fighting: bool) -> String:
	var self_pos: Vector2 = ctx["self_pos"]
	var out: Array = []
	if _memory.under_fire():
		var uf: Dictionary = _memory.recall(&"under_fire")
		var dir := _v.compass(_memory.under_fire_from())
		out.append(("You are being hit, from the %s!"
				if uf.get("hit", false)
				else "You are under fire: shots are landing near you, from the %s!") % dir)
	for rec in _memory.recall_aged(&"heard_gunfire"):
		if not fighting and rec["age"] <= _v.tuning.context.recency_bands.y:
			out.append("Gunfire heard to the %s, %s, %s." % [
				_v.compass(rec["data"]["pos"] - self_pos),
				_v.place(ctx, rec["data"]["pos"]),
				_v.recency(rec["age"]),
			])
			break
	for rec in _memory.recall_aged(&"heard_footsteps"):
		if not fighting and rec["age"] <= _v.tuning.context.recency_bands.y:
			out.append("Footsteps heard to the %s, %s, %s." % [
				_v.compass(rec["data"]["pos"] - self_pos),
				_v.place(ctx, rec["data"]["pos"]),
				_v.recency(rec["age"]),
			])
			break
	return "\n".join(out)


## The COMBAT branch summary: the threat in one line.
func threat_summary(self_pos: Vector2, hostiles: Array) -> String:
	if hostiles.is_empty():
		if _memory.under_fire():
			return "shots from the %s" % _v.compass(_memory.under_fire_from())
		return ""
	var t: Dictionary = hostiles[0]
	var desc := "%s, %s" % [
		"in sight" if t["visible"] else "last seen %s" % _v.recency(t["age"]),
		_v.dist_band(self_pos.distance_to(t["pos"])),
	]
	var aim := _v.aim_text(t, self_pos, [])
	if aim != "":
		desc += ", " + aim
	if hostiles.size() == 1:
		return "%s: %s, holding a %s" % [t["name"], desc, t.get("item", "nothing")]
	return "%d hostiles; nearest %s: %s" % [hostiles.size(), t["name"], desc]


## A contact as Von reads it: who, hostility, sight, distance band + bearing + place, movement, aim,
## weapon and visible wounds.
func _contact_line(c: Dictionary, self_pos: Vector2, everyone: Array) -> String:
	var parts: Array = [
		"%s — %s" % [c["name"], ("HOSTILE (%s)" % c["reason"]) if c["hostile"] else "neutral"],
		"in sight" if c["visible"] else "last seen %s" % _v.recency(c["age"]),
		"%s, %s of you, %s" % [
			_v.dist_band(self_pos.distance_to(c["pos"])),
			_v.compass(c["pos"] - self_pos),
			_v.where(c),
		],
		_v.move_text(c, self_pos),
	]
	var aim := _v.aim_text(c, self_pos, everyone)
	if aim != "":
		parts.append(aim)
	# A body seen low (and only while it is in sight: the last-seen posture may be stale).
	var low := _v.contact_posture_text(c.get("posture", &"stand")) if c["visible"] else ""
	if low != "":
		parts.append(low)
	if _v.blind_text(c) != "":
		parts.append(_v.blind_text(c))
	parts.append("holding a %s" % c.get("item", "nothing"))
	if c.get("reloading", false):
		parts.append("reloading")
	var wound := _v.wound_band(c.get("wound_dmg", 0.0))
	if wound != "":
		parts.append(wound)
	return " — ".join(parts) + "."
