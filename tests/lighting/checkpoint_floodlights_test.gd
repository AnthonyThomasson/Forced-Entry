extends GameTest
## Ticket #344: a checkpoint has two sodium floodlights over its pavements, a stuttering tube over
## its tunnel mouth and a light on its sign, all of the street's, none casting a shadow. The tube
## stutters and the floods hold, with no piece running a script per frame. Real records.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
const Probe := preload("res://tests/_lighting/lighting_3d_probe.gd")
## How long (s) the lights are watched: the tube's first burst comes within 4.5 s.
const WATCH := 9.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's floodlights hold and its tunnel tube stutters",
		"description": "Each checkpoint gives four street lights, two sodium floods, the tube and "
			+ "the sign's; the tube's energy stutters, the floods' stays, and no piece processes.",
		"tags": ["checkpoint", "lighting", "3d", "flicker"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.switch(&"lighting.enabled", true)
	s.set_static(WorldGenCheckpointConfig, &"count", 3)


func run(t: TestContext) -> void:
	var records := Tunnel.records()
	if not t.require(records.size() == 3, "three checkpoints (%d)" % records.size()):
		return
	var checkpoints: Array = []
	for record: Dictionary in records:
		checkpoints.append(await Tunnel.spawn(t, record))
	var lighting := Probe.light(t)
	if lighting == null:
		return
	await t.frames(3)
	var floods: Array = []
	var tubes: Array = []
	for i in checkpoints.size():
		var pieces := Tunnel.pieces(checkpoints[i])
		_check_pieces(t, records[i], lighting, pieces)
		for piece: Node2D in pieces:
			if piece.part == &"flood":
				floods.append_array(Probe.lights_of(lighting, piece))
			elif piece.part == &"tube":
				tubes.append_array(Probe.lights_of(lighting, piece))
	await _check_rhythm(t, floods, tubes)


## Four lights, each the street's and shadowless, the floods over the two sides of the road and the
## tube just past the mouth toward the city; no piece processes.
func _check_pieces(
	t: TestContext,
	record: Dictionary,
	lighting: WorldLighting3D,
	pieces: Array,
) -> void:
	var name := "place %d" % record["place"]
	var at := {}
	for piece: Node2D in pieces:
		t.check(
			not piece.is_processing() and not piece.is_physics_processing(),
			"%s: the %s runs no script per frame" % [name, piece.part],
		)
		var spots: Array = at.get(piece.part, [])
		spots.append_array(_spots(t, record, lighting, piece))
		at[piece.part] = spots
	_check_floods(t, record, at.get(&"flood", []))
	var tube: Array = at.get(&"tube", [])
	if t.check(tube.size() == 1, "%s has a tube light (%d)" % [name, tube.size()]):
		var depth: float = tube[0].y - record["mouth_y"]
		t.check(depth > 0.0 and depth < 60.0, "%s: it hangs at the mouth (%.0f)" % [name, depth])
	t.check(at.get(&"sign", []).size() == 1, "%s has a light on its sign" % name)


## Where the lights of `piece` stand (the record's own frame), each the street's and shadowless.
func _spots(
	t: TestContext,
	record: Dictionary,
	lighting: WorldLighting3D,
	piece: Node2D,
) -> Array:
	var name := "place %d: a %s light" % [record["place"], piece.part]
	var out: Array = []
	for light: OmniLight3D in Probe.lights_of(lighting, piece):
		t.check(Probe.street_of(light), "%s is the street's" % name)
		t.check(not light.shadow_enabled, "%s casts no shadow" % name)
		out.append(Tunnel.own(record, Probe.ground_of(light)))
	return out


## Two floodlights inside the opening, one over each side of the road.
func _check_floods(t: TestContext, record: Dictionary, floods: Array) -> void:
	var name := "place %d" % record["place"]
	if not t.check(floods.size() == 2, "%s has two floodlights lit (%d)" % [name, floods.size()]):
		return
	t.check(floods[0].x * floods[1].x < 0.0, "%s: one over each side of the road" % name)
	var mouth: float = record["mouth_y"]
	var inside := Rect2(record["left"], mouth, record["right"] - record["left"], -mouth)
	for spot: Vector2 in floods:
		t.check(inside.has_point(spot), "%s: a flood hangs inside the opening (%v)" % [name, spot])


## Over `WATCH` s every tube dips far under its own level and every flood holds it.
func _check_rhythm(t: TestContext, floods: Array, tubes: Array) -> void:
	var lows := {}
	var highs := {}
	var until := t.time + WATCH
	while t.time < until:
		for light: OmniLight3D in floods + tubes:
			lows[light] = minf(lows.get(light, INF), light.light_energy)
			highs[light] = maxf(highs.get(light, 0.0), light.light_energy)
		await t.frames(1)
	for light: OmniLight3D in floods:
		t.check(highs[light] - lows[light] < 0.01, "a floodlight holds (%.2f)" % lows[light])
	for light: OmniLight3D in tubes:
		t.check(
			lows[light] < highs[light] * 0.6,
			"the tube stutters (%.2f to %.2f)" % [lows[light], highs[light]],
		)
