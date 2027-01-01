# Vehicle tests (domain `vehicle`, `tests/vehicle/`)

The rules are `docs/vehicles.md` (V1 to V13, each with its tests named under it). The domain's tests are puppet-driven, plus
`tests/audio/vehicle_sounds_test.gd`, `tests/audio/vehicle_door_tone_test.gd`,
`tests/general/camera_zooms_out_driving_test.gd` and `tests/general/space_vehicle_key_test.gd` (a `player` actor and injected
Space, the `interact` action). `tools/run_tests.sh --domain=vehicle` runs the domain; `--changed` on `scenes/vehicle/` runs vehicle, character, items,
interaction, projectile, physics, objects, ai, perf, audio and general.

Helpers in `tests/_vehicle/` (not tests; everything goes through the drivable contract, interface 19, duck-typed):

- `vehicle_probe.gd` (`const Probe`): the plan's numbers as consts (`DOOR_REACH`, `BOARD_MAX_SPEED`, `EXIT_MAX_SPEED`,
  `HARM_MIN_SPEED`, `DOOR_OPEN_TIME`, `FOLD_TIME`) and each kind's door table (`CAR_DOORS`, `VAN_DOORS`), so a test checks
  the spec and not the code; `ready` / `has_reads` (a read that does not exist fails a `require` instead of a script
  error); `config_value(holder, prop)` / `kind_value` (a Vehicles holder's static read by class name; a missing holder or var
  is an error, never a fallback); door and seat reads; draw layers (`layer`, `absolute_z`, `draws_above`).
- `vehicle_frame_probe.gd` (`const VehicleFrame`): the vehicle's frame (`forward`, `right`, `outward`, `stand_point`, …).
- `vehicle_ride_probe.gd` (`const VehicleRide`): placing (`place`, `move_vehicle`), the ride (`exit`, `board_by`) and
  driving (`reach_speed`, `hold_speed`, `hold`).
- `vehicle_street_probe.gd` (`const Street`, V13): street slabs and a kerb (`lay`, `dig` a pit under a wheel), what
  the 3D body does (`height`, `tilt`, `pitch`, `roll`, `asleep`, `clear_of_floors`, `floors_under`).
- `drawn_wheel_probe.gd` (`const Drawn`, V13): the wheels as the 3D view draws them (`mirror`, after `own_picture`; `tyre`,
  `bottom`, `plan`), so a test reads what is seen and not what the suspension felt.
- `vehicle_bump_probe.gd` (`const Bumps`, V13): real dead bodies and fallen doors (`lay_dead`, `hang_door`, `lies_flat`,
  `lie`) and what each wheel felt (`felt`).
- `barrier_rows_probe.gd` (`const Rows`): copies of the arena checkpoint side by side, some with each row of barriers stood
  as one lone barrier, and the ways at their faces (`hit`, `scrape`, `start`); what a body does at a row (`at_row`,
  `through`, `sunk` and `past` into the row's box) and `on_its_wheels`. `vehicle/drives_along_a_barrier_run` uses it.
- `bay_probe.gd` (`const Bays`): a row of parking bays laid from `WorldGenLotConfig.bay_sizes` (`row`, `inside_lines`) and what a parked
  vehicle takes of one (`overshoot`, `box`, `hull`, by `VehicleConfig.outline_of`); an angled lot's bays too: `slanted_row` (the
  bays side by side as `DistrictLots.bay_corners` gives them), `is_spec_bay` (the corners against P24's own terms), `centre_of`
  (where a vehicle parks), `nose_in` (its turn along the painted angle) and the vehicle's reach past the bay's lines,
  `slanted_overshoot` (the sides and back), `past_mouth` and `back_overshoot`; `vehicle/bay_fit` and `vehicle/bay_doors_open`
  use it (`docs/parking.md` P5, P6, P24).
- `junction_probe.gd` (`const Junctions`): a district's junction turns read from its streets and layout (`read`, `turns`,
  `shape_of`) and how near a car's or van's full rectangle comes to the sidewalks and kerb extensions (`body`, `clearance`);
  `turn_driver_probe.gd` plans a line through a turn and holds the keys that follow it (`plan`, `steer`, `start`; it may use
  the opposite lane); `turn_fleet_probe.gd` drives many such turns, several at once, and keeps what each came near (`declare`,
  `board`, `job`, `drive`). `vehicle/junction_turns` uses them (#343).

`board_animation_is_continuous` checks the door's and the fold's measured ease against `DOOR_OPEN_TIME` and `FOLD_TIME`,
within 0.4× to 2×.
