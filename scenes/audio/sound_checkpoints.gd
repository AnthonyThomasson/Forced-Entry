class_name SoundCheckpoints
## Audio domain: a security checkpoint's barrier arms and pedestrian gate, one family of the sound
## library (SoundBank): `checkpoint/<arm|gate>/<open|close>`. A worn municipal post: a tired
## electric motor with its chain and a steel stop for an arm, a mesh leaf on dry hinges for the
## gate. Each clip is one whole motion with the stop it ends on, so it is as long as the part takes
## to move (`MOTION`, Objects' `CheckpointPartConfig` times, which Audio may not read), and the
## `opened` / `closed` stages add nothing. The `profile` function names one without rendering it;
## the bank renders and caches it, asking `recipe` for its recipe.

## Seconds each part takes to move from one end to the other.
const MOTION := { "arm": 0.95, "gate": 0.9 }
## The clip length (s) of each part's sounds: its motion and the last of its stop.
const LENGTHS := { "arm": 0.98, "gate": 0.95 }
## The level trim (dB) and the saturation (tanh `drive`) of them all.
const LEVEL_DB := -5.0
const DRIVE := 1.2


## The sound of `part` (`arm` / `gate`) at `stage` (a `&"checkpoint"` event's): `open` for a
## motion that opens it (`open`, and `reopen`), `close` for one that shuts it. &"" for a part or a
## stage that starts no motion.
static func profile(part: StringName, stage: StringName) -> StringName:
	if not MOTION.has(String(part)):
		return &""
	match String(stage):
		"open", "reopen":
			return StringName("checkpoint/%s/open" % part)
		"close":
			return StringName("checkpoint/%s/close" % part)
	return &""


## The checkpoint profiles, in the library's order (the bank's `profiles` holds them).
static func profiles() -> Array[StringName]:
	var out: Array[StringName] = []
	for part: String in MOTION:
		for stage: StringName in [&"open", &"close"]:
			out.append(profile(StringName(part), stage))
	return out


## The recipe of a `checkpoint/...` profile split into its `parts`; {} if it names no sound.
static func recipe(parts: PackedStringArray) -> Dictionary:
	var named := StringName("/".join(parts))
	if not profiles().has(named):
		return {}
	var layers: Array = []
	match "%s/%s" % [parts[1], parts[2]]:
		"arm/open":
			layers = _arm_up()
		"arm/close":
			layers = _arm_down()
		"gate/open":
			layers = _gate_open()
		"gate/close":
			layers = _gate_close()
	return { "length": LENGTHS[parts[1]], "level_db": LEVEL_DB, "drive": DRIVE, "layers": layers }


## An arm lifting: the motor and its chain, and the steel stop at the top.
static func _arm_up() -> Array:
	return [
		_motor(0.5, 46.0, 1500.0, [118.0, 236.0, 470.0], 0.25),
		_noise(0.25, 0.03, Vector2(4200.0, 900.0), 0.02),
		_knock(0.55, [290.0, 515.0, 880.0], 0.05, 0.86),
		_tone(0.5, Vector2(130.0, 70.0), 0.03, 0.05, 0.86),
	]


## An arm coming down: the motor a shade lower, and the boom landing on its post.
static func _arm_down() -> Array:
	return [
		_motor(0.45, 38.0, 1200.0, [98.0, 196.0, 390.0], 0.25),
		_tone(0.9, Vector2(110.0, 52.0), 0.03, 0.07, 0.86),
		_noise(0.5, 0.025, Vector2(900.0, 0.0), 0.86),
		_knock(0.3, [330.0, 610.0], 0.06, 0.89),
	]


## The gate swinging open: its latch, then the dry hinges under the rustle of the mesh.
static func _gate_open() -> Array:
	return [
		_noise(0.5, 0.008, Vector2(3000.0, 500.0)),
		_knock(0.4, [640.0, 1010.0], 0.04, 0.01),
		_motor(0.3, 90.0, 2600.0, [690.0, 940.0, 1360.0], 0.05),
		_noise(0.12, 0.3, Vector2(1800.0, 300.0), 0.08),
	]


## The gate swinging shut: the hinges, then the leaf clanging into its frame.
static func _gate_close() -> Array:
	return [
		_motor(0.28, 75.0, 2200.0, [610.0, 860.0, 1240.0], 0.05),
		_knock(0.8, [240.0, 430.0, 760.0, 1180.0], 0.09, 0.82),
		_noise(0.6, 0.02, Vector2(3500.0, 300.0), 0.82),
		_tone(0.55, Vector2(120.0, 65.0), 0.02, 0.06, 0.82),
	]


## A burst of noise `delay` s in, between `cut.y` and `cut.x` Hz (0: no high-pass).
static func _noise(gain: float, decay: float, cut: Vector2, delay := 0.0) -> Dictionary:
	return {
		"type": "noise", "gain": gain, "decay": decay, "lp": cut.x, "hp": cut.y, "delay": delay,
		"attack": 0.003,
	}


## A tone falling from `pitch.x` to `pitch.y` Hz.
static func _tone(
	gain: float, pitch: Vector2, sweep: float, decay: float, delay := 0.0
) -> Dictionary:
	return {
		"type": "tone", "gain": gain, "freq": pitch.x, "freq_end": pitch.y, "sweep": sweep,
		"decay": decay, "delay": delay,
	}


## Steel struck: it rings at `freqs`.
static func _knock(gain: float, freqs: Array, decay: float, delay := 0.0) -> Dictionary:
	return {
		"type": "modes", "gain": gain, "freqs": freqs, "decay": decay, "delay": delay,
		"detune": 0.02,
	}


## The motor, or the hinges: bursts at `rate` a second rung through `freqs`, `noise` of them heard
## as they are.
static func _motor(gain: float, rate: float, lp: float, freqs: Array, noise: float) -> Dictionary:
	return {
		"type": "pulses", "gain": gain, "rate": rate, "burst": 0.008, "lp": lp, "hp": 30.0,
		"noise": noise, "freqs": freqs, "decays": [0.03, 0.022, 0.015], "spread": 0.2,
		"jitter": 0.06, "wobble": [3, 0.12],
	}
