class_name VehiclePaintConfig
## Vehicles domain tuning: the paint a parked vehicle is given, `[colour, weight]` rows per kind
## (drawn with `WeightedPick`).

## Weighted paint colours by vehicle kind.
static var colors := {
	&"car": [
		[Color("#d1d1c7"), 3.0], [Color("#9b9ea3"), 3.0], [Color("#3a3c40"), 3.0],
		[Color("#1c1d20"), 3.0], [Color("#9e211f"), 1.0], [Color("#26365c"), 1.0],
		[Color("#2f4a3a"), 1.0], [Color("#a08c68"), 1.0],
	],
	&"van": [
		[Color("#d1d1c7"), 5.0], [Color("#9b9ea3"), 2.0], [Color("#3a3c40"), 1.0],
		[Color("#b98d2a"), 1.0],
	],
}
