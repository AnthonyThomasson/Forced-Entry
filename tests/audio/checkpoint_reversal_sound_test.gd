extends GameTest
## Ticket #344 rule 8: a checkpoint part turned round in mid-motion (`reopen` as someone comes under
## it, or a new `open` / `close`) sounds right. The sound it was making is cut off, so one part
## never runs two motors, and the new one starts `from` as far into its clip as the part is from the
## end it set out from, so it ends as the shorter motion does.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const SoundProbe := preload("res://tests/_audio/sound_probe.gd")
const IN_GATE := Vector2(236, -325)
const CLEAR := Vector2(236, -120)
const CAR_AT := Vector2(75, 150)
## How far (s) the sound's start may be off where the part is, and how far past the motion's end
## its clip may still sound.
const SLACK := 0.05
const TAIL := 0.12


func describe() -> Dictionary:
	return {
		"name": "A checkpoint part turned round is heard once",
		"description": "The gate reopens on someone coming under it, an arm is opened again while "
			+ "closing and the gate shut while opening: the old sound is cut, and the new one "
			+ "lasts as long as the motion left to do.",
		"tags": ["sound", "checkpoint", "audio"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	var heard: Dictionary = SoundProbe.EVERYWHERE.duplicate()
	heard[&"checkpoint"] = 1.0e9
	s.set_static(SoundConfig, &"category_range", heard)
	s.vehicle(&"car", &"car", Maps.at(CAR_AT.x, CAR_AT.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", Maps.at(CLEAR.x, CLEAR.y), civilian)
	s.actor(&"driver", &"puppet", Maps.at(-100, 700), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	await _reopened(t, checkpoint.gate)
	await _turned_twice(t, checkpoint.gate)
	await _arm_opened_again(t, checkpoint, car)
	await _told_another_time(t)


## Someone comes under the closing gate: it reopens, with one motor, for as long as it takes.
func _reopened(t: TestContext, gate: CheckpointPart) -> void:
	var walker := t.actor(&"walker") as Node2D
	gate.request_open(walker)
	await t.seconds(1.2)
	var since := t.time
	gate.request_close()
	await t.seconds(0.35)
	walker.global_position = Maps.at(IN_GATE.x, IN_GATE.y)
	await t.seconds(0.1)
	_expect_turn(t, gate, since, &"reopen", "checkpoint/gate/open")
	await _expect_end(t, gate, since)
	walker.global_position = Maps.at(CLEAR.x, CLEAR.y)
	await t.seconds(1.3)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "the gate shuts once they are clear")


## Shut while opening, then opened again before it is shut: each turn measures from the last.
func _turned_twice(t: TestContext, gate: CheckpointPart) -> void:
	var walker := t.actor(&"walker")
	var since := t.time
	gate.request_open(walker)
	await t.seconds(0.6)
	gate.request_close()
	await t.seconds(0.1)
	_expect_turn(t, gate, since, &"close", "checkpoint/gate/close")
	await t.seconds(0.1)
	gate.request_open(walker)
	await t.seconds(0.1)
	_expect_turn(t, gate, since, &"open", "checkpoint/gate/open")
	await _expect_end(t, gate, since)
	gate.request_close()
	await t.seconds(1.2)


## An arm asked open again while it comes down: its own motor is replaced, the other arm's is not.
func _arm_opened_again(t: TestContext, checkpoint: Checkpoint, car: Node2D) -> void:
	var out: CheckpointPart = checkpoint.arm_out
	var inward: CheckpointPart = checkpoint.arm_in
	out.request_open(car)
	inward.request_open(car)
	await t.seconds(0.2)
	t.expect_eq(Sound.active(&"checkpoint"), 2, "each arm has its own motor")
	await t.seconds(1.2)
	var since := t.time
	out.request_close()
	await t.seconds(0.3)
	out.request_open(car)
	await t.seconds(0.1)
	_expect_turn(t, out, since, &"open", "checkpoint/arm/open")
	await _expect_end(t, out, since)


## The motion's time is the one its event gives, whatever the clip was made for: a part told to take
## 0.6 s and turned 0.2 s in has 0.4 s left to skip.
func _told_another_time(t: TestContext) -> void:
	var move := {
		"position": Maps.at(CLEAR.x, CLEAR.y), "part": &"gate", "duration": 0.6,
	}
	EventBus.post(&"checkpoint", move.merged({ "stage": &"open" }))
	await t.seconds(0.2)
	EventBus.post(&"checkpoint", move.merged({ "stage": &"close" }))
	var sound: Dictionary = SoundProbe.sounds(t, &"checkpoint").back()
	t.expect_near(float(sound["from"]), 0.4, SLACK, "the turn starts where the event's time says")


## The last `stage` `part` posted turned a motion it began after `since`: it sounds `profile` from
## where the part is, alone.
func _expect_turn(
	t: TestContext, part: CheckpointPart, since: float, stage: StringName, profile: String
) -> void:
	t.expect_eq(Sound.active(&"checkpoint"), 1, "%s: the old motor is cut off" % profile)
	var moves := _moves(t, part, since)
	if not t.require(moves.size() >= 2, "%s: the part turned round" % profile):
		return
	t.expect_eq(
		moves.back()["data"]["stage"], stage, "%s: the turn is posted as %s" % [profile, stage]
	)
	var sound: Dictionary = SoundProbe.sounds(t, &"checkpoint").back()
	t.expect_eq(String(sound["profile"]), profile, "%s is what turns it sound" % profile)
	t.check(
		(sound["position"] as Vector2).is_equal_approx(part.global_position),
		"%s is heard at its part" % profile,
	)
	# how far the part is from the end it last set out from, turn by turn, in seconds of motion
	var motion := (CheckpointPartConfig.arm_time
			if part is CheckpointArm
			else CheckpointPartConfig.gate_time)
	var from := 0.0
	for i in range(1, moves.size()):
		var held: float = moves[i]["time"] - moves[i - 1]["time"]
		from = maxf(motion - from - held, 0.0)
	t.expect_near(float(sound["from"]), from, SLACK, "%s starts where the part is" % profile)


## Once `part` arrives, the clip its last turn started has no more than a tail left.
func _expect_end(t: TestContext, part: CheckpointPart, since: float) -> void:
	var turn: Dictionary = _moves(t, part, since).back()
	var sound: Dictionary = SoundProbe.sounds(t, &"checkpoint").back()
	var arrived := &"opened" if String(sound["profile"]).ends_with("open") else &"closed"
	var posted := func() -> bool: return _last_stage(t, part) == arrived
	if not t.require(await t.until(posted, 1.5), "%s: the part arrives" % sound["profile"]):
		return
	var took: float = _events(t, part, since).back()["time"] - turn["time"]
	var stream: AudioStreamWAV = SoundBank.sound(sound["profile"], sound["variant"])["stream"]
	var over := stream.get_length() - float(sound["from"]) - took
	t.check(
		over >= -SLACK and over <= TAIL,
		"%s ends as the motion does (%.2f s past it)" % [sound["profile"], over],
	)


## The `checkpoint` events of `part` posted from `since` on.
func _events(t: TestContext, part: CheckpointPart, since: float) -> Array:
	return t.events.filter(
		func(e: Dictionary) -> bool:
			return (e["topic"] == &"checkpoint" and e["time"] >= since
				and (e["data"]["position"] as Vector2).is_equal_approx(part.global_position))
	)


## Those of `_events` that start a motion, since the part last arrived.
func _moves(t: TestContext, part: CheckpointPart, since: float) -> Array:
	var out: Array = []
	for event: Dictionary in _events(t, part, since):
		if event["data"]["stage"] in [&"opened", &"closed"]:
			out.clear()
		else:
			out.append(event)
	return out


## The stage `part` posted last.
func _last_stage(t: TestContext, part: CheckpointPart) -> StringName:
	return _events(t, part, 0.0).back()["data"]["stage"]
