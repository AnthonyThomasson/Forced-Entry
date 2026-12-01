extends RefCounted
## AI PERCEPTION sub-domain — SNAPSHOT VOCABULARY. The shared words and tuning of the decision
## snapshot: the compass and flank-side names, the NPC's tuning (`NpcTuning`) its tunables are read
## from (ranges, bands, thresholds, caps), and the helpers that turn a distance, an age, a point, a
## route, a bearing or a wound into the words Von reads.
## `agent_snapshot.gd` owns one (`vocab`); the sections and option modules read it, so every
## tunable is read through one place. Everything is worded for a classifier (see
## `agent_snapshot.gd`): bands not numbers, no negations.

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const AgentSuspicion := preload("res://scenes/ai/perception/agent_suspicion.gd")
## Compass names for an 8-wind direction, indexed clockwise from east (screen +y is south).
const COMPASS := [
	"east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east",
]
## How each flank side of a target is named to Von.
const SIDE_WORDS := {
	"left": "their left side", "right": "their right side", "rear": "behind them",
	"front": "their front",
}
## How a doorway's option says why its room is suspect (docs/grenades.md G18), one phrase per
## `AgentSuspicion` reason, measured with tools/von_probe.py
## (tools/von_scenarios/stun_entry_*.json).
const SUSPECT_PHRASES := {
	AgentSuspicion.GUNFIRE: "gunfire heard there",
	AgentSuspicion.FOOTSTEPS: "footsteps heard there",
	AgentSuspicion.SHOT_FROM: "shots at you came from there",
	AgentSuspicion.ALLY_FIGHT: "an ally radioed a fight there",
	AgentSuspicion.SEEN_IN: "a hostile seen going in",
	AgentSuspicion.LOST_BY_DOOR: "a hostile lost by its doorway",
	AgentSuspicion.HEADING_IN: "a hostile seen heading in",
}

## The NPC's tuning topics (`NpcTuning`), handed in by the perception's apply_config(): the
## snapshot's tunables, read live (`tuning.combat.shoot_range`).
var tuning: NpcTuning
## The NPC's body, set once by `AgentSnapshot.bind()`.
var character: Node


## A room type as Von reads it ("kitchen_living" → "kitchen living").
func room_name(kind: String) -> String:
	return str(kind).replace("_", " ")


## A distance as a combat band, from the NPC's own reach.
func dist_band(d: float) -> String:
	if d <= tuning.combat.punch_range * 1.5:
		return "point-blank"
	if d <= tuning.combat.shoot_range * 0.5:
		return "close, in pistol range"
	if d <= tuning.combat.shoot_range:
		return "in pistol range"
	return "too far to shoot"


## How long ago, as a band.
func recency(age: float) -> String:
	if age <= tuning.context.recency_bands.x:
		return "just now"
	if age <= tuning.context.recency_bands.y:
		return "recently"
	return "a while ago"


## A route length as a band.
func route_band(length: float) -> String:
	if length <= tuning.context.route_buckets.x:
		return "short"
	if length <= tuning.context.route_buckets.y:
		return "medium"
	return "long"


## A route as Von reads it: "short hidden" / "long exposed".
func route_text(length: float, exposed: bool) -> String:
	return "%s %s" % [route_band(length), "exposed" if exposed else "hidden"]


## How a contact is moving, relative to the NPC ("moving west, toward you" / "standing still").
func move_text(c: Dictionary, self_pos: Vector2) -> String:
	var vel: Vector2 = c.get("vel", Vector2.ZERO)
	var prefix := "" if c.get("visible", false) else "was "
	if vel.length() < tuning.context.still_speed:
		return prefix + "standing still"
	var rel := ""
	var a := absf(vel.angle_to(self_pos - (c["pos"] as Vector2)))
	if a < PI * 0.25:
		rel = ", toward you"
	elif a > PI * 0.75:
		rel = ", away from you"
	return "%smoving %s%s" % [prefix, compass(vel), rel]


## Whether contact `c` (seen this tick) is coming toward the NPC, for an ambush.
func coming_text(c: Dictionary, self_pos: Vector2) -> String:
	var vel: Vector2 = c.get("vel", Vector2.ZERO)
	if vel.length() < tuning.context.still_speed:
		return "they are standing still"
	if absf(vel.angle_to(self_pos - (c["pos"] as Vector2))) < PI * 0.25:
		return "they are coming this way"
	return "they are moving elsewhere"


