class_name CheckpointSignConfig
## Objects domain, the sizes (px) of a checkpoint's "DISTRICT EXIT" sign and the neon column that
## hangs beside it, and where they stand from the arm's line. Both lie to the north of their post,
## tipped toward the camera, so their words read upright at any side of the district. A
## `class_name` holder of `static var`s (ADR 0003), read as `CheckpointSignConfig.<name>`.

## The board's width and depth, its underside's height and its thickness, and how far it tips.
static var board: Vector2 = Vector2(74.0, 58.0)
static var board_height: float = 78.0
static var board_thickness: float = 3.0
## How far the rust strips along the board's top and bottom edges stand out past it.
static var lip: float = 2.0
static var tilt: float = 22.0
## The sign's two posts: how far either side of its middle, their radius and height.
static var posts: Vector3 = Vector3(28.0, 3.0, 76.0)
## The more the sign and the column stand out from a wall that lies south of them (at the
## district's east and west), whose top would else hide their near edge from the camera.
static var south_clear: float = 8.0
## A font pixel (px) for the small and the big word.
static var word_px: Vector2 = Vector2(1.5, 2.5)
## How far the sign stands on the city's side of the arm's line (toward the street), and the
## column's two places from that line: on the city's side, and, where its panel would hang over
## the barriers there, past it (negative); and how far in from the other wall face it stands.
static var behind_arm: float = 130.0
static var column_behind: Vector2 = Vector2(170.0, -130.0)
static var column_in: float = 25.0
## The column's post, the height its panel hangs at and the panel's size.
static var column_post: float = 62.0
static var column_hang: float = 66.0
static var column_panel: Vector2 = Vector2(18.0, 60.0)
## The room a walker needs beside a post on their way (body radius and post radius, px).
static var walk_clear: float = 17.5
