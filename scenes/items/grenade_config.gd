class_name GrenadeConfig

## Tuning for the grenades (Items domain). Static vars, like the other config holders, so a test or
## tool can change them (tests restore them with `set_static`). One row per kind, by kind id
## (`GrenadeItem.kind`); the spec behind every number is `docs/grenades.md` (G1 to G19). The burst
## (`Explosion.frag` / `Explosion.stun`, Projectile System) takes the effect numbers as a
## `BlastSpec` (`blast_spec`), which a thrown grenade makes as it is thrown.
##
## Row keys, both kinds:
##   name           display name (HUD, and how the AI words it).
##   slot           the inventory slot / number key it lives in (`ItemRegistry`).
##   fuse           seconds from release to the burst (there is no cooking).
##   windup         seconds of drawn-back arm between the click and the grenade leaving the hand.
##   max_range      farthest (px) a throw first touches down; aimed past it, it comes down here and
##   rolls on a little.
##   throw_speed    px/s across the floor the arm can give it: a lob's apex is the lowest that gets
##                  it to the aim at or under this speed (a nearer aim is a gentler, flatter throw).
##                  740 so that a throw of `max_range` (550 px) is the arc of a standing release
##                  (72 px up) peaking near 90 px, about the walls' height (a faster arm would
##                  throw it flat, a slower one lob it over the roof).
##                  The height it leaves the hand at is the thrower's posture's
##                  (`BodyHeights.release`).
##   restitution    share of its velocity a bounce keeps (the floor's and a wall's).
##   friction       px/s² the floor skids it to a stop with.
##   art_size       the art's footprint (px): width across, length from base to fuze.
##   looks          how it is drawn, per weapon style (`ItemArt.style`: `police` issue, taped
##                  `scrap`, `pipe`; a style with no row draws `default_style`'s): `painter` (in the
##                  hand, in flight and at rest, items/art/), the colours of its `shell`, its fuze
##                  or `cap` and the `lever` held down in the hand, and of the marks the painter
##                  draws (`light` / `light2`, `trim`, `rust`, `tape`, `wire`, `band`, `fuse`),
##                  `finish` the shell's surface. Looks only.
## Frag only:
##   blast_radius, kill_radius, blast_damage   full damage out to `kill_radius`, falling linearly to
##   0 at `blast_radius`. blast_impulse  shove at the blast point (`apply_impulse` units), falling
##                  off with distance like the damage (furniture, living characters, ragdolls);
##                  `blast_max_speed` (px/s) caps the speed it gives a light body (a chair), mass x
##                  speed.
##   fragments, fragment_damage, fragment_speed, fragment_range, fragment_penetration   the real
##   projectiles it throws, as 3D rays from the burst point over the upper hemisphere.
##   fragment_flatness   how near level they fly: each one's elevation has `sin = q^flatness` for a
##                  draw `q` in [0, 1) spread evenly over the fragments (1 = even over the sphere's
##                  solid angle; 6 puts about two thirds under 6 degrees, an eighth over 25, as a
##                  shell's do). With `fragments` and `fragment_damage` it is tuned so an exposed
##                  standing body loses (HP, after the hit zone's share) what it lost when the
##                  fragments flew level at a drawn height, at each distance within 15% (G8),
##                  while 9% of the hits reach the torso and the head (a vest has fragments to
##                  stop: O9). A flatter fan keeps the distance law and lands nearly all on the
##                  feet; a steeper one spreads the hits up the body and thins them out faster
##                  with distance.
## Stun only:
##   flash_radius, flash_full, max_blind   blinded by sight within `flash_radius` (full inside
##   `flash_full`) for up to `max_blind` s. flash_cover_reach   a wall always stops the flash; a
##                  piece of furniture taller than the character only when the character is within
##                  this many px of it (hunched right against it): light comes round and over one
##                  that is not at its face.
##   bang_radius, max_deaf, wall_factor   deafened and disoriented by range for up to `max_deaf` s
##   (x`wall_factor` through a wall). point_blank, point_blank_damage   the only damage a stun does.
const PoliceGrenadePainter = preload("res://scenes/items/art/police_grenade_painter.gd")
const ScrapGrenadePainter = preload("res://scenes/items/art/scrap_grenade_painter.gd")
const PipeGrenadePainter = preload("res://scenes/items/art/pipe_grenade_painter.gd")

