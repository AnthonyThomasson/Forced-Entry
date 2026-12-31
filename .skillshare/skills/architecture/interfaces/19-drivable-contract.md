19. **Character ↔ Vehicle: the drivable contract** (`scenes/vehicle/`; spec `docs/vehicles.md`)
    - **The character's side.** `character.use` (`character/character_use.gd`, `CharacterUse`) composes the Vehicles domain's
      `CharacterVehicleUse` (`vehicle/character_vehicle_use.gd`) and forwards opaque calls: `use.try_interact()` (Space; refused while dead; seated it gets out, on foot it boards by
      the door whose handle is nearest when a vehicle's door is the thing nearest the mouse, else it works the chair or standing house door that is,
      interfaces 8, 24), `nearest_door_distance(point) -> float` (on `CharacterVehicleUse`: how far the outline of the nearest vehicle with a door a character
      on foot could board by is, `INF` with none or riding; `use.interact_target()` weighs it against a chair and a house door), `use.vehicle() -> Node` (the vehicle it is boarding,
      riding in or leaving; null on foot) and `use.is_in_vehicle()` (seated only: what `Passage` asks of a driver, 31, and a test read). The character steps the component once a
      physics frame right after its controller (`control(delta)`), so a ride overrides that frame's intent, and calls `abandon()` from the character's death (`health`'s `_die`)
      (the ride ends where the body is). While a ride lasts (`is_active()`: from the Space press to the last step out) `use.is_busy()` is true
      and `use.try_interact()` / `use.interact_with` are refused.
    - **What the Vehicles domain calls on the character.** On the walk to the door its controller fields `movement.move_input` /
      `movement.aim_point` / `movement.run_input` (7); from the driver's seat it reads `movement.move_input` / `movement.run_input` as the
      drive intent. The ride API: `use.set_ride_pose(at, toward, fold, step := Vector2.ZERO)` (world point, facing, fold 0 standing .. 1
      seated, `step` the legs' motion through the vehicle's frame in px/s so a carried body does not walk at the vehicle's speed). The first
      pose cancels a reload, puts the held item away (`inventory.current_item()` null) and disables the collision shape; the fold is the
      drawn crouch fold (`posture.drawn_fold()` reads it). `use.end_ride()` puts it back on its own feet. It also reads `facing`,
      `radius`, `movement.speed`, `global_position`; for a character it strikes (a body in the group `characters`, 7) it reads `health.is_dead`,
      `health.current`, `velocity`, `get_mass()` and calls `apply_impulse` and, through `Hittable.of` (3), `health.take_damage(amount)`. After a ride the vehicle goes to
      `use.keep_clear_of(body)` (as in 8: the collision exception is dropped once the body is clear); boarding the vehicle just left calls
      `use.stop_clearing(body)`.
    - **A dead body is ground for the wheels** (`docs/vehicles.md` V13). An awake vehicle knows the characters with
      `health.is_dead` whose `health.blood_origin()` is near (each a few steps old at most), and each wheel asks `anatomy.lie_height(at, soft := 0.0) -> float`: how high
      (px above the floor) the body lies at the world plan point `at`, its sides eased to nothing over `soft` px; 0 where it does not
      lie, and while alive. A body still falling counts by the parts that are down. It is a read: nothing of the body is pushed or woken.
    - **The vehicle** (`vehicle.gd`, the plan handle, a plain `Node2D` in the groups `vehicles` and `TwinSpace.BODIES` / `HARD`, of a free 3D body on its suspension, `VehicleBody`, which leads it: driving, collisions and mass are the 3D body's; `linear_velocity`, `angular_velocity` and `sleeping` on the footprint answer through it; `mass` / `get_mass()` are its kind row's, and a shove goes through `Knockback.push`, 5): `doors() -> Array` (`[{ id, kind`
      (`swing` / `slide` / `rear`)`, seat, handle, open` (0..1)`, hinge, angle, offset }]`, world space), `seats() -> Array`
      (`[{ id, occupant }]`), `driver() -> Node`, `can_board(character, door_id) -> bool` (the checks of `board`, changing nothing) and `board(character, door_id) -> RefCounted` (the ride, or null when that door cannot be used
      now), `exit(character) -> bool`, `drive_input(character, throttle, steer, handbrake)` (driver only, engine running), and the reads
      `speed()` (px/s, unsigned), `engine_state()` (`{ running, rpm, load }`), `slip()` (0 while the tyres grip), `wheel_angle()`,
      `brake_lights()`, `still_for()` (game s it has stood still: 0 while it moves, INF until it first moves; a nudge, under
      `VehicleDriveConfig.nudge_speed` and `nudge_slack`, is no movement; Navigation reads it, 9), the `rested` signal (its per-frame work has just been switched off; Navigation reads it, 9), `view_zoom_out()` (`VehicleDriveConfig.zoom_out` × speed / top speed: how far a camera following someone aboard zooms
      out).
    - **Its other contracts:** checkpoint lines (31), hittable (3), `Deformation` dents / debris / impulse (4), pushable (5), the `vehicle` / `engine` / `skid` topics (10),
      its painters (12). At rest (asleep, engine off, no door moving) it does no per-frame work: its physics processing is off (Navigation reads it, 9) until a wake
      of its 3D body, a door set moving or a boarding. General's camera reads `target.use.vehicle().view_zoom_out()` duck-typed (`has_method`), never
      `VehicleDriveConfig`; `player_controller.gd` calls `use.try_interact()` on `Keybinds.INTERACT` (Space). A match parks them (Main's
      `MatchVehicles`, `docs/vehicles.md` V9), as do the sandbox and the tests; World-Gen and the AI do not know them;
      Navigation finds them by the group `vehicles` (9).
