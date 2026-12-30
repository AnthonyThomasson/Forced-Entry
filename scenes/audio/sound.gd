extends Node
## Audio domain: the sound service, autoloaded as `Sound`. It listens to the EventBus and turns the
## events other domains post into positional sound, so emitters never reference it (and it never
## references them):
##   &"shot"      a gun fired        { position, gun, attacker, power }
##   &"hit"       a bullet or punch landed (only those carrying an `outcome`: blocked / penetrate /
##                ricochet / punch)             { position, outcome, material, power, speed_factor,
##                damage, … }
##   &"footfall"  a foot landed      { position, foot, speed, running }
##   &"reload"    a reload began (stage &"start": the magazine comes out) or finished (stage
##                &"done": the new one is seated and the action racked)   { position, gun, stage,
##                power }
##   &"throw"     a grenade left a hand           { position, kind }
##   &"grenade"   a thrown grenade bounced (stage &"bounce"; &"rest" is silent)
##                { position, kind, stage }
##   &"explosion" a grenade went off              { position, kind }
##   &"stun"      a character was flashed / banged; only a deafening of `focus` is voiced
##                { character, deaf }
##   &"vehicle"   a vehicle's ignition, door (open / close / slide_open / slide_close), crash
##                (+ speed, material) or a character struck (bump_character, + speed)
##                { position, kind, stage }
##   &"door"      a house door's leaf at a stage of its life: open (a swing starting to open)
##                and shut (the leaf arriving at shut) sound its latch, burst, down, glass (the
##                panes shattering)
##                { position, door, material, stage }
##   &"checkpoint" a checkpoint's arm or gate starting to open (open, reopen) or shut (close); its
##                arriving (opened, closed) is silent: the motion's clip ends on the stop
##                { position, part, stage }
##   &"engine"    a vehicle's engine started / stopped   { vehicle, kind, stage }
##   &"skid"      a vehicle's tyres began / stopped sliding   { vehicle, stage }
## Each becomes a *profile* (SoundBank), a rendered variant of it, and a voice: a pooled
## AudioStreamPlayer2D, capped per category with the oldest cut off first. The surface under a
## footfall comes from SoundSurface. Everything accepted is announced back on the bus as &"sound" {
## kind, profile, variant, position, volume_db, pitch } (and `from`, for a checkpoint) — what tests
## assert on and what a debug view could show.
##
## `focus` is the character whose ears this is (Main sets the human; nothing hears for an AI). While
## it is deafened (`stun.view().deaf`) `muffled()` is true: game audio goes through a low-pass on
## its own bus, closing at once and lifting slowly, and a tinnitus whine (a looping voice that
## follows the deafness and is cut when it ends) plays once per stun.
##
## Each moving checkpoint part has one voice. Turned round in mid-motion, it is cut and the other
## direction's clip starts where the part now is (`_moves`), so that it ends when the motion does.
##
## A running engine and a sliding vehicle's tyres are loops: one looping voice per vehicle and kind
## (`loop_of`), started by the `engine` / `skid` start event and following the vehicle every frame,
## duck-typed like the focus (its position, and `engine_state()` rpm and load for the engine's pitch
## and level, `slip()` and `speed()` for the squeal's), until the stop event, the vehicle's engine
## stopping or the vehicle being freed.
##
## Randomness (which variant, pitch and volume jitter) comes from this node's own RNG, never the
## gameplay one. Voice lifetimes are counted in simulated time (`_now`), not read from the players,
## so a fixed-FPS test run that outpaces the clock frees them correctly.

const SHOT := &"shot"
const IMPACT := &"impact"
const FOOTSTEP := &"footstep"
const RELOAD := &"reload"
const THROW := &"throw"
const GRENADE := &"grenade"
const EXPLOSION := &"explosion"
const TINNITUS := &"tinnitus"
const ENGINE := &"engine"
const VEHICLE := &"vehicle"
const SKID := &"skid"
## A house door's category and topic. (A vehicle's door is another thing: its `door/...` profiles
## play as `VEHICLE`.)
const DOOR := &"door"
## The profile family a house door's sounds are voiced from, which play under `DOOR`.
const DOOR_FAMILY := &"leaf"
## A checkpoint's category, topic and profile family.
const CHECKPOINT := &"checkpoint"
## The profile families a vehicle's one-shots are voiced from, which play under `VEHICLE`.
const VEHICLE_ONE_SHOTS: Array[StringName] = [&"ignition", &"door", &"crash"]
## The bus every game voice plays on, with the muffling low-pass on it; the tinnitus plays on the
## master bus, above the muffle.
const GAME_BUS := &"GameSound"
## Real milliseconds to give the audio mixer at shutdown (see `_exit_tree`).
const MIXER_DRAIN_MS := 80