## Who a VISIBLE contact is aiming at — the NPC, or another known character within
## `tuning.context.aim_cone` of its facing — or that it faces away from the NPC. Empty when unknown
## or unremarkable.
func aim_text(c: Dictionary, self_pos: Vector2, others: Array) -> String:
	var facing: Vector2 = c.get("facing", Vector2.ZERO)
	if not c.get("visible", false) or facing == Vector2.ZERO or c.get("blind", false):
		return ""  # (A blinded one aims at no one.)
	var cone := deg_to_rad(tuning.context.aim_cone)
	var to_me: Vector2 = self_pos - (c["pos"] as Vector2)
	if absf(facing.angle_to(to_me)) <= cone:
		return "aiming at you"
	for o in others:
		if (o["id"] != c["id"]
				and absf(facing.angle_to((o["pos"] as Vector2) - (c["pos"] as Vector2))) <= cone):
			return "aiming at %s" % o["name"]
	if absf(facing.angle_to(to_me)) >= PI * 0.66:
		return "facing away from you"
	return ""


## "blinded by a flash" for a contact the NPC (or an ally) caught in a stun grenade's flash a moment
## ago.
func blind_text(c: Dictionary) -> String:
	return "blinded by a flash" if c.get("blind", false) else ""


## Where a contact is: "in the kitchen, inside the house" / "outside the house".
func where(c: Dictionary) -> String:
	if not c.get("inside", false):
		return "outside the house"
	var room := room_name(c.get("room_type", ""))
	return ("in the %s" % room) if room != "" else "inside the house"


## Where a point is, in the words of `where`: "in the kitchen" inside a room (of `ctx`'s decision),
## "outside the house" otherwise.
func place(ctx: Dictionary, p: Vector2) -> String:
	var room := HouseRooms.at(p, DecisionScope.rooms_of(ctx))
	return ("in the %s" % room_name(room["type"])) if not room.is_empty() else "outside the house"


## " (in the kitchen)" for a point inside a room (of `ctx`'s decision), " (outside)" otherwise.
func room_suffix(ctx: Dictionary, p: Vector2) -> String:
	var room := HouseRooms.at(p, DecisionScope.rooms_of(ctx))
	return (" (in the %s)" % room_name(room["type"])) if not room.is_empty() else " (outside)"


## Accumulated damage as a band of how hurt a character is.
func health_band(dmg: float) -> String:
	if dmg >= tuning.context.critical_threshold:
		return "badly wounded"
	if dmg >= tuning.context.hurt_threshold:
		return "hurt"
	return "unhurt"


## A seen character's visible wound band ("looks hurt"), or "" when unharmed.
func wound_band(dmg: float) -> String:
	if dmg >= tuning.context.critical_threshold:
		return "looks badly wounded"
	if dmg >= tuning.context.hurt_threshold:
		return "looks hurt"
	return ""


## The 8-wind compass name for a direction vector (screen space, +y down = south).
func compass(v: Vector2) -> String:
	var idx := int(round(atan2(v.y, v.x) / (TAU / 8.0))) % 8
	return COMPASS[idx + 8 if idx < 0 else idx]


## How the NPC's own posture is worded in its situation: " You are crouching.", and
## nothing for a standing body, so the usual text is unchanged.
func own_posture_text(posture: StringName) -> String:
	match posture:
		&"crouch":
			return " You are crouching."
	return ""


## How a contact seen low is worded: "crouched low", and nothing for one standing.
func contact_posture_text(posture: StringName) -> String:
	match posture:
		&"crouch":
			return "crouched low"
	return ""


## What the NPC calls its gun in the text Von reads: its name in lower case ("pistol", "assault
## rifle"; an acronym like "SMG" stays as written), or "gun" with none.
func gun_noun(gun: int) -> String:
	if gun < 0:
		return "gun"
	var name: String = character.inventory.item_name(gun)
	return name if name == name.to_upper() else name.to_lower()


## A flank side's status: "route passes X" when getting there walks past a known hostile, "taken by
## X" when an ally holds it, else "free".
func side_status(s: Dictionary) -> String:
	if s["crosses"] != "":
		return "route passes %s" % s["crosses"]
	return ("taken by %s" % s["held_by"]) if s["held_by"] != "" else "free"


## Whether a world point lies inside the house (within any room of `ctx`'s decision).
func is_inside(ctx: Dictionary, p: Vector2) -> bool:
	return not HouseRooms.at(p, DecisionScope.rooms_of(ctx)).is_empty()
