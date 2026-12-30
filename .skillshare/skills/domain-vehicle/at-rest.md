# Vehicles: at rest

Side file of `domain-vehicle` (`SKILL.md`). Spec: `docs/vehicles.md` V10 and V11. Test: `vehicle/parked_vehicle_idles`.

- A vehicle whose 3D body is asleep, engine off, no door moving, switches its `_physics_process` off at the end of a last pass, so the
  view memory and the skid are settled.
- It is switched on again by `VehicleBody._integrate_forces` (the engine calls it only for an awake body, in the same frame before the
  node's step), by a `VehicleDoor` set to open or shut (its `wake` callable) and by `VehicleCabin.take_seat`. Anything new that must run
  each frame on a still vehicle needs its own wake.
- `still_for()` does not depend on processing: `moved_at` is written by the 3D body while its plan speed is `stop_speed` or more.
- Art's 3D mirror still calls the mesh rig's per-frame update for a shown vehicle at rest.