## The character whose hearing the player has (a deafened `focus` muffles the game and hears
## tinnitus); null = nobody's.
var focus: Node = null
## The tinnitus voice while it plays ({} when none), with `db`, the level it started at.
var _tinnitus: Dictionary = {}
## How far the muffle is closed (0 open .. 1 shut) and the game bus's index (-1: none).
var _muffle := 0.0
var _bus := -1
## Whether this service added the game bus (and so removes it at exit).
var _bus_made := false
## Picks variants and jitter (seeded from `SoundLibraryConfig.rng_seed`; never the gameplay RNG).
var _rng := RandomNumberGenerator.new()
## Simulated seconds since the service started (advances with the tree, so it stops when the game
## pauses).
var _now := 0.0
## Every voice built so far: [{ player: AudioStreamPlayer2D, category: StringName, until: float,
## started: float, owner: String (the loop or checkpoint part it voices, "" for a one-shot) }].
var _voices: Array = []
## Last variant played per profile, so the same one is not repeated back to back.
var _last_variant: Dictionary = {}
## The worker task pre-rendering the library (`warm`), -1 when none.
var _warm_task := -1
## `[profile, variant, entry]` the pre-warm's worker has rendered and the main thread not yet filed
## into the bank (`_file_warmed`); guarded by `_warm_lock`.
var _warmed: Array = []
## Set to stop the pre-warm's worker before its next sound (at exit); guarded by `_warm_lock`.
var _warm_stop := false
var _warm_lock := Mutex.new()
## The loops following a vehicle, by `_loop_key`: { vehicle, kind (`engine` / `skid`), profile,
## voice, pitch, volume_db }.
var _loops: Dictionary = {}
## The motion each moving checkpoint part is making, by part and place: { at (`_now` when it began),
## left (seconds of motion it then had to make), voice (its voice, {} when unheard) }.
var _moves: Dictionary = {}


func _ready() -> void:
	_rng.seed = SoundLibraryConfig.rng_seed
	# Test read: actual enabled/cutoff writes, zero while the muffle is settled.
	set_meta(&"bus_writes", 0)
	_make_bus()
	EventBus.posted.connect(_on_posted)
	if SoundLibraryConfig.prewarm and DisplayServer.get_name() != "headless":
		warm(library())


func _process(delta: float) -> void:
	_now += delta
	_prewarm()
	_hear_stun(delta)
	_follow_loops(delta)


## On quit, stop and free every voice. The engine's mixer thread only lets go of a stopped playback
## on its next pass, which a process that exits straight away never gives it (and a fixed-FPS test
## run outruns it), so any voice that ever played would be reported as a leaked object; a short
## pause lets it run once.
func _exit_tree() -> void:
	_stop_warming()
	for v: Dictionary in _voices:
		var player: AudioStreamPlayer2D = v["player"]
		player.stop()
		player.stream = null
		player.free()
	if not _voices.is_empty():
		OS.delay_msec(MIXER_DRAIN_MS)
	_voices.clear()
	if (_bus_made
			and _bus >= 0
			and _bus < AudioServer.bus_count
			and AudioServer.get_bus_name(_bus) == GAME_BUS):
		AudioServer.remove_bus(_bus)


## Voices of `category` (all categories when empty) still sounding.
func active(category: StringName = &"") -> int:
	var n := 0
	for v: Dictionary in _voices:
		if v["until"] > _now and (category == &"" or v["category"] == category):
			n += 1
	return n


## True while `focus` is deafened: the game audio is muffled.
func muffled() -> bool:
	return _deaf_left() > 0.0


