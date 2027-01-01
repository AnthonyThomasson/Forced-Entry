31. **Objects → Vehicles, Character, General: security checkpoints** (`objects/checkpoint/`, `general/passage.gd`, `vehicle/vehicle_passage.gd`).
    - **The record** (World Generation: `domain-worldgen` (`checkpoints.md`)). `DistrictReads.get_checkpoints(district) -> Array`, a
      copy of one per checkpoint in `place` order, `[]` for a lone house: `{ place (0 to 7), road (curb bays' numbering), outward,
      frame, half, left, right, side, arm_y, mouth_y, end_y, line_y, booth: Rect2, gate: { from, to, y }, points: { people: { appear,
      disappear, gate_in, gate_out, join }, cars: { appear, disappear, wait_in, wait_out, join, leave } }, link: { node, path } }`;
      `half` through `gate` in the record's own frame (below), `points` and `link` in world space
      (what each point is: `docs/checkpoints.md` CP22). `get_checkpoint_ground(district)`
      (test read): `{ place, floors, back: { rect, node } }` each. The gate's waiting points keep clear of its sweep
      (`CheckpointPartConfig.sweep_margin`, `gate_swing`).
    - **Building one.** `CheckpointFactory.spawn(record: Dictionary, parent: Node) -> Checkpoint`: the moving parts of one checkpoint,
      shut, its unseen line (`arm_in` / `arm_out` (`CheckpointArm`), `gate` (`CheckpointGate`), `line` (`CheckpointLine`)), the still
      hardware at the arm (`CheckpointHardware.build(record, checkpoint)`) and the still far end, sign and floodlights
      (`CheckpointTunnel.build(record, checkpoint)`). The district spawner builds one per record, under the district's node
      `Checkpoint <place>` (which also holds the building closing its tunnel); no read returns it. It reads of the record `booth`,
      `place`, `frame` (own frame -> world: origin on the outer street's edge at the middle of the driving lanes, -y out of the
      district, x right looking out and +x the lane out (traffic keeps right), quarter turns, never mirrored) and, in that frame in
      px, `half`, `left` / `right` (the opening's wall faces), `side` (-1 / 1: the booth and gate's side), `arm_y`, `mouth_y`,
      `line_y`, `end_y`, `gate` (`{ from, to, y }`), and, in world space, `link.path`.
    - **A part** (`CheckpointPart`): `request_open(by) -> bool` (the gate: a living civilian; an arm: a vehicle one drives with no
      fighter aboard; anything else, null too: false, nothing changed), `request_close()` (nothing else shuts it; it waits for its sweep
      to clear, and reopens for a living person or vehicle coming under it), `is_open()`, `open_amount()` (0 shut .. 1 open, eased), signal `changed`. A mesh
      follows `open_amount()`: an arm lifts `CheckpointPartConfig.arm_lift` rad about its pivot, the gate swings
      `CheckpointPartConfig.gate_swing` rad out about its hinge. Each is hittable (3) and takes nothing; it is no door, interactable or
      pushable.
    - **The still hardware** (`CheckpointSolid`, children of the `Checkpoint` named `motor_post_in` / `_out`, `rest_post`,
      `latch_post`, `hinge_post`, `booth`, `side_barrier_<n>`, `exit_barrier_<n>`, `city_barrier_<n>`, `side_fence`,
      `booth_fence`, `gate_fence`; `kind`, `size`): barriers and fence close the other sidewalk, both road edges and the gaps beside
      the arms and gate. Each is hittable (3), stops every round and takes nothing; chain-link and the posts but the motor posts
      are seen through, as the gate's mesh is. None is a door, interactable or pushable, and none is carved into the nav map. All
      stand on `TWIN_WORLD` but the rest post between the lanes, on `TWIN_WALKOVER`, so no car snags on it.
    - **What shows it** (27, 20). `CheckpointMeshes.register` (through `ObjectMeshes.register`) claims the parts, the still pieces
      and the line (no mesh); a part's mesh is carried on its twin, so it follows the pose, and pieces alike share a mesh. The booth
      and each motor post give a light (`get_lights`); a motor post's is its arm's lamp, red until the arm is up, then green
      (`lights_changed`).
    - **The topic** (10): `&"checkpoint"` `{ position (pivot or hinge), part (&"arm" / &"gate"), stage, duration (s a whole open or shut takes) }`, stage `open`, `opened`,
      `close`, `closed` or `reopen`. A refused request posts nothing. Audio voices them (`domain-audio`).
    - **Who passes** (`Passage`, statics, duck-typed). A **fighter** is a character not of the civilian faction. `is_civilian(body)` (a
      living one), `is_fighter(body)`, `vehicle_may_pass(vehicle)` (a living civilian sits at its wheel, `use.is_in_vehicle()`, not as it walks up, climbs in or
      gets out, and no seat holds a fighter). Unseen
      lines are the group `Passage.LINES`, each answering `slab()` and `beyond()` (world polygons): `Passage.on_or_past(tree, polygon)`,
      `Passage.astride(tree, polygon)`, `Passage.bars_point(tree, point, radius)`.
    - **In the twin space** (29; `ObjectTwins.register` adds `CheckpointTwins`). A part's body is a `CheckpointPartBody` on `TWIN_WORLD`,
      driven by the part. A shut arm also has a still wall on `PhysicsLayers.TWIN_BARRIER` (128), masked by every vehicle's body:
      a car would ride over the boom alone. So has each straight run of jersey barriers (`CheckpointSolid.join` makes the run,
      `stopper_shape` on its first, or on a barrier in no run: the feet and joints as one box to 46 px): a foot, just over a raised hull, is a ramp, and the end
      of one across a joint catches a hull sliding along. A run's wall names its first barrier as its `TwinSpace.OWNER_META` and
      `VehicleContacts` asks the layer too, so a crash into it counts; every barrier's own twin is in the group `TwinSpace.WALLED`,
      which `TwinSpace` excepts from colliding with vehicles' bodies and those contacts pass by, so the run is one body to a vehicle (a
      hull sunk into the wall by a crash would else still catch a foot's end). An arm's wall has no owner (the boom
      is what is met). The line is a still wall on `PhysicsLayers.TWIN_UNSEEN` (64), in no line or surface mask:
      only a fighter's walk (Character) and a barred vehicle (Vehicles) add it to their mask.
    - **Vehicles' side** (19; the vehicle's `passage`, `VehiclePassage`). The line is solid to a vehicle `vehicle_may_pass` refuses, an
      empty one too; it asks whenever a seat changes hands, as a 3D body is built, and each frame the vehicle works (none at rest,
      `docs/vehicles.md` V11) except of an empty one already barred and clear of the line, on the same 3D body. One astride the
      line as it becomes barred passes until wholly clear; one only resting against it
      (`VehiclePassage.TOUCH` px into it) is not astride, and a fighter still boards that one.
      `can_board` / `board` refuse a fighter a vehicle on the line or past it, and no door lets one stand there. A fighter part way
      out when its door's stand point comes to be past the line goes back to its seat and chooses a door again. A car that bears a
      fighter onto the line stops as on a wall, whether the fighter stands or walks into it.
