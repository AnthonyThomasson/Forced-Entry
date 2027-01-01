---
name: domain-vehicle
description: Use when editing scenes/vehicle/ or working on cars and vans: driving feel, getting in and out, doors and seats, collisions and harm, vehicle art.
---

# Vehicles domain

A drivable **car** and **van** (one scene each, inheriting `vehicle.tscn`). `sandboxes/vehicle_sandbox.gd`, the tests (`TestSetup.vehicle`) and `match_vehicles.gd` (V9; `VehiclePaintConfig`) place them; the nav map carves a stopped one (V10). Spec, rule by rule with its tests: `docs/vehicles.md` (V1 to V13, with the numbers). Tests: `tests/vehicle/`, probed through `tests/_vehicle/` (`vehicle_probe.gd`, `vehicle_frame_probe.gd`, `vehicle_ride_probe.gd`, `vehicle_street_probe.gd`, `vehicle_bump_probe.gd`; `domain-testing`) plus `tests/audio/vehicle_*`, `tests/general/camera_zooms_out_driving_test.gd`, `tests/general/space_vehicle_key_test.gd`.

```
player_controller (Space) ─▶ Character.use.try_interact (when a vehicle's door is the thing nearest the mouse: `use.interact_target()`) ─▶ CharacterVehicleUse ─▶ vehicle.board(character, door) ─▶ VehicleBoarding (the ride)
VehicleBoarding ──(movement.move_input / aim_point, use.set_ride_pose, use.end_ride)──▶ Character;  seated driver: move_input / run_input ─▶ vehicle.drive_input
VehicleBody._integrate_forces (3D) ─▶ suspension.step (VehicleSuspension), drive.step (VehicleDrive), suspension.lean_by, contacts.remember   /   vehicle._physics_process ─▶ contacts.read (VehicleContacts: shape queries) ─▶ crash events, characters struck
```

## Files

