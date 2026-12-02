extends RefCounted
## A fingerprint of a district's whole layout (`DistrictLayout.compute`), for a test that a district
## is built as it was before a change: the same text for the same blocks, lots, street floors (every
## field, the mark keys too), landings, shells, extent and road widths. `curbs` (a later key) is not
## in it.


## The layout `layout` as one number.
static func of(layout: Dictionary) -> int:
	var parts: Array = []
	for key: String in ["blocks", "lots", "streets", "landings", "shells", "extent", "roads"]:
		parts.append(str(layout[key]))
	return "|".join(parts).hash()


## The digest of the district of `district_seed` as it stands.
static func seed_of(district_seed: int) -> int:
	return of(DistrictLayout.compute(district_seed, ""))