## The rows, by kind id (the keys above).
static var grenades: Dictionary = {
	&"stun": {
		"name": "Stun grenade", "slot": 7, "fuse": 1.5, "windup": 0.3, "max_range": 550.0,
		"throw_speed": 740.0, "restitution": 0.35,
		"friction": 700.0, "flash_radius": 400.0, "flash_full": 100.0, "max_blind": 5.0,
		"flash_cover_reach": 30.0, "bang_radius": 350.0, "max_deaf": 6.0, "wall_factor": 0.4,
		"point_blank": 30.0, "point_blank_damage": 5.0, "art_size": Vector2(6.0, 11.0),
		"looks": {
			&"police": {
				"painter": PoliceGrenadePainter, "finish": "metal",
				"shell": Color(0.36, 0.38, 0.42), "cap": Color(0.15, 0.16, 0.18),
				"lever": Color(0.55, 0.57, 0.60), "light": Color(1.0, 0.16, 0.12),
				"light2": Color(0.22, 0.48, 1.0), "trim": Color(0.88, 0.90, 0.92),
			},
			&"scrap": {
				"painter": ScrapGrenadePainter, "finish": "metal", "shell": Color(0.62, 0.55, 0.42),
				"cap": Color(0.22, 0.19, 0.16), "lever": Color(0.50, 0.42, 0.34),
				"rust": Color(0.58, 0.29, 0.12), "tape": Color(0.68, 0.68, 0.64),
			},
			&"pipe": {
				"painter": PipeGrenadePainter, "finish": "metal", "shell": Color(0.78, 0.16, 0.14),
				"cap": Color(0.39, 0.39, 0.375), "lever": Color(0.52, 0.52, 0.50),
				"band": Color(0.92, 0.90, 0.86), "wire": Color(0.80, 0.46, 0.20),
			},
		},
	},
	&"frag": {
		"name": "Frag grenade", "slot": 8, "fuse": 3.0, "windup": 0.3, "max_range": 550.0,
		"throw_speed": 740.0, "restitution": 0.35,
		"friction": 700.0, "blast_radius": 250.0, "kill_radius": 120.0, "blast_damage": 60.0,
		"blast_impulse": 12_000.0, "blast_max_speed": 700.0, "fragments": 40,
		"fragment_damage": 12.0, "fragment_flatness": 6.0, "fragment_speed": 3600.0,
		"fragment_range": 500.0, "fragment_penetration": 0.4, "art_size": Vector2(8.0, 10.0),
		"looks": {
			&"police": {
				"painter": PoliceGrenadePainter, "finish": "metal",
				"shell": Color(0.36, 0.38, 0.42), "cap": Color(0.52, 0.54, 0.58),
				"lever": Color(0.55, 0.57, 0.60), "light": Color(1.0, 0.16, 0.12),
				"light2": Color(0.22, 0.48, 1.0), "trim": Color(0.88, 0.90, 0.92),
			},
			&"scrap": {
				"painter": ScrapGrenadePainter, "finish": "metal", "shell": Color(0.36, 0.38, 0.24),
				"cap": Color(0.52, 0.54, 0.58), "lever": Color(0.50, 0.42, 0.34),
				"rust": Color(0.58, 0.29, 0.12), "tape": Color(0.68, 0.68, 0.64),
			},
			&"pipe": {
				"painter": PipeGrenadePainter, "finish": "metal", "shell": Color(0.52, 0.52, 0.50),
				"cap": Color(0.39, 0.39, 0.375), "lever": Color(0.52, 0.52, 0.50),
				"wire": Color(0.80, 0.46, 0.20), "fuse": Color(0.85, 0.15, 0.12),
			},
		},
	},
}
## The weapon style a grenade is drawn in when its `looks` has no row for its `ItemArt.style`.
static var default_style: StringName = &"police"
## A landing slower than this speed into the surface (px/s) is not a bounce but the grenade rolling
## to a stop.
static var min_hop_speed: float = 40.0
## Fall acceleration of a thrown grenade (px/s²): about 16 m/s², a throw's snappier than a real
## one's.
static var gravity: float = 680.0
## The highest a lob's centre peaks in the open (px, about 3.5 m): where no roof stands over the
## thrower or the aim (outdoors, in a roofless shell) a steep drop behind low cover is possible.
## Under a roof (a room's, `Floor.roofed`) the roof is the ceiling (`GrenadeArc`): a lob peaks
## under it, by the grenade's size and `ROOF_SLACK`. Only a real ceiling caps a lob (D11a,
## `docs/grenades.md`).
static var max_apex: float = 150.0
## A thrown grenade's size against walls and what it strikes (px).
static var radius: float = 3.0
## Spin deceleration of a thrown grenade on the floor (rad/s²).
static var spin_friction: float = 14.0