## The loop of `kind` (`engine` or `skid`) following `vehicle`: { profile, pitch, volume_db } as it
## plays now, or {} when none.
func loop_of(vehicle: Node, kind: StringName) -> Dictionary:
	var loop: Dictionary = _loops.get(_loop_key(vehicle, kind), {})
	if loop.is_empty():
		return {}
	return { "profile": loop["profile"], "pitch": loop["pitch"], "volume_db": loop["volume_db"] }


## Cut every voice off and forget what was played (a fresh start for the next match or test).
func reset() -> void:
	for v: Dictionary in _voices:
		(v["player"] as AudioStreamPlayer2D).stop()
		v["until"] = 0.0
		v["owner"] = ""
	_last_variant.clear()
	_tinnitus = {}
	_loops.clear()
	_moves.clear()
	_rng.seed = SoundLibraryConfig.rng_seed


## Turn an EventBus event into a sound when it is one the service voices (see the topics above).
func _on_posted(topic: StringName, data: Dictionary) -> void:
	if not SoundConfig.enabled:
		return
	match topic:
		&"shot":
			_play(
				SHOT,
				SoundGuns.shot_profile(data.get("gun", &""), float(data.get("power", 1.0))),
				data,
			)
		&"hit":
			_on_hit(data)
		&"footfall":
			_on_footfall(data)
		&"reload":
			_on_reload(data)
		&"throw":
			_play_named(THROW, SoundGrenades.throw_profile(data.get("kind", &"")), data)
		&"grenade":
			_on_grenade(data)
		&"explosion":
			_play_named(EXPLOSION, SoundGrenades.explosion_profile(data.get("kind", &"")), data)
		&"stun":
			if (data.get("character") == focus
					and focus != null
					and float(data.get("deaf", 0.0)) > 0.0):
				_start_tinnitus(data)
		&"vehicle":
			_vehicle_sound(data)
		&"door":
			_play_named(
				DOOR,
				SoundDoors.profile(String(data.get("material", "")), data.get("stage", &"")),
				data,
			)
		&"checkpoint":
			_checkpoint_sound(data)
		&"engine":
			_loop_event(ENGINE, data)
		&"skid":
			_loop_event(SKID, data)


## Play `profile` for the category at the event, unless the event named no sound (`&""`).
func _play_named(category: StringName, profile: StringName, data: Dictionary) -> void:
	if profile != &"":
		_play(category, profile, data)


## A hit that says how it met the surface (not a blast's): the impact of its material, outcome and
## round weight, louder by its speed or a punch's damage.
func _on_hit(data: Dictionary) -> void:
	var outcome := StringName(data.get("outcome", &""))
	if outcome == &"":
		return
	var profile := SoundImpacts.profile(
		String(data.get("material", "")),
		outcome,
		float(data.get("power", 1.0)),
	)
	if profile != &"":
		_play(IMPACT, profile, data, _impact_db(outcome, data))


## A foot landing: the step of the floor under it and the gait, louder the faster.
func _on_footfall(data: Dictionary) -> void:
	var at: Vector2 = data.get("position", Vector2.ZERO)
	var profile := SoundFootsteps.profile(
		SoundSurface.at(at),
		bool(data.get("running", false)),
	)
	var pace := clampf(float(data.get("speed", 150.0)) / 150.0, 0.5, 1.5)
	# Left and right feet differ a touch in pitch.
	_play(
		FOOTSTEP,
		profile,
		data,
		linear_to_db(pace),
		0.97 if int(data.get("foot", 0)) == 0 else 1.03,
	)


## A grenade's event: a bounce clatters, voiced by the floor it lands on; the rest that follows it
## is silent.
func _on_grenade(data: Dictionary) -> void:
	if data.get("stage", &"") != &"bounce":
		return
	_play_named(
		GRENADE,
		SoundGrenades.bounce_profile(
			data.get("kind", &""),
			SoundSurface.at(data.get("position", Vector2.ZERO)),
		),
		data,
	)


## A reload's start or end: the event says "start" / "done"; the sound is the magazine going out /
## coming in.
func _on_reload(data: Dictionary) -> void:
	var stage := (&"out"
			if data.get("stage", &"") == &"start"
			else (&"in" if data.get("stage", &"") == &"done" else &""))
	_play_named(
		RELOAD,
		SoundGuns.reload_profile(data.get("gun", &""), stage, float(data.get("power", 1.0))),
		data,
	)


