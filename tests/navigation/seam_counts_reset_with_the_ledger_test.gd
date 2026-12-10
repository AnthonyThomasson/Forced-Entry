extends GameTest
## Navigation: the welds' fault counts (`NavSeams.unsplit_total`) are reset by the `StaticLedger`
## (interface 11), where the first fault registers it. A real bake has no fault, so this welds a
## made-up one: a tile whose one polygon lies wholly on its border, beside a tile with a vertex
## there the polygon lacks, so the edge cannot be split and is counted (and logged).

## The two tiles' side (plan px) and where the second has its own border vertex.
const SIDE := 64.0
const CUT_AT := 16.0


func describe() -> Dictionary:
	return {
		"name": "The weld's fault count is reset with the ledger",
		"tags": ["statics", "ledger", "seams", "log"],
		"timeout": 4.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	t.verdict.expect_log("NavSeams: an edge to cut lies in one line", 2)
	var holder := Node3D.new()
	t.world.add_child(holder)
	var flat := _tile(holder, Rect2(0, 0, SIDE, SIDE), [
		Vector2(SIDE, 0), Vector2(SIDE, SIDE), Vector2(SIDE, SIDE / 2),
	])
	var beside := _tile(holder, Rect2(SIDE, 0, SIDE, SIDE), [
		Vector2(SIDE, 0), Vector2(2 * SIDE, 0), Vector2(2 * SIDE, SIDE), Vector2(SIDE, SIDE),
		Vector2(SIDE, CUT_AT),
	])
	var since := StaticLedger.mark()
	NavSeams.weld([flat, beside])
	var counted := NavSeams.unsplit_total
	holder.queue_free()
	await t.frames(2)
	t.check(counted > 0, "premise: the weld counted an edge it could not split (%d)" % counted)
	StaticLedger.restore(since)
	t.expect_eq(NavSeams.unsplit_total, 0, "the ledger reset the count")


## A tile over `rect` under `holder`, baked to the one polygon `ring`.
func _tile(holder: Node3D, rect: Rect2, ring: Array) -> NavigationRegion3D:
	var tile := NavigationRegion3D.new()
	tile.enabled = false
	tile.set_meta(NavTiles.RECT_META, rect)
	holder.add_child(tile)
	var poly := NavigationPolygon.new()
	poly.vertices = PackedVector2Array(ring)
	poly.add_polygon(PackedInt32Array(range(ring.size())))
	NavSeams.take(tile, poly)
	return tile
