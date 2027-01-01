extends RefCounted
## Shared reads of the security checkpoint tests (not a test itself):
## `const Checkpoints := preload("res://tests/_worldgen/checkpoint_probe.gd")`. The numbers are the
## spec's own (the ticket, #344), not the code's.

## The most checkpoints a district has: the two ends of the four roads between blocks.
const PLACES := 8
## The roads between blocks, as curb bays number them: 1 and 2 run along y, 5 and 6 along x.
const INNER_ROADS_ALONG_Y := [1, 2]
const INNER_ROADS_ALONG_X := [5, 6]


## `"<road> <outward>"` of each of `records`: the road end each stands at.
static func ends(records: Array) -> Array:
	return records.map(
		func(r: Dictionary) -> String: return "%d %s" % [r["road"], r["outward"]],
	)


## The distinct values of `values`.
static func distinct(values: Array) -> Array:
	var out: Array = []
	for value: Variant in values:
		if not out.has(value):
			out.append(value)
	return out
