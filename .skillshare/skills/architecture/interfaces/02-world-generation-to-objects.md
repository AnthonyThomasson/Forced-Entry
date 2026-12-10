2. **World Generation → Objects** (the only way world-gen makes entities)
   - What an emptied piece carries (`PieceCarries`): `interfaces/28-piece-heights.md`.
   - `ObjectPrewarm` (`objects/object_prewarm.gd`, static): the district pre-warm's flat `PixelArt.warm` requests of
	 Objects' art. `DistrictPrewarm` says what a district needs; options, trims, finish and carried items are Objects'.
	 - `ObjectPrewarm.pieces(rows: Array, palettes: Dictionary) -> Array`: each catalogue row with an art, either way round, in
	   its colour and the tones `palettes` (`{ material: [Color] }`) gives its `material`, in each trim (a kind's, a street
	   sign's, a neon tube's), with its `overhang`.
	 - `ObjectPrewarm.segments(definition, sizes) -> Array`: one row cut to each canonical size.
	 - `ObjectPrewarm.clutter(definition, sizes) -> Array`: a clutter row at each size in every detail variant `v`;
	   `ObjectPrewarm.DETAIL_VARIANTS` (6) is the count `RoomDresser` draws from.
	 - `ObjectPrewarm.carried(rows, item_of: Callable) -> Array`: what the emptied pieces among `rows` carry (`item_of(key)`
	   the item's row), either way round, in every colour of a `palette`.
	 - `ObjectPrewarm.structure(floors, wall: Dictionary, thicknesses) -> Array`: the `wall` row's cap at each thickness, then
	   each floor row's tile.
	 - `ObjectPrewarm.street(road_widths, crossing_reach, glyph_length, crossing_widths := [], words := []) -> Array`: per
	   distinct road width the worn crossings (width x `crossing_reach`), then lane glyphs (one lane x `glyph_length`);
	   `crossing_widths` get crossings alone, `words` (the loading zones') lie along a lane, every way.
   - `DoorFactory.spawn(opening: Dictionary, definition: Dictionary, parent: Node) -> Door` — a hinged door in a doorway (interface 24).
	 `definition` (`DoorCatalog`, via `WorldGen.door_definition`): `name`, `material` (`hollow` / `solid` / `steel` / `glass`, a key of
	 `DoorMaterialConfig.materials`), `style` (`flush`, `panelled`, `plank`, `riveted`, `peephole`, `panes`), `color`. `opening`: `pos` (the
	 doorway's centre), `hinge` (the world point on the jamb the leaf turns about), `swing_into` (unit vector into the room it swings
	 into), optionally `name` and `angle` (degrees from shut it starts at, default 0).
   World-Gen owns the *catalogue*; Objects owns the *field schema* and turns a plain definition dict into a node. World-Gen never
   touches an object's fields.
   - `ObjectFactory.spawn(definition: Dictionary, position, parent, opts) -> Node` — `opts`: `name`, `rotated`, `color`, `facing`, `neon`
	 (`"cyan"` / `"magenta"` / `""`: the piece's neon trim or screen; omitted, Objects picks per piece for a share of the light-giving
	 pieces, from where it stands). Two definition fields shape a piece beyond its look: `anchored` (true: a solid piece frozen static, no
	 push, kick, round or blast shoves or turns it; it is still struck, darkened and throws debris) and `overhang` (`{ size, reach }`: an
	 overhead part beyond the footprint, shown by the piece's 3D mesh (painter `part: "overhang"`), no collider; `piece.look.overhang`,
	 `overhang_rect() -> Rect2` its area in the piece's frame (empty for none), read by the mesh and the street lamp's light;
	 `fade_under: true`: the 3D render fades it while a character stands under it: awning, glyph sign).
   - `ObjectFactory.spawn_on(definition: Dictionary, base: Node2D, offset: Vector2, parent: Node, opts) -> Node` — a small item (`ItemsCatalog`) set on `base`'s top, `offset` px from its origin; its body starts at `ObjectFactory.top_at(base, point) -> float` (px above the floor: a ray down against the twin space, so an item already there raises it) and settles asleep; `opts.rest_at` (px above the floor) sets where it is put down when the caller knows it, instead of the top (an emptied piece's carried item: `PieceCarries`, set by World-Gen's `RoomItems`) (`docs/stacked-items.md`).
   - `ObjectFactory.flat_top(base: Node2D) -> Dictionary` — `{ top: Rect2, raised: Array[Rect2] }` in `base`'s parent space: the rect of `base`'s main flat top (the widest part) and the rects of the parts that rise over it (a counter's backsplash); an item set against one leans on it, so World-Gen keeps an item's footprint inside `top` and off `raised`.
   - `BuildingWalls.new(parent: Node, thickness: float, style: Dictionary)` (`objects/building_walls.gd`) — one building's walls, floors and
	 wear (a house, a district shell, Testing's arena or layout); `style` is the wall cap's look (`art`, `color`, `art_opts`; empty = a flat
	 gray line). It holds its rooms itself, and buildings under one parent know nothing of one another. Rects are in `parent`'s space.
	 - `BuildingWalls.add_room(rect: Rect2, doorways: Array, name) -> Node` — the room's `Wall`, with those of the `{ pos, width }` `doorways` that lie on
	   it cut in. A wall two rooms share is built once: the room added first owns it, the other's `Wall` keeps the stretch as a segment
	   (doorways stay cut) with no collider, 2D or 3D, and no lintel over a doorway there (`Wall.has_segment`).
	 - `BuildingWalls.add_floor(rect: Rect2, definition: Dictionary, name, roofed := false) -> Node` — a room's floor (`FloorFactory.spawn`, below), before
	   or after `add_room`, or with no walls at all.
	 - `BuildingWalls.add_wear(rect: Rect2, clusters: Array, name) -> Node2D` — a room's wear (one node per room), added once every room and floor stands
	   (a floor added after it gets no wear); a `rect` no `add_room` added asserts. `clusters`: `{ pos, wall, seed }` each (centre, the free stretch of wall `[a, b]` it is by or `[]`, the
	   seed of its marks, in `parent`'s space). World-Gen places the clusters; Objects decides each one's marks from the room's floor
	   definition and draws them.
	   In the 3D render (27) the same marks are decals on the room's surfaces: the room's `Floor` and `Wall` get the node as their `wear`
	   property, a wall that owns a shared stretch a mark lies on gets it in `neighbour_wear`, and the wear node (`RoomWear`) answers
	   `floor_marks()` (`[texture, rect, kind]` each) and `wall_marks()` (`{ kind, v, at, dir, normal, length }` each: where a mark stands on
	   the wall's centre line and which face it is on). Its `DecalLayer` takes a mark's `kind` (`add(texture, rect, kind)`) and answers
	   `decals()`; the street's `StreetMarks` layer does too. Objects' meshes read them (`domain-objects/meshes.md`); World-Gen touches none
	   of it.
   - `WallFactory.openings_for(rect: Rect2, doors: Array) -> Array` — the `{ pos, width }` doorways on `rect`'s walls as `{ side, offset,
	 width }` (World-Gen reads which walls a doorway is on). `Wall.Side` is the enum of `side`.
   - `FloorFactory.spawn(rect: Rect2, definition: Dictionary, name, parent) -> Node` — a room's floor or a piece of the street (no
	 collider). Definition: `art`, `color`, `material`, `art_opts`, optionally `sound_surface` (false: registers no `SoundSurface`, the
	 street), `marks` (the street's, interface 30:
	 `interfaces/30-street-marks.md`), `tile_from` (the
	 point in `parent`'s space its repeating tile starts from, neighbours share a grid) and `light_layer` (`"street"`: the
	 piece is lit by the street's lights only, interface 20).
   - `DecalFactory` (`objects/decals/decal_factory.gd`): decals on the floor, no collider, nothing registered; World-Gen gives
	 where and what, Objects makes the data and the 3D render shows it. `stencil(rect: Rect2, spec: Dictionary, decal_name, parent) -> Node2D` — a floor stencil (a plain `StencilDecal` node at `rect`'s corner, its flat picture the `texture` property)
	 over `rect` in `parent`'s space; `spec`: `text` (one line per line), laid in yellow and black hazard stripes round the edge,
	 the words in stencil letters inside; painted upright on a canvas the size of the area (it reads the same however the building is
	 turned), over the floors laid before it; the node joins the group `DecalFactory.STENCIL_GROUP`, which `ObjectMeshes.track(follower)`
	 (Main's 3D view, Art's `MeshFollower`) shows as a decal. A tower's shadow is the sun's.
