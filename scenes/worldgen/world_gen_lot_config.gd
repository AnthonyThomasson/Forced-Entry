class_name WorldGenLotConfig
## World Generation domain tuning: a district's surface parking lots (DistrictLots). A
## `class_name` holder of `static var`s, read as `WorldGenLotConfig.<name>`; there is no instance
## and no autoload.

## Lots at all: off, a district is built with none.
static var enabled: bool = true
## The seed gives from `count.x` to `count.y` of the nine blocks a lot.
static var count := Vector2i(2, 3)
## A bay of each variant, px: across (x) and nose to tail (y). A compact bay takes a car (220 x
## 110) with a few px to spare. A standard bay is wide enough for a car to open both its front
## doors (54.06 px out) with its neighbour parked anywhere against the line they share, up to
## the paint's far edge, so it is at least 110 + 2 x 54.06 + `line_width` = 222.1 across; a large
## one likewise for a van's (260 x 125) front-left door (51.26 px), at least 125 + 2 x 51.26 +
## `line_width` = 231.5. No size depends on the neighbour's variant.
static var bay_sizes := {
	"compact": Vector2(126.0, 240.0),
	"standard": Vector2(226.0, 240.0),
	"large": Vector2(236.0, 280.0),
}
## How often each variant is drawn, `[variant, weight]`, past the one of each every lot has.
static var variant_weights := [["compact", 2.0], ["standard", 2.0], ["large", 1.0]]
## How many bays, from x to y: in the one row of a lot along a street (never under three, one of
## each variant), and in each of the two rows of a lot whose aisle runs into the block (never under
## two).
static var bays_per_row := { "single": Vector2i(3, 4), "double": Vector2i(2, 3) }
## A lot's bays are angled: off, every lot is straight (`worldgen.lot_angles`, for a test whose
## seeded world must stay as it was).
static var angles: bool = true
## How often a lot's bays lie at each angle to its aisle (degrees, 90 = straight, nose-in), `[angle,
## weight]`, drawn per lot from a stream of its own so no other draw shifts.
static var angle_weights := [[90, 2.0], [45, 1.0], [60, 1.0]]
## The aisle's width (px) by the angle of its bays: at least a van's (125) and a margin, never
## under 150, and for an angled bay the aisle over the sine of its angle at least a car's length
## (220), so a car backing out along its bay's axis has room before the aisle's far edge: 160 /
## sin 45 = 226, 195 / sin 60 = 225.
static var aisles := { 90: 170.0, 60: 195.0, 45: 160.0 }
## The driveway's width (px): at least a van's width (125) and a margin.
static var driveway: float = 160.0
## A driveway's mouth, kept clear of lamps and clutter: the driveway and this much (px) either
## side, across the whole sidewalk.
static var mouth_margin: float = 24.0
## The band (px) round a lot's bays and aisle, but for the street side: a fence or a lamp stands in
## it.
static var edge: float = 24.0
## How deep (px) a fence run is: the `lot_fence` piece's depth.
static var fence_depth: float = 10.0
## A bay's painted line (px wide), centred on the bay's side or back.
static var line_width: float = 4.0
## What a lot is finished with, `[structure, weight]`: `open` (asphalt and lines), `lamps` (lamp
## posts on its back edge) or `fence` (a low fence on its sides away from the street and the tower).
static var structure_weights := [["open", 1.0], ["lamps", 1.0], ["fence", 1.0]]
## How often a lot's paint is worn.
static var worn_chance: float = 0.5
