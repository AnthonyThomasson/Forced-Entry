# Loading zones (`DistrictLoading`, `WorldGenCurbConfig`)

Side file of `curbs.md`: the zones lie on the parked sides it describes. Rules and tests: `docs/parking.md` P28 to P35.

- **Loading zones** (`district_loading.gd`, `DistrictLoading`; on with `WorldGenCurbConfig.loading`, test switch
  `worldgen.loading`, and `enabled`). Every block without a lot gets one; nothing is drawn from an RNG. `DistrictLayout.compute`
  runs `sided(choose_all(seed), blocks)` (the front door's side of each such block is parked, `with_side`), lays the grid, and
  `place(grid, blocks) -> { zones, bands, outlines, short }`; while any block is `short` of room it `grow`s that block's track
  along its front street (`block.room`, `GROWTH` 40 px; `_plain_keys` erases it, so mark keys do not move) and lays the grid
  again. A zone's free stretches (`_stretches`) are its segment less 100 px at each end (the longer of `crossing_reach` and
  `sidewalk`, plus `margin`: it may reach into the junction approach), the tower door strips, the lot mouths and the front
  door's own strip, which always splits them (`_spot`: past the door the way traffic drives, else before it). Then
  `DistrictCurbs.plan` keeps its bays off the zones and notches each zone into an extension (`_holes`). A zone is
  `loading_length` by the lane, a curb bay's record with `variant` and `kind` `loading`; `compute` reports `zones` and
  `zone_bands`.
- **Zone paint.** `DistrictLoading.paint(loading, tiles)` puts `zone_paint` `{ lines, words }` on the parked asphalt floors a zone
  lies on: a line inside each end and one inside the road side (`road_line`, shared with the bays' paint), and the word `WORD`
  at the zone's centre, reading along its `facing`, on the one floor that holds most of the zone. `DistrictStreets` hands it as
  `marks.zones` (interface 30).
- **Sidewalk strips.** With loading on, `DistrictLayout._block_pieces` lays the sidewalk along each side with a notch
  (`_notched`) as a strip of its own (`_stripped`, the piece's `strip`), cut at `lane_tile_max` and sliced at the notches' and
  the extensions' ends (`_kerbed`), so only it is cut and, in a district of drawn plans (none forced), no sliver is left; it stops at a lot less than `STRIP_JOIN` (16) past
  it. `DistrictStreets._welded` makes built floors that meet share their side in 32 bits, with loading on or off.