## A vehicle's `engine` / `skid` event (`category` its topic): start or stop that loop.
func _loop_event(category: StringName, data: Dictionary) -> void:
	var vehicle: Variant = data.get("vehicle")
	if data.get("stage") == &"start":
		var profile := (SoundVehicles.engine_profile(data.get("kind", &""))
				if category == ENGINE
				else SoundVehicles.skid_profile())
		_start_loop(category, vehicle, profile)
	elif data.get("stage") == &"stop":
		_stop_loop(vehicle, category)


## A one-shot vehicle sound: the ignition, a door, a crash (louder the faster, by what was struck)
## or a character struck.
func _vehicle_sound(data: Dictionary) -> void:
	var kind: StringName = data.get("kind", &"")
	var stage: StringName = data.get("stage", &"")
	var speed := float(data.get("speed", 0.0))
	var profile := &""
	var extra_db := 0.0
	match stage:
		&"ignition":
			profile = SoundVehicles.ignition_profile(kind)
		&"door_open", &"door_close", &"slide_open", &"slide_close":
			profile = SoundVehicles.door_profile(
				kind,
				StringName(String(stage).trim_prefix("door_")),
			)
		&"crash", &"bump_character":
			var material := ("flesh"
					if stage == &"bump_character"
					else String(data.get("material", "")))
			profile = SoundVehicles.crash_profile(material, speed)
			extra_db = linear_to_db(clampf(speed / SoundVehicleConfig.crash_speed_ref, 0.5, 1.6))
	if profile != &"":
		_play(VEHICLE, profile, data, extra_db)


## A checkpoint part's `checkpoint` event. A stage that starts a motion cuts the part's last voice
## and plays the direction's clip from as far in as the part now is from the end it heads for (its
## start: a whole motion); arriving only forgets the motion, the clip ending on its own stop.
func _checkpoint_sound(data: Dictionary) -> void:
	var part: StringName = data.get("part", &"")
	var at: Vector2 = data.get("position", Vector2.ZERO)
	var key := "%s@%s" % [part, at]
	var move: Dictionary = _moves.get(key, {})
	_moves.erase(key)
	var profile := SoundCheckpoints.profile(part, data.get("stage", &""))
	if profile == &"":
		return
	var from := 0.0
	if not move.is_empty():
		from = maxf(float(move["left"]) - (_now - float(move["at"])), 0.0)
		_cut(move["voice"], key)
	var voice := _play(CHECKPOINT, profile, { "position": at, "from": from })
	if not voice.is_empty():
		voice["owner"] = key
	_moves[key] = {
		"at": _now, "left": float(SoundCheckpoints.MOTION[String(part)]) - from, "voice": voice,
	}


## Stop `voice` and free it, if `key` still holds it.
func _cut(voice: Dictionary, key: String) -> void:
	if voice.get("owner") != key:
		return
	(voice["player"] as AudioStreamPlayer2D).stop()
	voice["until"] = 0.0
	voice["owner"] = ""


## How loud a hit is beyond its profile's own level: a faster bullet hits harder, a punch by its
## damage.
func _impact_db(outcome: StringName, data: Dictionary) -> float:
	if outcome == &"punch":
		return linear_to_db(clampf(float(data.get("damage", 10.0)) / 10.0, 0.3, 1.5))
	return linear_to_db(clampf(float(data.get("speed_factor", 1.0)), 0.25, 1.3))


## Play one sound of `profile` for the category at `data.position`: pick a variant, find a voice,
## post the event. Returns the voice, or {} when nothing played.
func _play(category: StringName, profile: StringName, data: Dictionary, extra_db: float = 0.0,
		pitch_scale: float = 1.0) -> Dictionary:
	var at: Vector2 = data.get("position", Vector2.ZERO)
	var reach := _reach(category, at)
	if reach <= 0.0:
		return {}  # out of earshot
	var variant := _pick_variant(category, profile)
	var entry := SoundBank.sound(profile, variant)
	if entry.is_empty():
		return {}
	var swing := float(SoundConfig.category_jitter_scale.get(category, 1.0))
	var pitch := (pitch_scale
			* (1.0 + _rng.randf_range(-SoundConfig.pitch_jitter, SoundConfig.pitch_jitter) * swing))
	var volume := _level(category, entry) + extra_db \
		+ _rng.randf_range(-SoundConfig.volume_jitter_db, SoundConfig.volume_jitter_db) * swing
	var sound := {
		"kind": category, "profile": profile, "variant": variant, "position": at,
		"volume_db": volume, "pitch": pitch,
	}
	if data.has("from"):
		sound["from"] = data["from"]
	return _voice(sound, entry["stream"], reach)


