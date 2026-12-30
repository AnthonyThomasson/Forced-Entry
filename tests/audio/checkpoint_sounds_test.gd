extends GameTest
## Ticket #344 rule 8: a checkpoint's arms and gate are heard. The `&"checkpoint"` stages that start
## a motion (`open`, `close`) play `checkpoint/<part>/<open|close>` at the part's pivot or hinge, a
## clip that ends as the motion does; `opened` and `closed` add nothing (the stop is in the clip), a
## refused request is silent and the pre-warm holds every variant. Each event says how long the
## part's motion takes (`duration`), and the clips, whose stops are fixed by ear, must still fit the
## `CheckpointPartConfig` times. Every play is at the recipe's own pitch and level.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SoundProbe := preload("res://tests/_audio/sound_probe.gd")
const GATE_AT := Vector2(236, -325)
const CAR_AT := Vector2(75, 150)
const PROFILES: Array[StringName] = [
	&"checkpoint/arm/open", &"checkpoint/arm/close",
	&"checkpoint/gate/open", &"checkpoint/gate/close",
]
## How far (s) past the motion's end a clip may still sound: more, or less than nothing, and the
## part's time and the clip's stop no longer fit.
const TAIL := 0.06
## The level (dB) at the source of the sounds as picked.
const PICKED_DB := -5.0

## The category's range as tuned, read before the test makes everything audible.
var _range := 0.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's arms and gate are heard",
		"description": "The gate and both arms open and shut: each motion plays one sound at its "
			+ "part, as long as the motion; a refused request is silent.",
		"tags": ["sound", "checkpoint", "audio"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	_range = float(SoundConfig.category_range.get(&"checkpoint", 0.0))
	var heard: Dictionary = SoundProbe.EVERYWHERE.duplicate()
	heard[&"checkpoint"] = 1.0e9
	s.set_static(SoundConfig, &"category_range", heard)
	s.vehicle(&"car", &"car", Maps.at(CAR_AT.x, CAR_AT.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", Maps.at(GATE_AT.x, GATE_AT.y + 250.0), civilian)
	s.actor(&"driver", &"puppet", Maps.at(-100, 700), civilian)
	s.actor(&"fighter", &"puppet", Maps.at(GATE_AT.x, GATE_AT.y + 300.0))


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	await _refused(t, checkpoint)
	await _moved(t, [checkpoint.gate], t.actor(&"walker"), "gate", CheckpointPartConfig.gate_time)
	await _moved(
		t, [checkpoint.arm_in, checkpoint.arm_out], car, "arm", CheckpointPartConfig.arm_time
	)
	_prewarmed(t)
	_carries(t)


## A fighter may open neither the gate nor an arm: nothing moves and nothing sounds.
func _refused(t: TestContext, checkpoint: Checkpoint) -> void:
	for part: CheckpointPart in [checkpoint.gate, checkpoint.arm_in]:
		t.check(not part.request_open(t.actor(&"fighter")), "the fighter is refused")
	await t.seconds(0.3)
	t.check(SoundProbe.sounds(t, &"checkpoint").is_empty(), "a refused request is silent")


## `parts` of one `kind` opened by `by` and shut again, each motion taking `motion` s.
func _moved(t: TestContext, parts: Array, by: Node, kind: String, motion: float) -> void:
	for stage: String in ["open", "close"]:
		var since := SoundProbe.sounds(t, &"checkpoint").size()
		for part: CheckpointPart in parts:
			if stage == "open":
				part.request_open(by)
			else:
				part.request_close()
		await t.seconds(motion + 0.25)
		var heard: Array = SoundProbe.sounds(t, &"checkpoint").slice(since)
		var profile := "checkpoint/%s/%s" % [kind, stage]
		t.expect_eq(
			heard.size(),
			parts.size(),
			"%s: one sound a part, none at its end" % profile,
		)
		for i in mini(heard.size(), parts.size()):
			var sound: Dictionary = heard[i]
			t.expect_eq(String(sound["profile"]), profile, "the %s is voiced" % profile)
			t.check(
				(sound["position"] as Vector2).is_equal_approx(parts[i].global_position),
				"%s is heard at its part" % profile,
			)
			t.expect_near(float(sound["from"]), 0.0, 0.001, "%s plays from its start" % profile)
			t.expect_eq(float(sound["pitch"]), 1.0, "%s is not repitched" % profile)
			t.expect_near(float(sound["volume_db"]), PICKED_DB, 0.001, "%s is as loud" % profile)
		_told(t, parts, StringName(stage), motion)
		for variant in SoundLibraryConfig.variants:
			var stream: AudioStreamWAV = SoundBank.sound(StringName(profile), variant)["stream"]
			var over := stream.get_length() - motion
			t.check(
				over >= 0.0 and over <= TAIL,
				"%s#%d ends as the motion does (%.2f s for %.2f s)"
					% [profile, variant, stream.get_length(), motion],
			)


## The part's event that started the motion says how long the whole motion takes.
func _told(t: TestContext, parts: Array, stage: StringName, motion: float) -> void:
	for part: CheckpointPart in parts:
		var events := t.events_of(
			&"checkpoint",
			func(d: Dictionary) -> bool:
				return (d["stage"] == stage
					and (d["position"] as Vector2).is_equal_approx(part.global_position)),
		)
		if not t.require(not events.is_empty(), "the %s is posted" % stage):
			continue
		t.expect_near(
			float(events.back().get("duration", 0.0)), motion, 0.001, "%s says how long" % stage
		)


## The pre-warm renders every variant of every checkpoint sound.
func _prewarmed(t: TestContext) -> void:
	var library: Array = Sound.library()
	for profile: StringName in PROFILES:
		for variant in SoundLibraryConfig.variants:
			t.check(library.has([profile, variant]), "%s#%d is pre-warmed" % [profile, variant])


## It fades with distance and is lost past its category's range.
func _carries(t: TestContext) -> void:
	var sounds: Script = load("res://scenes/audio/sound.gd")
	if not t.require(_range > 0.0, "the checkpoint has a range of its own"):
		return
	StaticLedger.override(SoundConfig, &"category_range", { &"checkpoint": _range })
	t.check(
		sounds.reach_from(&"checkpoint", Vector2(_range - 1.0, 0), Vector2.ZERO) > 0.0,
		"it carries to its range",
	)
	t.expect_eq(
		sounds.reach_from(&"checkpoint", Vector2(_range + 1.0, 0), Vector2.ZERO),
		0.0,
		"and not beyond it",
	)
