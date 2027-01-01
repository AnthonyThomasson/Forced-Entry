# Vehicles: at rest

Side file of `domain-vehicle` (`SKILL.md`). Spec: `docs/vehicles.md` V10 and V11. Test: `vehicle/parked_vehicle_idles`.

- A vehicle whose 3D body is asleep, engine off, no door moving, switches its `_physics_process` off at the end of a last pass, so the
  view memory and the skid are settled.
- It is switched on again by `VehicleBody._integrate_forces` (the engine calls it only for an awake body, in the same frame before the
  node's step), by a `VehicleDoor` set to open or shut (its `wake` callable) and by `VehicleCabin.take_seat`. Anything new that must run
  each frame on a still vehicle needs its own wake. A new 3D body wakes nothing: what a body must carry is given in `take_over`.
- `still_for()` does not depend on processing: `VehicleRest.note` keeps when it last moved, told by the 3D body each step it is
  awake and by every `still_for()` read (so a sleeping vehicle set down elsewhere is seen). A nudge is no movement (V10).
- Art's 3D mirror still calls the mesh rig's per-frame update for a shown vehicle at rest. The rig then reads only steering,
  lamps and dents; its doors, wheel roll and the ground under its wheels are read once as the vehicle comes to rest (the `rested` signal),
  test `vehicle/resting_vehicle_mesh`.
- A parked vehicle reports rest a frame before `VehicleBody` sets it down. On one level that is harmless (body and wheels
  move as one); across a kerb the set-down wakes it, so it rests again and is looked at again.