## A sound's level before what the event adds: its profile's own, the master's and its category's.
func _level(category: StringName, entry: Dictionary) -> float:
	return (float(entry["level_db"]) + SoundConfig.master_db
			+ float(SoundConfig.category_db.get(category, 0.0)))


## Start `stream` on a voice at `reach`, the sound `sound` describes (the `&"sound"` event:
## `kind` its category, `profile`, `variant`, `position`, `volume_db`, `pitch`, and `from`, the
## seconds into the clip it starts at, when not at its start), and announce it.
## The tinnitus plays on the Master bus, so the muffle does not dull it; everything else on the game
## bus.
func _voice(sound: Dictionary, stream: AudioStreamWAV, reach: float) -> Dictionary:
	var category: StringName = sound["kind"]
	var pitch: float = sound["pitch"]
	var voice := _acquire(category)
	var player: AudioStreamPlayer2D = voice["player"]
	player.stream = stream
	player.volume_db = sound["volume_db"]
	player.pitch_scale = pitch
	player.max_distance = reach
	player.bus = &"Master" if category == TINNITUS else GAME_BUS
	player.global_position = sound["position"]
	var from := float(sound.get("from", 0.0))
	player.play(from)
	voice["started"] = _now
	voice["until"] = _now + (stream.get_length() - from) / pitch + 0.02
	EventBus.post(&"sound", sound)
	return voice


## The focus's ears ring: a looping whine at its position that lasts as long as it is deaf
## (`_hear_stun` keeps it to that).
func _start_tinnitus(data: Dictionary) -> void:
	var deaf := _deaf_left()
	if deaf <= 0.0:
		return
	var loudness := linear_to_db(clampf(deaf / SoundDeafnessConfig.tinnitus_full_s, 0.3, 1.0))
	var at: Vector2 = ((focus as Node2D).global_position
			if focus is Node2D
			else data.get("position", Vector2.ZERO))
	var voice := _play(TINNITUS, SoundGrenades.tinnitus_profile(), { "position": at }, loudness)
	if voice.is_empty():
		return
	voice["until"] = _now + deaf
	_tinnitus = voice
	_tinnitus["db"] = (voice["player"] as AudioStreamPlayer2D).volume_db


## Seconds `focus` stays deaf (0 with no focus, a dead or freed one, or one that cannot be stunned).
func _deaf_left() -> float:
	if focus == null or not is_instance_valid(focus) or "stun" not in focus:
		return 0.0
	return float(focus.stun.view().get("deaf", 0.0))


## Every frame: the muffle closes while `focus` is deaf and lifts when it is not, and the tinnitus
## voice fades with the deafness and is cut when it ends.
func _hear_stun(delta: float) -> void:
	var deaf := _deaf_left()
	var target := 1.0 if deaf > 0.0 else 0.0
	var rate := (
		SoundDeafnessConfig.muffle_attack
		if target > _muffle
		else SoundDeafnessConfig.muffle_release
	)
	var next := move_toward(_muffle, target, rate * delta)
	if next != _muffle and _bus >= 0:
		_muffle = next
		var filter := AudioServer.get_bus_effect(_bus, 0) as AudioEffectLowPassFilter
		AudioServer.set_bus_effect_enabled(_bus, 0, _muffle > 0.0)
		filter.cutoff_hz = exp(
			lerpf(
				log(SoundDeafnessConfig.muffle_open_hz),
				log(SoundDeafnessConfig.muffle_cutoff_hz),
				_muffle,
			),
		)
		set_meta(&"bus_writes", int(get_meta(&"bus_writes", 0)) + 2)
	else:
		_muffle = next
	if _tinnitus.is_empty():
		return
	var player: AudioStreamPlayer2D = _tinnitus["player"]
	if deaf <= 0.0:
		player.stop()
		_tinnitus["until"] = 0.0
		_tinnitus = {}
		return
	_tinnitus["until"] = _now + deaf
	player.volume_db = (float(_tinnitus["db"])
			+ linear_to_db(clampf(deaf / SoundDeafnessConfig.tinnitus_tail, 0.001, 1.0)))
	if focus is Node2D:
		player.global_position = (focus as Node2D).global_position


