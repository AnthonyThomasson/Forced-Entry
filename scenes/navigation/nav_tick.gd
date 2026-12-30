class_name NavTick extends RefCounted

## The phases of the tick, in order.
enum Phase {
	FURNITURE,
	CHARACTERS,
	DUE,
	DONE,
}

## Navigation domain: one interval tick of a district's updater (`nav_updater.gd`) made in steps, a
## physics frame each, so no frame pays for the whole of it: the footprints of the furniture read a
## few pieces at a time (`NavPieces.Reader.step`: a scan and a cut count per frame, so the cold
## first tick, where every piece is cut, spreads too), then the characters' and the movement checks,
## then the due tiles (`NavDue`: the outlines binned by chunks, the tiles checked a few at a time).
## The work is the same as a tick made at once; only WHEN it is read moves: a later slice reads its
## pieces a frame later than the first, and the tick's answer (the baselines, the tiles due, the
## planning gather) is the updater's some frames after the timer fired (about nine for a steady
## tick of a district, 27 or more when every piece is cut: `tick.md`). A tick found still running
## when the timer fires again is skipped.

## Pieces scanned and cut a frame, outlines binned and tiles checked a frame (work counts, not
## times: the steps are the same on any machine).
const SCAN := 500
const CUTS := 32
const OUTLINES := 400
const TILES := 16

## What the tick found: the furniture's, the stopped vehicles' and the characters' footprints,
## whether any moved since the baselines it was given, and the tiles due (the whole of them only
## once `step` has returned true, and only when `moved`). `walls_due`: furniture or a character
## moved, so the walls that reach the due tiles are read again; for a vehicle alone they are not.
var furniture: Array = []
var vehicles: Array = []
var characters: Array = []
var walls_due := false
var furniture_moved := false
var moved := false
var due: Array[Dictionary] = []
var _region: NavigationRegion3D
var _house: Node2D
var _site: NavSite
var _threshold := 0.0
## The baselines given: the furniture's, the characters', the vehicles'.
var _baselines: Array
var _pieces: NavPieces.Reader
var _scan: NavDue
var _phase := Phase.FURNITURE


## A tick of `region` over `house` (in the tree) against the baselines the updater holds
## (`baselines`: the furniture's, the characters', then the stopped vehicles', none when left
## out): a footprint that moved more than `threshold` px is a move.
func _init(
	region: NavigationRegion3D,
	house: Node2D,
	site: NavSite,
	baselines: Array,
	threshold: float,
) -> void:
	_region = region
	_house = house
	_site = site
	_baselines = baselines.duplicate()
	if _baselines.size() < 3:
		_baselines.append([])
	_threshold = threshold
	_pieces = NavPieces.of(house).reader()


## Do this frame's step; true once the tick is made.
func step() -> bool:
	match _phase:
		Phase.FURNITURE:
			if _pieces.step(SCAN, CUTS):
				furniture = _pieces.walked()
				_phase = Phase.CHARACTERS
		Phase.CHARACTERS:
			var world := _house.get_parent()
			vehicles = NavVehicles.holes(world)
			characters = NavBuilder.character_holes(world)
			furniture_moved = moves(_baselines[0], furniture, _threshold)
			walls_due = furniture_moved or moves(_baselines[1], characters, _threshold)
			moved = walls_due or moves(_baselines[2], vehicles, _threshold)
			if not moved:
				_phase = Phase.DONE
			else:
				_scan = NavDue.new(
					_region, _site, furniture + vehicles, characters,
					NavTiles.walking_at(world),
				)
				_phase = Phase.DUE
		Phase.DUE:
			if _scan.step(OUTLINES, TILES):
				due = _scan.result()
				_phase = Phase.DONE
	return _phase == Phase.DONE


## Whether the footprints `b` differ from `a` enough to warrant a re-bake: a different piece
## count, or any footprint point shifted more than `threshold`. Both come from the same function,
## so points line up one-to-one when the piece count is unchanged.
static func moves(a: Array, b: Array, threshold: float) -> bool:
	if a.size() != b.size():
		return true
	for i in a.size():
		var pa: PackedVector2Array = a[i]
		var pb: PackedVector2Array = b[i]
		if pa.size() != pb.size():
			return true
		for j in pa.size():
			if pa[j].distance_to(pb[j]) > threshold:
				return true
	return false
