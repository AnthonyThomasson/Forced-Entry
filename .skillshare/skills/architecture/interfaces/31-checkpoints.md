31. **Objects → Vehicles, Character, General: security checkpoints** (`objects/checkpoint/`, `general/passage.gd`, `vehicle/vehicle_passage.gd`).
    - **The record** (World Generation: `domain-worldgen` (`checkpoints.md`)). `DistrictReads.get_checkpoints(district) -> Array`, a
      copy of one per checkpoint in `place` order, `[]` for a lone house: `{ place (0 to 7), road (curb bays' numbering), outward,
      frame, half, left, right, side, arm_y, mouth_y, end_y, line_y, booth: Rect2, gate: { from, to, y }, points: { people: { appear,
      disappear, gate_in, gate_out, join }, cars: { appear, disappear, wait_in, wait_out, join, leave } }, link: { node, path } }`;
      `half` through `gate` in the record's own frame (below), `points` and `link` in world space. `get_checkpoint_ground(district)`
      (test read): `{ place, floors, back: { rect, node } }` each. The gate's waiting points keep clear of its sweep
      (`CheckpointPartConfig.sweep_margin`, `gate_swing`).
    - **Building one.** `CheckpointFactory.spawn(record: Dictionary, parent: Node) -> Checkpoint`: the moving parts of one checkpoint,
      shut, and its unseen line: `arm_in` / `arm_out` (`CheckpointArm`), `gate` (`CheckpointGate`), `line` (`CheckpointLine`). It reads
      of the record `place`, `frame` (own frame -> world: origin on the outer street's edge at the middle of the driving lanes,
      -y out of the district, x right looking out, quarter turns, never mirrored) and, in that frame in px, `half`, `left` / `right`
      (the opening's wall faces), `side` (-1 / 1: the booth and gate's side), `arm_y`, `line_y`, `end_y`, `gate` (`{ from, to, y }`).
    - **A part** (`CheckpointPart`): `request_open(by) -> bool` (the gate: a living civilian; an arm: a vehicle one drives with no
      fighter aboard; anything else, null too: false, nothing changed), `request_close()` (it waits for its sweep to clear, and reopens
      for a living person or vehicle coming under it), `is_open()`, `open_amount()` (0 shut .. 1 open, eased), signal `changed`. A mesh
      follows `open_amount()`: an arm lifts `CheckpointPartConfig.arm_lift` rad about its pivot, the gate swings
      `CheckpointPartConfig.gate_swing` rad out about its hinge. Each is hittable (3) and takes nothing; it is no door, interactable or
      pushable.
    - **The topic** (10): `&"checkpoint"` `{ position (pivot or hinge), part (&"arm" / &"gate"), stage, duration (s a whole open or shut takes) }`, stage `open`, `opened`,
      `close`, `closed` or `reopen`. A refused request posts nothing. Audio voices them (`domain-audio`).
    - **Who passes** (`Passage`, statics, duck-typed). A **fighter** is a character not of the civilian faction. `is_civilian(body)` (a
      living one), `is_fighter(body)`, `vehicle_may_pass(vehicle)` (a living civilian sits at its wheel, `use.is_in_vehicle()`, not as it walks up, climbs in or
      gets out, and no seat holds a fighter). Unseen
      lines are the group `Passage.LINES`, each answering `slab()` and `beyond()` (world polygons): `Passage.on_or_past(tree, polygon)`,
      `Passage.astride(tree, polygon)`, `Passage.bars_point(tree, point, radius)`.
    - **In the twin space** (29; `ObjectTwins.register` adds `CheckpointTwins`). A part's body is a `CheckpointPartBody` on `TWIN_WORLD`,
      driven by the part. A shut arm also has a still wall on `PhysicsLayers.TWIN_BARRIER` (128), masked by every vehicle and no query:
      a car would ride over the boom alone. The line is a still wall on `PhysicsLayers.TWIN_UNSEEN` (64), in no line or surface mask:
      only a fighter's walk (Character) and a barred vehicle (Vehicles) add it to their mask.
    - **Vehicles' side** (19; the vehicle's `passage`, `VehiclePassage`). The line is solid to a vehicle `vehicle_may_pass` refuses, an
      empty one too; it asks each frame and whenever a seat changes hands. One astride the line as it becomes barred passes until wholly clear;
      one only resting against it (`VehiclePassage.TOUCH` px into it) is not astride, and a fighter still boards that one.
      `can_board` / `board` refuse a fighter a vehicle on the line or past it, and no door lets one stand there. A fighter part way
      out when its door's stand point comes to be past the line goes back to its seat and chooses a door again. A car that bears a
      fighter onto the line stops as on a wall, whether the fighter stands or walks into it.