## The bus the game's voices play on: a low-pass the muffle closes (left open at its start).
func _make_bus() -> void:
	_bus = AudioServer.get_bus_index(GAME_BUS)
	if _bus >= 0:
		return
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	_bus_made = true
	AudioServer.set_bus_name(_bus, GAME_BUS)
	AudioServer.set_bus_send(_bus, &"Master")
	AudioServer.add_bus_effect(_bus, AudioEffectLowPassFilter.new())
	AudioServer.set_bus_effect_enabled(_bus, 0, false)


## How far from `at` the category can still be heard by whoever is looking (the current camera): its
## range, or 0 when `at` is beyond it. With no camera (nothing is looking), everything is in range.
func _reach(category: StringName, at: Vector2) -> float:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return float(SoundConfig.category_range.get(category, 1000.0))
	return reach_from(category, at, camera.get_screen_center_position(), camera.zoom.x)


## `category`'s range (px) for a view centred on `center` at camera `zoom` (`range_at_zoom`), or 0
## when `at` is beyond it.
static func reach_from(
	category: StringName,
	at: Vector2,
	center: Vector2,
	zoom: float = 1.0,
) -> float:
	var reach := range_at_zoom(category, zoom)
	return reach if center.distance_to(at) <= reach else 0.0


## How far `category` carries (px) seen at camera `zoom`: its `SoundConfig.category_range`, growing
## as the camera zooms out when SoundConfig.range_follows_zoom is on. What `reach_from` culls by and
## a loop's voice carries to (`_range`).
static func range_at_zoom(category: StringName, zoom: float = 1.0) -> float:
	var reach: float = SoundConfig.category_range.get(category, 1000.0)
	if SoundConfig.range_follows_zoom and zoom > 0.0:
		reach /= zoom
	return reach


## A variant of `profile` other than the one played last, out of its `category`'s
## `_variant_count`.
func _pick_variant(category: StringName, profile: StringName) -> int:
	var n := _variant_count(category)
	var v := _rng.randi() % n
	if n > 1 and _last_variant.get(profile, -1) == v:
		v = (v + 1) % n
	_last_variant[profile] = v
	return v


## A voice for `category`: the oldest of its own if it is at its cap, else a free one, else a new
## player.
func _acquire(category: StringName) -> Dictionary:
	var cap: int = SoundConfig.category_voices.get(category, 4)
	var count := 0
	var oldest: Dictionary = {}
	var free: Dictionary = {}
	for v: Dictionary in _voices:
		if v["until"] > _now:
			if v["category"] == category:
				count += 1
				if oldest.is_empty() or v["started"] < oldest["started"]:
					oldest = v
		elif free.is_empty():
			free = v
	if count >= cap and not oldest.is_empty():
		(oldest["player"] as AudioStreamPlayer2D).stop()
		oldest["category"] = category
		# A loop cut off for a newer voice is over (`_follow_loops` lets it go).
		oldest["owner"] = ""
		return oldest
	if not free.is_empty():
		free["category"] = category
		free["owner"] = ""
		return free
	var player := AudioStreamPlayer2D.new()
	player.name = "Voice%d" % _voices.size()
	add_child(player)
	var voice := {
		"player": player, "category": category, "until": 0.0, "started": 0.0, "owner": "",
	}
	_voices.append(voice)
	return voice


## Every `[profile, variant]` the service can play: the first variant of each profile, then the
## others. A variant nobody has rendered yet is synthesized when it first plays, a hitch of several
## frames in the middle of a fight.
func library() -> Array:
	var profiles := SoundBank.profiles()
	var out: Array = []
	for profile in profiles:
		out.append([profile, 0])
	for profile in profiles:
		for variant in range(1, _variant_count(_category_of(profile))):
			out.append([profile, variant])
	return out


## How many variants a sound of `category` is drawn from (a category may have more takes than the
## default, `SoundLibraryConfig.category_variants`): what `_pick_variant` chooses between when it
## plays, and what the pre-warm renders for each profile of the category.
func _variant_count(category: StringName) -> int:
	return maxi(
		int(SoundLibraryConfig.category_variants.get(category, SoundLibraryConfig.variants)),
		1,
	)


