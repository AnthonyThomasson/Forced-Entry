# Navigation: the bake reads the twins

Side file of `domain-navigation` (`SKILL.md`). ADR 0014 ("The nav bake reads the twins").

The bake's source is the 3D twins of the twin space (`TwinSpace`, interface 29). `NavTwins` is the
reader: `parts(body, grounded)` the `[shape, pose]` of each shape of the body's twin (`TwinSpace.twin_for`, in the tree), `footprints` their plan polygons
(`TwinShapes.footprint_of`), `stamp_of(body)` what a footprint depends on (the twin and its pose), `walls_under(house)` the walls (the group `TwinSpace.WALLS`: a plan handle that reports `wall_segments`, in tree order). A body with no twin has no footprint: a
house with no twin space bakes no walls and no holes, so `MatchBuilder.stage` makes the twin space before it bakes, and a test that adds a piece waits a
frame for its twin.

- **Walls** (`NavSource.walls_of(house, frame)`): the plan footprint of each *grounded* shape of each wall twin (`grounded`: its underside within
  `NavTwins.FLOOR_SLACK` of the floor), moved into the house's frame by `frame * house.global_transform.affine_inverse()` and snapped to whole pixels.
  A wall twin also holds a **lintel** over each doorway (84 to 96 px up): it is not grounded, so it closes no doorway. The bake projects at the plan and never by an agent's height.
- **Holes** (`NavHoles.cut`): the convex hull of each shape's footprint grown by `OBSTACLE_MARGIN` (a polygon offset, corners mitred: a
  rectangle stays one); an upright cylinder (a round piece, a character) is `NavHoles.CIRCLE_SEGMENTS` (10) points round `r + margin`, as the 2D circle
  was (the twin's own 16-sided disc moved ambush posts and broke recorded AI fights). A tipped piece's twin is tilted: the hull of what its parts reach.
- **Caches** (`NavPieces`, `NavHoles.hull_of`): a hull is cut again when its stamp (twin and pose) changes. A hit does not change a piece's twin, so a
  shot-up piece's hole stays its full footprint, and a wall's dent is already in its twin (`WallTwin`).
- **A footprint moved by hand** (a 2D piece's `global_position` set by a test) reaches its twin up to `TwinSpace.PARK_SPREAD` frames later: wait for it, or move the twin.
- **What it moved** (measured at b2777f4b against the 2D-collider read it replaced; the old test went with the colliders, its figures are recorded in
  `tests/_navigation/bake_baseline.gd` and `navigation/bake_matches_recorded_colliders` (+ `_house`) reproduces them from the twins: a district, seed 7, and a
  house, seed 1 `garage_home`): the same walls (count, bounds and area, dented or not); the same holes but for a piece hung on a wall (a menu board, a
  mirror, a towel rail), which carves its twin's depth (about half its collider's), the rest equal to a pixel; the navmesh area within 0.5 % and a polygon
  fewer (889 against 888; the house 114 against 113); every recorded route (90 on the district) found, none over 3 % longer or shorter. It also checks the walls
  against each `Wall`'s own outlines, the navmesh's clearance from them and every doorway open on a walls-only bake.
- Found by group, not engine type: the walls by `walls`, the pieces by `TwinSpace.PIECES`; a fallen door's `fallen_footprint` is polygon data on the door.

## What `furniture_holes` keeps

- `furniture_holes` (`NavHoles.furniture`, a tracker per house, a `Reader` per read) keeps each piece's hull with what it was cut from (its twin
  and the twin's pose, `NavTwins.stamp_of`), and cuts only a piece whose twin moved, turned or tipped, or that was twinned or added; a
  quiet tick reads one transform a piece and walks no tree. A footprint a script moves by hand reaches the twin up to
  `TwinSpace.PARK_SPREAD` frames later. The pieces are found again (`find_children`) only after one
  was added under the house (`SceneTree.node_added`) or left it, so the order is a walk's. `NavHoles.plain` cuts every piece afresh, the reference
  (`furniture_holes_cache_matches_recut_test.gd`, `furniture_holes_follow_the_pieces_test.gd`; `NavHoles.walks` and `cuts` count the work, `reset_counts` zeroes them, registered with the `StaticLedger` at each bump);
  the simplified outline is pinned to the plain
  version by `outline_simplify_matches_plain_test.gd`. Tile binning likewise remembers an outline's bounds by its contents:
  unchanged outlines cost no new measurement, while any moved point makes a fresh key.
