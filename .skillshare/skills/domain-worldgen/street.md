# The street and its lamps (`house_spawner.gd`, `street_lamps.gd`; interface 1)

The street ring of a lone house and its lamps; a district's streets and lamps are `district.md`.

- `HouseSpawner._street`: a sidewalk ring `WorldGenStreetConfig.sidewalk` deep hugging the rooms' bounds and asphalt out to
  `reach`, four strips each (top and bottom span the corners), through `FloorFactory` from `GeneralCatalog.STREET`: `sound_surface:
  false` (footsteps stay `outdoor`) and `light_layer: "street"` (lit only by the street lamps, the flashes and the sky,
  `docs/lighting.md` L4). Each carries `marks` `{ seed, edges, lane }` and a shared `tile_from`, so slab joints meet.
- `HouseSpawner._streetlights` (the run and the door rule are `StreetLamps`, which a district's sidewalks share): along the front sidewalk, spaced and jittered by `streetlight_every` / `streetlight_jitter`, each
  post `streetlight_curb` in from the curb with its arm over the road; every other one is a neon `street_sign`, the rest
  `streetlight`s: solid `anchored` posts with an `overhang`, spawned through `ObjectFactory` under a `Street Lamps` node of the
  house, so the nav bake carves them.
- **The door rule** (`_door_zones`, `_clear_of_doors`, reading each doorway's `outward`): no part of a lamp (post square and
  overhang) comes within `streetlight_door_clear` of a front or exit doorway's centre or into the strip straight out of one
  (`streetlight_door_strip_*`). A lamp that would is dropped, not moved. Its own RNG, `hash([run seed, "streetlights"])`
  (`tests/worldgen/streetlight_placement_test.gd`).
- The house carries what it placed as metadata, read through interface 1: `rooms`, `openings`, `doors`, and, for tests, `clutter`,
  `wear`, `street`, `streetlights`, `lobbies` (the `get_*` reads).