## The category `profile` plays under: the profile id's first part, but for a vehicle's one-shots
## (`ignition`, `door`, `crash`), which play as `vehicle` (`_vehicle_sound`), and a house door's
## `leaf`, which plays as `door`.
func _category_of(profile: StringName) -> StringName:
	var family := StringName(String(profile).get_slice("/", 0))
	if family == DOOR_FAMILY:
		return DOOR
	return VEHICLE if family in VEHICLE_ONE_SHOTS else family


## Pre-render `pairs` (`[profile, variant]`, those not cached yet, in order) on a worker thread, so
## no sound hitches the first time it plays and no frame pays for the rendering: a sound takes 1.5
## to 33 ms to synthesize. Each finished sound is filed into the bank on the main thread at the next
## frame. A pre-warm still running is finished first.
func warm(pairs: Array) -> void:
	finish_warming()
	var todo := pairs.filter(
		func(pair: Array) -> bool: return not SoundBank.is_cached(pair[0], pair[1])
	)
	if todo.is_empty():
		return
	_warm_stop = false
	_warm_task = WorkerThreadPool.add_task(_render_warm.bind(todo), false, "sound pre-warm")


## Whether a pre-warm is under way (its worker rendering, or its sounds not all filed yet).
func warming() -> bool:
	return _warm_task >= 0


## Wait for the pre-warm's worker to render the rest and file every sound it rendered.
func finish_warming() -> void:
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
		_warm_task = -1
	_file_warmed()


## The pre-warm's worker: render each of `todo` in turn (`SoundBank.render`, which touches nothing
## shared) and hand it to the main thread, until done or told to stop.
func _render_warm(todo: Array) -> void:
	for pair: Array in todo:
		_warm_lock.lock()
		var stop := _warm_stop
		_warm_lock.unlock()
		if stop:
			return
		var entry := SoundBank.render(pair[0], pair[1])
		_warm_lock.lock()
		_warmed.append([pair[0], pair[1], entry])
		_warm_lock.unlock()


## Each frame: file what the pre-warm's worker has rendered since the last, and let its task go once
## it is done.
func _prewarm() -> void:
	if _warm_task < 0:
		return
	var done := WorkerThreadPool.is_task_completed(_warm_task)
	_file_warmed()
	if done:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
		_warm_task = -1


## File the sounds the pre-warm's worker has handed over into the bank (main thread).
func _file_warmed() -> void:
	_warm_lock.lock()
	var rendered := _warmed
	_warmed = []
	_warm_lock.unlock()
	for item: Array in rendered:
		SoundBank.file(item[0], item[1], item[2])


## Stop the pre-warm's worker after the sound it is on and wait for it, as every worker task must be
## waited for (at exit); what it rendered is dropped.
func _stop_warming() -> void:
	if _warm_task < 0:
		return
	_warm_lock.lock()
	_warm_stop = true
	_warm_lock.unlock()
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1
	_warmed.clear()


# --- Loops that follow a vehicle -------------------------------------------------------------


## The key of `vehicle`'s loop of `kind`.
static func _loop_key(vehicle: Variant, kind: StringName) -> String:
	return "%d/%s" % [(vehicle as Object).get_instance_id() if vehicle is Object else 0, kind]


## Start `vehicle`'s loop of `category` (`engine` / `skid`) playing `profile`, unless it already has
## one. It is not culled by range (it lasts, and the listener may come closer): its voice is heard
## up to the category's range, kept current.
func _start_loop(category: StringName, vehicle: Variant, profile: StringName) -> void:
	if not is_instance_valid(vehicle) or not (vehicle is Node2D) or profile == &"":
		return
	var key := _loop_key(vehicle, category)
	if _loops.has(key):
		return
	var entry := SoundBank.sound(profile, _pick_variant(category, profile))
	if entry.is_empty():
		return
	var loop := {
		"vehicle": vehicle,
		"kind": category,
		"profile": profile,
		"level": _level(category, entry),
	}
	var aim := _loop_aim(loop)
	if aim.is_empty():
		return
	loop["pitch"] = aim["pitch"]
	loop["volume_db"] = aim["volume_db"]
	var at := (vehicle as Node2D).global_position
	var voice := _voice(
		{
			"kind": category, "profile": profile, "variant": int(_last_variant.get(profile, 0)),
			"position": at, "volume_db": loop["volume_db"], "pitch": loop["pitch"],
		},
		entry["stream"],
		_range(category),
	)
	voice["until"] = INF  # It plays until it is stopped.
	voice["owner"] = key
	loop["voice"] = voice
	_loops[key] = loop


