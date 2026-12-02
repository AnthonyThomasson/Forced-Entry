class_name LotLamps
## World Generation domain: the lamp posts of a parking lot finished with lamps. One or two
## `streetlight` posts stand on the lot's `lamp_edge` (the band along its back, off its bays,
## aisle and driveway), their arms out over the lot, spawned through `ObjectFactory` so the nav
## bake carves them. A lot's draw is its own, `hash([seed, "lot_lamps", block])`, so the lamps
## shift nothing else. They are the district's `lot_lamps`, never its `streetlights`.

## How far in from each end of the band a post keeps (px).
const END_INSET := 40.0


## The posts of `lot` (shifted, WORLD space), as children of `holder` (in the tree): `[{ pos, node,
## size, block }]`, `pos` in WORLD space and `size` the post's footprint. None unless the lot's
## structure is `lamps`.
static func build(holder: Node2D, lot: Dictionary, district_seed: int) -> Array:
	var band: Rect2 = lot["lamp_edge"]
	if lot["structure"] != "lamps" or not band.has_area():
		return []
	var rng := DistrictLayout.rng_keyed([district_seed, "lot_lamps", lot["block"]])
	var out: Array = []
	for at: Vector2 in _spots(band, rng):
		var definition := ObjectDefinitions.get_definition("streetlight")
		var node := ObjectFactory.spawn(
			definition,
			holder.to_local(at),
			holder,
			{ "facing": lot["street"], "neon": "" },
		)
		out.append({ "pos": at, "node": node, "size": definition["size"], "block": lot["block"] })
	return out


## Where the one or two posts of `band` stand: down its middle, short of its ends by `END_INSET`,
## the one at its middle or the two a quarter in from each end, each a little jittered along it.
static func _spots(band: Rect2, rng: RandomNumberGenerator) -> Array:
	var along := Vector2.RIGHT if band.size.x >= band.size.y else Vector2.DOWN
	var run := maxf((band.size.x if along.x > 0.0 else band.size.y) - END_INSET * 2.0, 0.0)
	var shares: Array = [0.5] if rng.randi_range(1, 2) == 1 else [0.25, 0.75]
	var out: Array = []
	for share: float in shares:
		var offset := share - 0.5 + rng.randf_range(-0.05, 0.05)
		out.append(band.get_center() + along * run * offset)
	return out
