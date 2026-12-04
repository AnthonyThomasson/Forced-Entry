class_name LotFence
## World Generation domain: a parking lot's low fence. A run (a rect, its long side the way the
## fence goes, its short side the fence's depth) is stood as `lot_fence` pieces (`StreetCatalog`)
## through `ObjectFactory`: whole segments and one shorter one, every length a multiple of `STEP`,
## so `DistrictPrewarm` can paint each one's art whatever a lot's size. What the cut leaves over
## (under `STEP`) is shared between the run's two ends.

## The longest segment and the step every segment's length is a multiple of (px).
const SEGMENT := 144.0
const STEP := 16.0
## A run's depth is taken to this (px): a run turned and shifted into its block can come out a
## hair off its own, and a segment's art is cached by its size.
const DEPTH_STEP := 0.01


## Every length a segment can be, shortest first.
static func lengths() -> Array[float]:
	var out: Array[float] = []
	for i in range(1, int(SEGMENT / STEP) + 1):
		out.append(STEP * i)
	return out


## The pieces of `run` (world space), as children of `holder` (in the tree), end to end.
static func build(holder: Node2D, run: Rect2) -> Array:
	var vertical := run.size.y > run.size.x
	var along := Vector2.DOWN if vertical else Vector2.RIGHT
	var depth := snappedf(run.size.x if vertical else run.size.y, DEPTH_STEP)
	var parts := _cut(run.size.y if vertical else run.size.x)
	var total := 0.0
	for length in parts:
		total += length
	var at := run.get_center() - along * total * 0.5
	var pieces: Array = []
	for length in parts:
		var definition := ObjectDefinitions.get_definition("lot_fence").duplicate(true)
		definition["size"] = Vector2(depth, length) if vertical else Vector2(length, depth)
		pieces.append(ObjectFactory.spawn(
			definition,
			holder.to_local(at + along * length * 0.5),
			holder,
			{ "facing": Vector2.RIGHT if vertical else Vector2.DOWN },
		))
		at += along * length
	return pieces


## `length` as segment lengths: whole segments, then the rest down to a multiple of `STEP`.
static func _cut(length: float) -> Array[float]:
	var parts: Array[float] = []
	var left := length
	while left >= SEGMENT:
		parts.append(SEGMENT)
		left -= SEGMENT
	var rest := floorf(left / STEP) * STEP
	if rest > 0.0:
		parts.append(rest)
	return parts