## Stop `vehicle`'s loop of `category`, if it has one.
func _stop_loop(vehicle: Variant, category: StringName) -> void:
	if is_instance_valid(vehicle):
		_end_loop(_loop_key(vehicle, category))


## End the loop `key` and free its voice.
func _end_loop(key: String) -> void:
	var loop: Dictionary = _loops.get(key, {})
	if loop.is_empty():
		return
	_loops.erase(key)
	_cut(loop["voice"], key)


## Every frame each loop follows its vehicle: its position, and its pitch and level glide toward
## what the vehicle's state asks for. A loop whose vehicle is gone (or whose engine no longer runs),
## or whose voice was cut off, ends.
func _follow_loops(delta: float) -> void:
	if _loops.is_empty():
		return
	var glide := 1.0 - exp(-SoundVehicleConfig.loop_ease * delta)
	for key: String in _loops.keys():
		var loop: Dictionary = _loops[key]
		var voice: Dictionary = loop["voice"]
		var vehicle: Variant = loop["vehicle"]
		var aim := _loop_aim(loop) if is_instance_valid(vehicle) else {}
		if aim.is_empty() or voice.get("owner") != key:
			_end_loop(key)
			continue
		loop["pitch"] = lerpf(loop["pitch"], aim["pitch"], glide)
		loop["volume_db"] = lerpf(loop["volume_db"], aim["volume_db"], glide)
		var player: AudioStreamPlayer2D = voice["player"]
		player.pitch_scale = loop["pitch"]
		player.volume_db = loop["volume_db"]
		player.max_distance = _range(loop["kind"])
		player.global_position = (vehicle as Node2D).global_position


## What `loop` should sound like now, read off its vehicle (duck-typed): { pitch, volume_db }, or {}
## once it should stop (an engine that no longer runs). The engine climbs in pitch with the revs and
## is louder on the throttle and high in the revs; the squeal is as loud as the slide (and the
## speed) and a little higher the harder it slides.
func _loop_aim(loop: Dictionary) -> Dictionary:
	var vehicle: Object = loop["vehicle"]
	var level: float = loop["level"]
	if loop["kind"] == ENGINE:
		if not vehicle.has_method("engine_state"):
			return {}
		var state: Dictionary = vehicle.call("engine_state")
		if not state.get("running", false):
			return {}
		var rpm := clampf(float(state.get("rpm", 0.0)), 0.0, 1.0)
		var throttle := clampf(float(state.get("load", 0.0)), 0.0, 1.0)
		return {
			"pitch": lerpf(
				SoundVehicleConfig.engine_pitch.x,
				SoundVehicleConfig.engine_pitch.y,
				rpm,
			),
			"volume_db": level - SoundVehicleConfig.engine_load_db * (1.0 - throttle)
				+ SoundVehicleConfig.engine_rev_db * rpm,
		}
	if not vehicle.has_method("slip"):
		return {}
	var slip := clampf(float(vehicle.call("slip")), 0.0, 1.0)
	var speed := (float(vehicle.call("speed"))
			if vehicle.has_method("speed")
			else SoundVehicleConfig.skid_full_speed)
	var amount := (clampf(slip / maxf(SoundVehicleConfig.skid_full_slip, 0.01), 0.1, 1.0)
			* clampf(speed / SoundVehicleConfig.skid_full_speed, 0.25, 1.0))
	return {
		"pitch": 1.0 + SoundVehicleConfig.skid_pitch * slip,
		"volume_db": level + linear_to_db(amount),
	}


## How far `category` carries for whoever is looking now: `range_at_zoom` at the camera's zoom
## (none: its plain range).
func _range(category: StringName) -> float:
	var camera := get_viewport().get_camera_2d()
	return range_at_zoom(category, camera.zoom.x if camera != null else 1.0)