| File | Role |
|---|---|
| `vehicle.gd` | Root `Node2D`, the plan handle (no `class_name`; group `vehicles`) of the 3D body that leads it: set-up, the old rigid reads and writes answered by it (`linear_velocity`, `angular_velocity`, `sleeping`), pushable (`get_mass`; a no-op `apply_impulse`), the drivable contract (interface 19), the hittable contract, its parts (`cabin`, `drive`, `contacts`, `row`), `still_for()` by `vehicle_rest.gd`; idle at rest (`at-rest.md`). `vehicle_events.gd` posts every `vehicle` event. |
| `vehicle_body.gd` (`VehicleBody`) | The vehicle's truth: a `LedBody` (29) in the twin space (`TwinSpace.leader_of`) on its `suspension`, the drive stepped in its `_integrate_forces` in plan space, `push` / `plan_velocity` as a piece's; its own `wake`. |
| `vehicle_suspension.gd` (`VehicleSuspension`) | V13: each wheel's spring and ground, which wheels the drive acts through, the driving lean, the tilt cap (`body.md`). |
| `vehicle_ground.gd` (`VehicleGround`) | V13: what a wheel stands on: the floor, a flat fallen door's leaf, a dead body's thickness (`body.md`). |
| `vehicle_cabin.gd` (`VehicleCabin`) | Doors, seats and whose ride is whose (`take_seat` starts a ride, `release` ends it). |
| `vehicle_passage.gd` (`VehiclePassage`) | Whether a checkpoint's unseen line stops it, and whether a fighter may board (interface 31). |
| `vehicle_drive.gd` | The bicycle model, stepped in `_integrate_forces`; the drive `intent`, engine, skids. `tyre_solve.gd` (`TyreSolve`) is one step's sideways solve. |
| `vehicle_contacts.gd` (`VehicleContacts`) | Contacts and harm (V6): `read`/`remember` around the drive's step, `apply` in `_physics_process`. |
| `vehicle_door.gd` | One door: eased open amount, pose, stand and entry points, `is_clear`. |
| `vehicle_boarding.gd` | One character's ride: a timed phase machine (`Phase`, `Pose`), from Space to the last step out. |
| `character_vehicle_use.gd` | The character's component (`CharacterUse.attach`): picks the door, steps the ride, abandons it on death. |
| `vehicle_twins.gd` (`VehicleTwins`) | The builder of the `VehicleBody` for General's twin space (29): the outline from the underside (V13: `clearance` between the axles, the drawn sill at nose and tail) to `VehicleMeshConfig.heights[kind].belt` and the cabin (`looks.roof`, `roof_half`) on to the roof, on `PhysicsLayers.TWIN_VEHICLE`; under the underside, a static `Skirt` on `TWIN_SKIRT` for lines and what lands. Dents are in neither. One source for heights: `VehicleMeshConfig.heights` (the prop car and the mirror read it). Tests: `tests/vehicle/twin_vehicle_follows_test.gd`, `vehicle_heights_are_one_source_test.gd`. |
| `art/` | The painters and the 3D mesh: read `art.md` before touching them. |
| `vehicle_config.gd` (`VehicleConfig`) | `kinds` row per kind (`car`, `van`: size, mass, engine, axles, grips, `seats`, `doors`) and `looks` row per kind (the painters' proportions). Shared numbers: `VehicleBoardingConfig`, `VehicleDoorConfig`, `VehicleDriveConfig`, `VehicleSuspensionConfig`, `VehicleCollisionConfig`, `VehicleArtConfig`, `VehicleMeshConfig` (the 3D heights and part sizes). |

**Frames.** Rotation 0 = nose toward +x; the vehicle's own frame has x forward, y to its right. Every door, seat, axle and `looks` entry is in that frame. Art is painted in Art's canonical frame (front toward +y) and drawn turned by `BODY_TURN`.

## Body, suspension and driving (V5, V13)

The collider, the wheels' springs and the bicycle model, with their gotchas: `body.md`. Read it before touching any of them.

## Doors, seats and the ride (V1 to V4)

- Door kinds: `swing`, `slide`, `rear` (swings out behind). The van's side and rear-right doors share the seat `cargo_right`: taking one makes the other's seat taken.
- The open amount is linear in time and read eased (`amount()`), a close gathering speed into the slam. `update(delta)` returns true on the frame a closing door shuts, and the vehicle posts the close then.
- `is_clear(vehicle, rider, radius)` asks the twin space (29) for the swept sector or slide track, then the rider's cylinder at the stand point; anything solid blocks.
- **Picking the door** (`CharacterVehicleUse.try_use_vehicle`, reached through `use.try_interact()` when a vehicle's door is what Space acts on: `use.interact_target()` weighs `nearest_door_distance(aim)`, the gap from the mouse to the outline of a vehicle with a door it `can_board` or `INF`, against the objects and a house door in reach, interfaces 8, 24): seated → `vehicle.exit`; on foot → the doors of every vehicle in the group `vehicles` within `door_reach` and moving slower than `board_max_speed`, nearest first; those it `can_board` (the same checks as `board`, changing nothing), the first whose `board(character, door)` returns a ride wins. `board` refuses at speed, a taken seat, a character already riding or a blocked door, and adds a collision exception character → vehicle.
- The ride is stepped by `CharacterVehicleUse.control` after the controller, so it overrides that frame's intent. The pose phases ease in the vehicle's frame (a moving vehicle carries the pose) and hand the character `use.set_ride_pose(point, facing, fold, step)`; `step` is the motion through the vehicle's frame, so the legs step with the pose, not the vehicle. The phases (`Phase`) are in `vehicle_boarding.gd`; V3 and V4 describe them.
- **Death** (`CharacterHealth._die` → `abandon()`) frees the seat, leaves the door as it is and calls `use.end_ride()`. The character's collision shape is disabled with `set_deferred` at the first ride pose and enabled at `use.end_ride`; the exception covers the walk to the door before that.
- **After the ride** the vehicle goes to the character's `use.keep_clear_of(body)` (interface 19): the exception stays until the character's circle (+`CharacterUse.CLEAR_MARGIN`) no longer overlaps, so stepping out never shoves the vehicle. Boarding it again calls `use.stop_clearing(body)`.

## Contacts and harm (V6)

What a vehicle touches, strikes and is stopped by: `contacts.md`.

## Hittable (interface 3) and events (interface 10)

`get_surface()` is metal from the row. `take_hit` shoves, dents (its own list through `Deformation`, no chunks) and throws debris (`take_blast` adds a burst's shove); no destruction; riding occupants (no shape) are not hit through it.

Events: `&"vehicle"` (`stage`: `ignition`, `door_open`, `slide_open`, `door_close`, `slide_close`, `crash`, `bump_character`), `&"engine"` (`start` / `stop`: `drive.start_engine` / `stop_engine`), `&"skid"` (`drive.update_skid()`, hysteresis `skid_start_slip` / `skid_stop_slip`). Audio voices them and follows the loops by duck-typed `engine_state()`, `slip()` and `speed()` (`domain-audio`). The camera reads `use.vehicle().view_zoom_out()` duck-typed (`VehicleDriveConfig.zoom_out`).

## Gotchas

- **Floor under a vehicle is finite.** Where no floor slab is, the twin space's ground plane holds the wheels, and it reaches only about 1000 px from the origin: anything driving further out needs slabs.
- **Floors come in the same build as parked cars.** A parked vehicle is set down once, on its first physics frame (`VehicleBody._physics_process`): a floor laid later under a sleeping vehicle is not felt until something wakes it.
- **A body added this frame is not in the space yet** (the 2D footprint, nor its 3D body: the twin space builds that on the next update), so a shape query (`is_clear`, a probe's ray) on that frame misses it, and `linear_velocity` set on the footprint then is lost; `TestWorld` waits a physics frame after placing vehicles. A script that wakes the 3D body must call `VehicleBody.wake()` (the `sleeping = false` shim does), or the twin space never hears of it. `max_linear_velocity` 5000 px/s is above a vehicle's top speed (1280): no raise needed.
- **Arena size at these speeds:** a test running flat out for a second needs about 1000 px; a full-lock circle at walking pace is about 200 px.
- The `bounce` value is tiny on purpose: a crash near the top speed rebounds under 40 px/s, which rolling stops within a second (`vehicle/crash_into_wall_stops`).

**Interfaces:** 3 (hittable), 4 (`Deformation`, `Physics.impact_impulse` / `spawn_debris`), 5 (pushable), 7 (group `characters`; the controller fields a ride writes), 10 (EventBus), 11 (`PhysicsLayers`), 12 (Art), 19 (Character ↔ Vehicle), 24 (the door contract: a fallen leaf under a wheel), 29 (`VehicleTwins`: the twin 3D space), 31 (checkpoints: the unseen line, the barriers' walls).
