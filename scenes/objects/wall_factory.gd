class_name WallFactory
## Objects domain: where doorways cut a room's walls (interface 2). The walls themselves are built
## through `BuildingWalls`.

const WallScript = preload("res://scenes/objects/wall/wall.gd")


## The doorways in `doors` (`{ pos, width }`, one point on a wall's centerline each) that lie on one
## of `rect`'s walls, as `Wall.openings` takes them. A door whose point is on no wall of
## `rect` is skipped.
static func openings_for(rect: Rect2, doors: Array) -> Array:
	var cut: Array = []
	for door in doors:
		var p: Vector2 = door["pos"]
		var width: float = door["width"]
		var within_x := p.x > rect.position.x and p.x < rect.end.x
		var within_y := p.y > rect.position.y and p.y < rect.end.y
		if within_x and is_equal_approx(p.y, rect.position.y):
			cut.append({
				"side": WallScript.Side.TOP,
				"offset": p.x - rect.position.x,
				"width": width,
			})
		elif within_x and is_equal_approx(p.y, rect.end.y):
			cut.append({
				"side": WallScript.Side.BOTTOM,
				"offset": p.x - rect.position.x,
				"width": width,
			})
		elif within_y and is_equal_approx(p.x, rect.position.x):
			cut.append({
				"side": WallScript.Side.LEFT,
				"offset": p.y - rect.position.y,
				"width": width,
			})
		elif within_y and is_equal_approx(p.x, rect.end.x):
			cut.append({
				"side": WallScript.Side.RIGHT,
				"offset": p.y - rect.position.y,
				"width": width,
			})
	return cut
