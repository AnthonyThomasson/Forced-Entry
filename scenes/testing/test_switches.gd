extends RefCounted
## Testing domain: the ONE table of named behaviour switches a test turns on or off with
## `TestSetup.switch(name, on)`. Each row maps a name onto knobs that already exist, as data:
##   actor:  { child, props } — set each of `props` to `on` on that child of every actor that has it
##           (child "" = the character itself), before the actor enters the tree; `controller: true`
##           in place of `child` targets the actor's controller child (the one with `control`,
##           interface 7); a prop may be an indexed path (`tuning:senses:vision_enabled`, set with
##           `set_indexed`);
##   world:  { path, props }  — set each of `props` to `on` on the object found by reading the
##           `:`-separated properties of `path` in turn from the built world;
##   static: [[Script, prop], …] — set each static var to `on`, restored after the test; a row
##           `[Script, prop, off_value]` is for a non-bool knob: on keeps its tuning, off sets
##           off_value.
## A row with a `default` is applied (to that value) when a test does not name it, so a switch can
## be off unless a test asks, where the knob's own default is on.
## To add a switch, add a row; test_world.gd applies them generically.

## The switches, by name (the row shapes above).
static var ROWS := {
	&"ai.vision": {
		"description": "NPCs see (off = they only learn of others by hearing, being hit or "
			+ "callouts).",
		"actor": { "controller": true, "props": ["tuning:senses:vision_enabled"] },
	},
	&"ai.callouts": {
		"description": "NPCs send and hear team radio callouts.",
		"actor": {
			"controller": true,
			"props": ["tuning:radio:send_callouts", "tuning:radio:hear_callouts"],
		},
	},
	&"ai.entry": {
		"description": "Invaders enter rooms tactically: stack, slice the pie, cross, take the "
			+ "corners.",
		"actor": { "controller": true, "props": ["tuning:entry:enabled"] },
	},
	&"ai.entry_guard": {
		"description": "Any walk into a room that is not cleared goes in by tactical entry (needs "
			+ "ai.entry).",
		"actor": { "controller": true, "props": ["tuning:entry_guard:enabled"] },
	},
	&"ai.pursuit": {
		"description": "NPCs chase hostiles they have seen.",
		"actor": { "controller": true, "props": ["tuning:decision:pursue_hostiles"] },
	},
	&"ai.territory": {
		"description": "NPCs stay inside the house (the defender preset's confinement).",
		"actor": { "controller": true, "props": ["tuning:decision:defend_territory"] },
	},
	&"ai.hostile_on_sight": {
		"description": "NPCs treat any non-ally they see as hostile.",
		"actor": { "controller": true, "props": ["tuning:hostility:on_sight"] },
	},
	&"ai.hostile_on_trespass": {
		"description": "NPCs treat anyone inside their territory (the house) as hostile.",
		"actor": { "controller": true, "props": ["tuning:hostility:on_trespass"] },
	},
	&"ai.hostile_on_attack": {
		"description": "NPCs turn hostile toward whoever attacks them.",
		"actor": { "controller": true, "props": ["tuning:hostility:on_attack"] },
	},
	&"ai.posture": {
		"description": "NPCs crouch while fighting in place (off = they always stand).",
		"actor": { "controller": true, "props": ["tuning:pace:posture_enabled"] },
	},
	&"worldgen.doors": {
		"description": "A generated house is built with its doors (off = the doorways stay open "
			+ "archways).",
		"static": [[WorldGenDoorConfig, &"enabled"]],
	},
	&"worldgen.items": {
		"description": "A generated house is built with its small items (off = the tops and "
			+ "floors stay bare): tableware, books, lamps, boxes and crates.",
		"static": [[WorldGenItemConfig, &"enabled"]],
	},
	&"worldgen.lots": {
		"description": "A generated district has its parking lots (off = every block is its "
			+ "tower and sidewalk alone).",
		"static": [[WorldGenLotConfig, &"enabled"]],
	},
	&"worldgen.lot_angles": {
		"description": "A generated district's parking lots may have angled bays (off = every lot "
			+ "is straight, as before angled bays).",
		"static": [[WorldGenLotConfig, &"angles"]],
	},
	&"worldgen.curbs": {
		"description": "A generated district's roads may have curbside parking: a parking lane "
			+ "or two, or a kerb extension, widening the road (off = every road keeps its config "
			+ "width and has none).",
		"static": [[WorldGenCurbConfig, &"enabled"]],
	},
	&"worldgen.loading": {
		"description": "Each block of a generated district without a parking lot has a loading "
			+ "zone at its front door's curb (off = none, and no road is parked or block grown "
			+ "for one). Needs curbside parking.",
		"static": [[WorldGenCurbConfig, &"loading"]],
	},
	&"worldgen.checkpoints": {
		"description": "A generated district has its security checkpoints (off = its ring of "
			+ "shells stays closed).",
		"static": [[WorldGenCheckpointConfig, &"enabled"]],
	},
	&"nav.rebake": {
		"description": "The navmesh is re-carved as furniture is shoved around.",
		"world": { "path": "match_handle:nav:updater", "props": ["enabled"] },
	},
	&"audio.sound": {
		"description": "Shots, impacts, footsteps and reloads make sound.",
		"static": [[SoundConfig, &"enabled"]],
	},
	&"physics.blood": {
		"description": "Wounds splatter and drip blood and dead bodies bleed out.",
		"static": [[BloodConfig, &"enabled"]],
	},
	&"physics.footprints": {
		"description": "Walkers who step in wet blood leave bloody footprints.",
		"static": [[BloodPrintConfig, &"footprints_enabled"]],
	},
	&"physics.smear": {
		"description": "Objects pushed through wet blood smear it into streaks.",
		"static": [[BloodSmearConfig, &"enabled"]],
	},
	&"physics.debris": {
		"description": "Hits spray material chips.",
		"static": [[PhysicsConfig, &"debris_enabled"]],
	},
	&"physics.hit_particles": {
		"description": "Hits burst material particles at the entry and exit points.",
		"static": [[PhysicsConfig, &"hit_particles_enabled"]],
	},
	&"lighting.enabled": {
		"description": "The dusk lighting: ambient, sky, piece lights and fixtures and flashes "
			+ "(off = the art alone).",
		"static": [[LightingConfig, &"enabled"]],
	},
	&"vision.enabled": {
		"description": "The player's view (the Vision domain): the world draws only what the "
			+ "`player` actor, or the actor `TestSetup.view` names, sees. Off unless a test asks.",
		"default": false,
		"static": [[VisionConfig, &"enabled"]],
	},
	&"testing.allocation_padding": {
		"description": "Allocate extra nodes and physics RIDs before the world is built (off = "
			+ "none). Only to prove allocation does not steer a fight (AllocationPadding).",
		"default": false,
		"static": [[AllocationPadding, &"enabled"]],
	},
}


## `switches` (name -> on) with every row that has a `default` and is not named in it set to that
## default: the switches as the world applies them.
static func with_defaults(switches: Dictionary) -> Dictionary:
	var out := switches.duplicate()
	for name in ROWS:
		if ROWS[name].has("default") and not out.has(name):
			out[name] = ROWS[name]["default"]
	return out


## Whether `name` is a known switch.
static func has(name: StringName) -> bool:
	return ROWS.has(name)


## The row for `name` ({} if unknown).
static func row(name: StringName) -> Dictionary:
	return ROWS.get(name, {})