## The row for `kind` (empty for an unknown id).
static func row(kind: StringName) -> Dictionary:
	return grenades.get(kind, {})


## How `kind` is drawn in weapon `style`: its `looks` row, `default_style`'s for a style it has none
## for (empty for an unknown kind).
static func look(kind: StringName, style: StringName) -> Dictionary:
	var looks: Dictionary = row(kind).get("looks", {})
	return looks.get(style, looks.get(default_style, {}))


## The kind living in inventory slot `slot`, or &"" when none does.
static func kind_in_slot(slot: int) -> StringName:
	for kind: StringName in grenades:
		if int(grenades[kind].get("slot", -1)) == slot:
			return kind
	return &""


## Every grenade's inventory slot, lowest first.
static func slots() -> Array:
	var out := []
	for kind: StringName in grenades:
		out.append(int(grenades[kind].get("slot", -1)))
	out.sort()
	return out


## What a grenade of `kind` does when it bursts: the effect numbers of its row as the typed spec
## `Explosion.frag` / `Explosion.stun` take, a copy of the row as it stands now. The one place those
## keys are read for the burst; a key the row has not (all of them, for an unknown kind) leaves the
## spec's own default.
static func blast_spec(kind: StringName) -> BlastSpec:
	var source := row(kind)
	var spec := BlastSpec.new()
	var blast := spec.blast
	blast.radius = float(source.get("blast_radius", blast.radius))
	blast.kill_radius = float(source.get("kill_radius", blast.kill_radius))
	blast.damage = float(source.get("blast_damage", blast.damage))
	blast.impulse = float(source.get("blast_impulse", blast.impulse))
	blast.max_speed = float(source.get("blast_max_speed", blast.max_speed))
	var fragments := spec.fragments
	fragments.count = int(source.get("fragments", fragments.count))
	fragments.damage = float(source.get("fragment_damage", fragments.damage))
	fragments.speed = float(source.get("fragment_speed", fragments.speed))
	fragments.max_range = float(source.get("fragment_range", fragments.max_range))
	fragments.penetration = float(source.get("fragment_penetration", fragments.penetration))
	fragments.flatness = float(source.get("fragment_flatness", fragments.flatness))
	var flash := spec.flash
	flash.radius = float(source.get("flash_radius", flash.radius))
	flash.full = float(source.get("flash_full", flash.full))
	flash.max_blind = float(source.get("max_blind", flash.max_blind))
	flash.cover_reach = float(source.get("flash_cover_reach", flash.cover_reach))
	var bang := spec.bang
	bang.radius = float(source.get("bang_radius", bang.radius))
	bang.max_deaf = float(source.get("max_deaf", bang.max_deaf))
	bang.wall_factor = float(source.get("wall_factor", bang.wall_factor))
	bang.point_blank = float(source.get("point_blank", bang.point_blank))
	bang.point_blank_damage = float(source.get("point_blank_damage", bang.point_blank_damage))
	return spec


## What a grenade of `kind` tells whoever holds it or watches it fly, from `source` (its row; a
## thrown grenade passes the row it was thrown with; none: the kind's row here, what the AI reads of
## a grenade no one holds, such as one an entry may throw in):
## `{ kind, max_range, danger_radius, fuse, flash_cover_reach, max_blind }`. `flash_cover_reach` is
## INF for a frag (furniture shields from its blast at any distance); `max_blind` (s) is the longest
## a stun blinds anyone, 0 for a frag. The one place this dictionary is made:
## `GrenadeItem.throw_stats()` and `ThrownGrenade.throw_stats()` both return it, and the AI reads it
## (a held one's through `Character.inventory.throw_stats`, one no one holds by `stats_of(kind)`)
## instead of keeping a copy of the numbers.
static func stats_of(kind: StringName, source: Dictionary = {}) -> Dictionary:
	if source.is_empty():
		source = row(kind)
	return {
		"kind": kind,
		"max_range": float(source.get("max_range", 0.0)),
		"danger_radius": float(source.get("blast_radius", source.get("flash_radius", 0.0))),
		"fuse": float(source.get("fuse", 0.0)),
		"flash_cover_reach": float(source.get("flash_cover_reach", INF)),
		"max_blind": float(source.get("max_blind", 0.0)),
	}
