# Vehicles

A drivable **car** and **van** (issue #54), in the sandbox and parked in a match's district (V9, issue #346), for the player: get in and out with **Space** by the nearest door, with the
door and the character animated throughout, drive with WASD and the handbrake, crash, shove furniture, run people down, and hear
all of it. Behaviours V1 to V13 are the spec; each has its tests named under it, following the convention of `docs/grenades.md`.
The driving, boarding and harm tests (V1 to V8 and V13) are in `tests/vehicle/` (`tools/run_tests.sh --domain=vehicle`) plus
`tests/audio/vehicle_sounds_test.gd`, `tests/audio/vehicle_door_tone_test.gd`, `tests/general/camera_zooms_out_driving_test.gd` and
`tests/general/space_vehicle_key_test.gd`. They drive puppets (no AI) and read the game only through the drivable contract
(`architecture` interface 19), via `tests/_vehicle/vehicle_probe.gd`, which keeps the plan's numbers as its own consts so a test checks
this file and not the code, and its siblings `vehicle_frame_probe.gd` (the vehicle's frame) and `vehicle_ride_probe.gd` (placing,
boarding, getting out and driving).

The tests of parked vehicles (V9 to V12) are in `tests/general/` (`match_vehicles_*`, `match_player_drives_*`,
`match_civilians_walk_*`: district matches), `tests/navigation/` (the holes and re-bakes), `tests/ai/movement/` (NPCs walking
round), `tests/perf/` (the cost) and, for V11, `tests/vehicle/` (`parked_vehicle_idles`, `resting_vehicle_mesh`). They also use
`tests/_vehicle/bay_probe.gd` (a vehicle's outline against a bay), `tests/_navigation/vehicle_floor_probe.gd` (floor on the
planning and steering maps) and `tests/_main/main_probe.gd` (a match in a world of its own), and read Navigation (interface 9) and
the match handle (23) as well as the drivable contract.

The code is the Vehicles domain (`scenes/vehicle/`, skill `domain-vehicle`); V9's is `scenes/match_vehicles.gd` and V10's
`scenes/navigation/nav_vehicles.gd`.

`sandboxes/vehicle_sandbox.gd` ("Vehicle yard", in the browser's Sandboxes section) has the player (with a pistol, to dent the
bodywork), a car and a van, an open concrete yard with walls, furniture to shove and three dummies, and south of the yard a street of
`GeneralCatalog.STREET` slabs running its whole 3600 px: a sidewalk level with the yard, the road a kerb below it and a sidewalk
beyond, to take the kerbs at speed, straight and at an angle.

All distances are px, speeds px/s and times seconds. The numbers are the Vehicles holders' (`scenes/vehicle/vehicle_*_config.gd`: `VehicleConfig`'s per-kind rows and the
shared `VehicleBoardingConfig`, `VehicleDoorConfig`, `VehicleDriveConfig`, `VehicleCollisionConfig`, `VehicleSuspensionConfig`, `VehicleArtConfig`,
`VehicleMeshConfig`). A
vehicle's own frame has x forward (its nose) and y toward its right side.

## Behaviours

### Getting in

**V1. Board by the nearest door.** Space (`Keybinds.INTERACT`, default `KEY_SPACE`, label "Interact (sit, door, vehicle)", rebindable on the
settings page; the old Use key merged into it) picks the door whose handle is nearest the character among those within `door_reach` **60** of it, on a vehicle moving
slower than `board_max_speed` **20**. The car has four doors (front and rear, left and right); the van has two front doors, a sliding
side door on its right and rear double doors. A door that cannot open is skipped for the next nearest that can. A door cannot open when
something solid (a wall, furniture, a character, another vehicle) stands in its swing arc (a sliding door's track) or where the
character would stand to use it, or when the seat behind it is taken. With no usable door, nothing happens. Space is ignored while the
character is dead; in an object interaction it stands up. Space acts on the reachable thing nearest the mouse: a handle in reach is a
candidate beside a chair, a bed and a standing door in reach ahead, and the nearest to the mouse wins, a vehicle by the gap to its outline; a vehicle none of whose doors in reach can open is no candidate, so Space
falls to the next nearest (`docs/doors.md` DR6).
Tests: `vehicle/board_nearest_door` (the front-left door when nearest, the rear-right when nearest, no other door opens),
`vehicle/board_skips_blocked_door` (an armchair in the rear-left door's swing: the front-left door instead),
`vehicle/board_skips_taken_seat` (the driver's seat taken: the rear-left door instead), `vehicle/board_refused_far_or_moving` (75 px
from the nearest handle, or beside a car rolling at 80, nothing opens; beside the stopped car Space boards), `general/space_vehicle_key` (the
action, its default, label, group, settings row and no clash; a `player` pressing Space boards into the driver's seat and gets out again),
`interaction/space_picks_nearest_to_mouse` (with a chair, a door and a car's door in reach, the mouse picks which one Space acts on).

**V2. The seat behind the door.** The character takes the seat behind the door it used: front-left is the driver's seat; front-right is
the passenger's, and a passenger slides across to the driver's seat (`shift_time` **0.6**) when that is empty; the car's rear doors lead
to the rear seats; the van's side and rear doors to its two cargo seats (the side door and the rear-right door both to `cargo_right`).
Only the driver's seat drives (and only once its engine runs); the others ride and can get out.
Tests: `vehicle/passenger_slides_to_driver` (into an empty car by the front right: it ends in the driver's seat and its throttle moves
the car; with a driver it stays a passenger and cannot drive), `vehicle/rear_seat_cannot_drive` (W and D from the rear-left seat: the car
stays put, no engine, no driver; a driver boarding afterwards drives it), `vehicle/van_doors_open_their_way` (each of the side and rear
doors leads to a cargo seat).

**V3. The boarding animation: fluid, never a jump.**
1. The character walks with its own walk cycle (never running) round the body to a stand point just outside the handle, clear of the
   door's swing, turning at `turn_rate` **9** rad/s to face the door over the last stretch. A walk that has not arrived in `walk_timeout`
   **4** (something is in the way), or a vehicle that starts to move, gives the boarding up and frees the seat.
2. The door eases open: a swing door on its front hinge (`VehicleDoorConfig.open_time` **0.35**, eased out); the van's sliding door rolls back
   along the body (`slide_time` **0.5**); its rear doors swing out behind about the back corners.
3. Once the door is open and the character faces it (within `face_tolerance` **0.25** rad), it steps into the gap (eased, its peak
   speed under its walk), turns to face forward and folds down into the seat (`fold_time` **0.5**, eased: the crouch fold carried on
   to seated).
4. The door eases shut behind it (`VehicleDoorConfig.close_time` **0.35**, gathering speed into the slam).

The character's position, facing and fold change continuously every frame (no teleport). Seated, it sits inside the vehicle's body in
3D, under its roof and seen through the tinted, see-through glass. The held item is put
away from the first pose of the ride and taken out again at its end. Boarding and getting out cannot be interrupted except by death: a
character killed on the way falls where it is, its seat is freed and the door stays as it was.
Tests: `vehicle/board_animation_is_continuous` (sampled every frame from the Space press until the door has shut: no frame moves the
character further than a walking step; the facing turns at most 15 rad/s, toward the door and then forward; the door opens in about
0.35 s and eases (at most 0.08 a frame), it is open before the fold starts and shuts only once the character is folded in; the fold
eases from standing to seated (at most 0.05 a frame); the seated character ends inside the body), `vehicle/van_doors_open_their_way` (the side door slides back along the body and never turns; a rear door swings out behind
the van about its back corner and never slides), `vehicle/death_while_boarding` (killed with the door half open: it dies where it
stands, takes no seat, `use.vehicle()` is null, the door stays open), `vehicle/item_stowed_while_riding` (a character holding its pistol
has no item in hand from the fold into the seat until it is out again, then the pistol is back in hand; `inventory.current_item()` is null while it
is posed by the ride).

### Getting out

**V4. Exit.** Space while seated gets out. Above `exit_max_speed` **20**, a driver first brakes the vehicle to a stop and a passenger waits
for it to slow under 20; then the character leaves by its own door if that is clear, else by the nearest clear door whose seat is its
own or empty (sliding across to it first); with none clear it stays in. Getting out is boarding reversed: the door opens, the character
rises out of the seat into the gap and steps out to the stand point beside the door, and the door shuts behind it. A driver leaving cuts
the engine, and a vehicle left rolling slows to a stop under rolling resistance and stays there.
Tests: `vehicle/exit_own_door_else_nearest` (out by the front-left door onto the left side; with both left doors blocked by characters
in their swing, out by the front right onto the right side), `vehicle/exit_blocked_stays_in` (characters in all four doors' swing: Space
opens nothing and the driver stays seated; with the front-right blocker gone it gets out there), `vehicle/exit_at_speed_brakes_first`
(at 70, Space keeps the driver in until the car is under 20, reached in well under the coasting time), `vehicle/driver_exit_cuts_engine_rolls_to_stop`
(the engine starts when the driver sits; the driver gets out at under 20: the engine stops, the car never speeds up, comes to rest and
stays there).

### Driving

**V5. Driving: arcade-real, car-relative.** W is throttle; S brakes, then reverses once the vehicle rolls slower than
`reverse_engage_speed` **2** (likewise W against a reverse); A/D steer relative to the vehicle; the run key (Shift) is the handbrake. The keys are raw while seated: WASD is screen-relative on foot, but a seated driver's keys are the throttle and steer and are never turned by the camera.
The model is a bicycle. The engine pushes from `engine_force / mass` at rest and tapers (by the cube of the speed's share of the top
speed) to exactly the rolling resistance and air drag at the top speed, so full throttle really reaches `top_speed` (**1280** car,
**880** van) and settles there; a lighter throttle settles lower. It launches hard: the car reaches 640 px/s within 1.1 s and the van
440 within 1.4 s, and S from the top speed stops the car within 2.0 s and the van within 2.5 s (`brake` **850** / **480** px/s²). Reverse
runs up to `reverse_speed` **350** / **250**. Rolling resistance and air drag slow it.
Steering is arcade-tight and stays predictable at speed. The steering eases toward the input, full lock in `steer_angle / steer_rate`
s at any speed (the front wheels are turned by that share of the lock at the speed). Full lock is `steer_angle` (**0.65** car, **0.62**
van) while slow, so at about 100 px/s the body's centre turns on a radius of about one body length (car at most 220, van at most 260);
at speed it is the angle whose turn asks the front axle for `steer_demand` **1** of the sideways grip it holds, so full lock at any
speed turns as hard as the tyres hold and no harder: at 800 px/s (above half its top) the car still turns on at most four body lengths. Each axle
cancels its sideways slip up to a grip limit (`grip_front` / `grip_rear`); past it the axle slides. The rear holds more than the front
(weighed by where the axles sit), so at the limit the front lets go first and the vehicle runs wide instead of spinning out (no body
slip angle of 0.5 rad or more without the handbrake); a quick turn-in at speed scrubs the front, and the handbrake leaves the rear axle
`handbrake_grip` **0.8 %** of its grip (a few px/s², as locked tyres hold sideways) so the back end swings out. Below `stop_speed` **1**
with nothing pushing, it holds still. The van is heavier, accelerates slower, has a lower top speed and a wider turn, and slides sooner.
All of this acts only through the wheels on the ground (V13): each axle holds sideways by its own wheels, the engine and the brakes by
all four, and in the air none of it acts.
The front wheels are drawn turned by the steering angle, and the brake lights show while the brakes hold. Mouse aim and firing do
nothing from inside (the item is put away).
Tests: `vehicle/drive_throttle_brake_reverse` (W drives along the car's front; S brakes harder than coasting, passes through a stop,
then reverses), `vehicle/steer_turns_car_relative` (D turns neither parked car; W+D turns an east-facing and a west-facing car each to
its own right, W+A to its left), `vehicle/grip_holds_slow_turn` (full steer at about 40 for 2.5 s: the car turns about a pivot in its
rear half, `slip()` under 0.05), `vehicle/handbrake_slides_rear` (at 120 with full steer and the handbrake the body's slip angle toward
the outside of the turn tops 0.2 rad and `slip()` rises; without the handbrake it slides less; measured 0.42 against -0.03 rad),
`vehicle/van_heavier_than_car` (more mass, slower off the line, a lower top speed, a wider circle at 60 with full steer, more slip at
the same 240 px/s; measured circles 246 against 192 px, slip 0.20 against 0.08), `vehicle/wheels_turn_and_brake_lights`
(`wheel_angle()` eases right on D, left on A, back to centre, and less far at speed; `brake_lights()` on while S slows a car rolling
forward, off while coasting or on the throttle), `vehicle/top_speed` (full throttle down a long straight: the car reaches at least 95 %
of 1280 and the van of 880, neither more than 2 % past it; measured 1280 and 880), `vehicle/launch_and_brake` (full throttle from
rest: the car at 640 within 1.1 s, the van at 440 within 1.4 s; S from the top speed: the car stopped within 2.0 s, the van within
2.5 s; measured 0.75 s, 0.97 s, 1.42 s, 1.70 s), `vehicle/no_drive_in_the_air` (grip, engine and brakes with wheels off the
ground, V13), `vehicle/turn_radius` (full lock, the radius fitted to the centre's path: at about
100 px/s at most 220 / 260 px, at 800 / 550 px/s (no handbrake) at most 880 / 1040 px with the body slip angle
under 0.5 rad; measured 192 and 246 px, 783 and 943 px, slip angle 0.09 rad at speed), `vehicle/no_fire_from_inside` (a seated driver
and passenger click the trigger of a loaded pistol: no shot, hit or shot sound, no ammo spent; on foot the same click fires).

### Collisions

**V6. Collisions: full physical.** The vehicle is a free 3D body on its suspension (`VehicleBody`, a `RigidBody3D` in the twin space: it
turns about up, slides, and rides, rolls and pitches as V13 says; its mass, its grip and its driving model are the 2D body's) and its
2D body is a plain `Node2D` plan handle (no 2D shape or layer) the twin space writes from it. It is the same vehicle: the
numbers below hold.
- Walls stop it; it loses most of its speed on the impact (`bounce` **0.025**: a crash at the top speed rebounds slower than rolling
  resistance stops within a second).
- The 3D engine caps a body's speed at 5000 px/s (`max_linear_velocity`, global): above the car's top speed (1280), so no raise.
- Furniture is a free 3D body too: the engine solves the two (the pushable contract) and the vehicle carries on. The bumper's blow
  adds to that at the height it meets a piece (`strike_height`, the sill and half the bumper: 14.5 px for a car): a piece first met
  faster than `crash_min_speed` is struck with `strike_share` **0.4** of the closing speed times its mass there, so a tall thin
  piece (a bookshelf) is kicked low and goes over, and a low heavy one (a sofa) only slides on, upright. The blow is momentum **added on top of** the engine's own solve of the contact (the car does not
  lose it): energy put in on purpose so a strike tips a tall piece, tuned by `strike_share`. A vehicle cannot be tipped over:
  a blow turns it, slides it and at most rocks it (V13). A piece tipped under the hull could lift it a little (it is no ground for
  the wheels; it comes back down; not asserted).
- A character struck is knocked back (`apply_impulse`) and takes `health.take_damage(health.current x (closing − 90) / (300 − 90))`: nothing below
  `harm_min_speed` **90**, death at `harm_kill_speed` **300** or faster. One run-in is one blow: a character struck again within
  `rehit_time` **0.5** s of the last time it was against the vehicle is shoved on but not hurt again. A dead body is rolled over: it
  lies where it is, and the wheels ride over it (V13).
- The vehicle does not collide with a character in 3D (it overlaps the character's cylinder), so it is never stopped dead by one:
  what it is struck at, the shove and the harm are judged by shape queries after each step (never by the engine's contact events).
  It loses only the momentum the character takes, and what the character is pressed
  against. What stands in front of it is a pile: the character struck and the pieces of furniture or other characters it is pressed
  against (each within `pile_gap` **4** px along the push, at most `pile_depth` **4** bodies), or a piece pressed against a character.
  The vehicle and the pile meet as two bodies, the pile's mass all its members' (a character bounces off with `harm_bounce` **0.4** of
  the closing speed on the first touch, a piece with the vehicle's own bounce, and none while the vehicle keeps pushing), and every
  member is shoved on at the pile's new speed: in the open the car keeps about 87 % of its speed, against a character pinned on a
  heavy armchair (or an armchair pressed against a character) about 70 %, and it shoves the chair on.
- A character pinned against a wall (or anything else not pushable) is crushed: it takes the hit's harm and the vehicle stops as on a
  wall, posting a `crash`. A character behind a piece the vehicle strikes takes the blow through it, struck at the closing speed less
  the share the pieces in between took (`closing x vehicle mass / (vehicle mass + their mass)`): a person pushing a chair into someone
  hurts nobody; only a vehicle does.
- Each new impact faster than `crash_min_speed` **60** posts a `vehicle` `crash` event with its closing speed and the struck material
  (`""` for a wall), or a `bump_character` for a character.
- Bullets hit it like furniture: `get_surface()` is metal, penetration **90**; `take_hit` dents it
  (at most 3 px deep, the last 24 dents kept), throws debris and shoves it at the hit. It is never destroyed, and its
  occupants are not hit through the body.
Tests: `vehicle/rocks_but_never_flips` (huge shoves at its roof, sill and nose, again and again, and a burst beside it: it rocks; those, a van run into its side and a run into a wall
never take it past the tilt cap or near the floor, and it stands level on the floor again), `vehicle/car_tips_a_bookshelf_but_slides_a_sofa` (a car rolling at 500
into a bookshelf lays it over, into a sofa only slides it), `vehicle/drive_script_matches_the_2d_body` (a fixed input script's path,
heading and speed within 3 px, 0.01 rad and 2 % of what the 2D body did; the 3D body is read), `vehicle/vehicle_started_before_its_3d_body_drives` (a car started the
frame it is built drives at once and may not sleep), `vehicle/vehicle_rolled_to_a_stop_goes_to_sleep` (a stopped vehicle, engine off, sleeps: the step writes a
velocity only when it changed), `vehicle/car_strikes_the_right_bodies_among_a_crowd` (32 chairs along the flanks do not crowd the four characters ahead out of the strike
query), `vehicle/vehicle_gravity_is_the_furniture_gravity`, `vehicle/crash_into_wall_stops` (driven flat out into a wall: a crash event with the impact speed, the kind and a material; most
of the speed lost; it stays this side of the wall and stops), `vehicle/pushes_furniture` (an armchair is shoved well along the car's
path, the car keeps moving, a crash names fabric), `vehicle/hits_character_damage_by_speed` (empty cars rolling at 60, midway between
the two speeds, and past 300: shoved and unhurt, hurt and alive, dead), `vehicle/pinned_character_crushed` (empty cars at 200 into a
character pinned on a heavy armchair, one pinned on the wall, one in the open and one behind the armchair: the pinned ones take at least
the open hit's harm and the shielded one half of it; 0.1 s after the touch the car keeps 30 % / 70 % / 50 % of its speed (pinned / open /
shielded) and shoves the chair; on the wall it posts a crash; measured harm 25.4 open, 25.4 pinned on the chair and on the wall, 17.6
behind the chair; kept 130 / 168 / 139 px/s, the chair shoved 63 and 57 px), `vehicle/bullet_dents_vehicle` (a metal surface with
60+ and penetration 80+, a recorded dent, debris; six more rounds leave it standing).

### Presentation

**V7. Sounds**, synthesized like every other sound (Audio domain, `domain-audio`):
- the ignition (the starter cranking, the engine catching) when a driver sits down;
- one looping engine per running vehicle, its pitch following the revs (which climb through four gears and drop at each change) and its
  level the throttle and revs, idling when stopped and cut when the driver leaves; the van's is deeper than the car's;
- a door in a reload's register, mechanical and low, with no creak or ring: on opening the handle's click, the latch letting go with a
  knock and the soft thump of the door coming off its seal; on shutting the slam, the door's weight thumping home, the latch clicking shut
  and the trim knocking; the van's are lower and heavier, its sliding door rolls on its runners into the stop and shuts with a heavy thunk;
- a looping tyre squeal while the vehicle slides, as loud as the slide;
- a crash crunch by the struck material and the closing speed (light under 150, medium, heavy from 280, louder within its band the
  faster), and a thud on a character struck.
Tests: `audio/vehicle_sounds` (boarding the car: door open and close, ignition, the engine loop rising in pitch with speed and cut on
exit; a handbrake slide squeals; the van's slide door rolls; a fast crash louder than a slow one; a car striking a character thuds; the
vehicle profiles are in the bank; the van's engine is the deeper), `audio/vehicle_door_tone` (every take of every `door/` profile is no
brighter than the brightest reload take and keeps over 0.75 of its energy under 300 Hz; measured: car open 0.80, car close 0.82, van open
0.87, van close 0.86, van slide open 0.82, van slide close 0.86), `audio/bank` (every profile, the vehicles' included, renders a sane clip
within the library's time budget).

**V8. Camera.** The camera follows the character, which the seat carries. While it is aboard a moving vehicle the zoom eases out with the
vehicle's speed (`VehicleDriveConfig.zoom_out` **0.35** at the top speed, in proportion below it) and back in as it slows.
Tests: `general/camera_zooms_out_driving` (the on-foot zoom while parked, zoomed out at 35 % of the car's top speed and further at 70 %,
back to the on-foot zoom once stopped, still following the driver).

**V9. Parked in a match.** A match spec's `vehicles` (a whole number, default **0**) says how many vehicles stand parked
in the district when the match begins; Main's run has `parked_vehicles` (exported, default 0) that fills it, endless runs
included. **0 places none and changes nothing in a match.**
- **Which.** The bays, kinds and paints come from a random stream of their own (the match seed XOR a salt), so a seed
  reproduces them and no other draw (placement, guns, styles, civilians, district) shifts by having vehicles. A defender, an
  invader, a civilian or a human stepping out of the front door whose spot a vehicle is in the way of stands elsewhere, on
  nobody else's spot and never inside a vehicle. Everyone else starts where they would have, save a civilian whose spot a
  fighter or the human so moved now stands on: it stands elsewhere too, though no vehicle is near it.
- **Fit.** One vehicle a bay, at the bay's `center`, nose along `facing`. Compact and standard bays take a car; a large bay
  takes a van with a share of **2/3** (`MatchVehicles.van_share`), else a car. Never a loading zone. More asked than usable
  bays: every one is filled and the number left out is logged. A world with no bays (a lone house) gets none, logged when
  some were asked for.
- **Paint**, weighted per kind (`VehiclePaintConfig`). Cars: white, silver, charcoal and black (each three times as common as
  the rest), dark red, navy, bottle green, sand. Vans: white (most common), silver, charcoal, mustard.
- **Placed first.** They stand before the first nav bake, which carves them (V10), so they start no re-bake. Defenders,
  invaders and civilians start clear of them. Their textures are drawn while the match is built. They go with the match's
  world.
- **Joining later** (`docs/civilians.md` CV17). A civilian who joins the running match on a drawn spot keeps off every
  stopped vehicle, wherever it was left, by the same rule: its spot is drawn as if none stood about, and a vehicle moves
  only the one it displaces at that moment. The redraw comes from a stream of its own, so those who join after are
  usually, not always, where and as they would have been. A point named to `join` is taken as it is.
Tests: `general/match_vehicles_placed` (several seeds and a lone house: count, seed, bays, kinds, paint, loading zones,
default none, other draws unshifted, the first bake and the ring, textures, gone with the world),
`general/match_vehicles_spawn_clear` (cars parked on the spots fighters, civilians and a human invader would have taken;
every bay full on two seeds: nothing overlaps or is shoved, nobody starts against a vehicle or walled in),
`general/match_civilians_walk_among_parked_vehicles` (100 civilians and every bay full: they get along and move no car),
`general/match_civilian_joins_among_parked_vehicles` (cars left mid-match on two joiners' spots),
`ai/civilian/civilian_joiner_steps_round_a_car` (one who joins walks round a car; one leaves half way round),
`perf/parked_vehicles_cost` (20 parked vehicles add at most 0.2 ms to the average frame in a district alone, and 0.3 ms
with its 100 calm civilians; with them it parks only in bays whose vehicle bends no walkway lane, so it measures neither
the cost of a civilian going round a car nor that of the frame in which a car stops or leaves).

### Obstacle and rest

**V10. A stopped vehicle is an obstacle.** A vehicle is stopped once it has stood still for **1 s**
(`NavVehicles.stop_time`), driver or engine or not; one placed at rest counts at once. A nudge is no movement: a resting vehicle
still stands while it is slower than **10** px/s (`nudge_speed`) and within **4** px (`nudge_slack`) of where it came to rest; past
either it is moving, until it is slower than **1** (`stop_speed`), and its 1 s starts again there. A stopped vehicle is a hole in the planning,
ring, steering and avoid maps, as a piece of furniture is, its outline grown by the same margin, so people walk round it. A moving one,
however slow, is none: when it moves off, its hole goes at the next update (up to about 2 s for the planning map). Whoever rides a
vehicle leaves no hole of their own. A vehicle stopping or leaving re-reads no tower's walls.
Tests: `navigation/stopped_vehicle_is_carved` (a car and a van, placed, driven by and forced re-bakes, the first bake included),
`navigation/moving_vehicle_not_carved` (two aboard, at a crawl and at speed), `navigation/vehicle_stop_rereads_no_walls` (a district),
`ai/movement/npc_walks_round_a_parked_car` (a defender and an invader), `navigation/nudged_vehicle_stays_carved` (hair's
shoves, a 6 px/s crawl, a real shove), `navigation/vehicle_left_on_a_kerb_is_left_alone` (driven or set on a sidewalk or across
a kerb and left: listed about a second after it stops, asleep, no bounce, no re-bake and no read after),
`ai/movement/npc_walks_round_a_car_left_on_a_kerb`, `ai/civilian/civilian_walks_round_a_car_left_on_a_kerb` (a district's
kerb), `general/match_vehicles_rest_on_their_bays` (a district's parked vehicles asleep on their floors, no re-bake of their
own), `navigation/stopped_vehicle_rebake_reaches_ring_and_avoid` (a district's ring and avoid
maps after a re-bake), `navigation/resting_vehicles_are_not_read_again` (the list of stopped vehicles is kept while all rest and
follows a teleport, a shove, a drive-off, one added, one freed and one carried elsewhere out of the tree).

**V11. At rest it simulates nothing.** A vehicle asleep, its engine off and no door moving, does no per-frame simulation work.
Boarding, a hit, a blast, a shove or a contact wakes it, and it rests again once all is still. A new 3D body (the vehicle
moved under another node) does not wake it on level ground: a checkpoint's line holds over that body from its first step
(`docs/checkpoints.md` CP18). A vehicle on camera is still mirrored into the 3D view every frame (`MeshCarrier`), but its
rig (`VehicleMeshRig`) looks at its doors and its wheels (their roll and the ground under them) only while it works and once
more as it comes to rest (`Vehicle.rested`), so what changed while it was out of view shows on its return. Steering, the
lamps and the dents are one compare each, made every frame.
Tests: `vehicle/parked_vehicle_idles`, `vehicle/resting_vehicle_mesh` (every change to a resting vehicle reaches its mesh).

**V12. Taking one.** Any vehicle with an empty driver's seat can be taken and driven by the player, wherever it stands. With
somebody at the wheel the player may ride in a free passenger seat (V2) but never drives. No AI uses a vehicle. NPCs walk round a
stopped one by the nav map (V10); civilians see where it stands (`docs/civilians.md` CV19).

A parked vehicle's driver's door may be blocked by its neighbour; the player then boards by the passenger door and slides
across (V2). Measured over 10 seeds with every bay filled (39 to 78 vehicles): the driver's door was blocked on one or two
vehicles on five of them, and none had both front doors blocked.
Tests: `general/match_player_drives_a_parked_car`, `general/match_vehicles_spawn_clear` (every bay full on two seeds: each
vehicle has a front door that opens, with a way on foot to it from the street).

### Suspension

**V13. The ride: natural.** The vehicle stands on its four wheels under gravity: it rises, falls, pitches and rolls with what is under
them. Each wheel feels the floor under its own point and pushes there with a spring and damper (**2 Hz**, damping **0.5** of critical,
`VehicleSuspensionConfig`): a spring only pushes, a wheel with nothing within `droop` **5** px below it carries nothing, and the damper
acts against the body's motion relative to the floor's rise under that wheel, so a kerb kicks the wheel up. Floors carry a wheel, and
what lies on them (below); where no floor slab is, the twin space's ground plane carries it (it reaches about 1000 px from the origin).
A wall, a piece, a standing or leaning door, another vehicle or a living character under a wheel is not ground.
- **A checkpoint's barriers are walls to a vehicle.** A jersey barrier's foot tops out **10 px** up, just over the underside, and a
  vehicle would ride up it: to vehicles alone a straight run of barriers stands as one unbroken wall on their feet and the joints
  between (`PhysicsLayers.TWIN_BARRIER`), in place of the barriers themselves. Car and van crashed into one or driven along and
  into it rise at most 9 px, rest on all four wheels and drive off; sliding along a run they go as along one long barrier, no
  joint catching them. Rounds, sight, walkers and the nav map meet each barrier as drawn.
- **A dead body is ground** for a wheel, its thickness there added to the floor or kerb under it, at most **6 px** (`bump_cap`), its
  sides eased over the wheel's radius so the wheel rolls up and off it. Only what is down on the floor counts, so a body still falling
  counts as it comes down. A death, or a body thrown or moved, is known to a vehicle at work within about **0.2 s** (`walk_share`), and
  at once when no vehicle was at work. The body stays exactly where it lies: it is not pushed, dragged or woken.
- **A fallen door's leaf** lying flat raises a wheel over the floor under it by how high it stands there, at most **6 px**: propped on
  a kerb it stands higher than it is thick. Where a leaf and a dead body both lie, the leaf counts. A flat item on the same layer is
  passed over with no bump.
- **What lies on the floor only presses the spring.** The damper follows the floor's rise alone, under a body or a leaf too (a kerb
  under a fallen door jolts a wheel as a bare one does), so 6 px of body or leaf never launches
  a vehicle, and a body that turns up under a standing wheel presses it up without a kick. Over either, car or van, from 100 px/s to the
  top speed, straight and at 45 degrees, one side or both: it rises at most 9 px (measured up to 3.5), loses at most 5 % more speed than
  on the flat, leans no further than the cap without a snap and is steady within 1 s of the last wheel on it (measured up to 0.5).
  At the top speed the springs take much of it: on the road about 1 px on one side and up to 3.4 on both.
- A sleeping vehicle feels nothing: a death beside or under a parked car does not wake it. One that comes to rest on a body sleeps on it.
- **It rocks but never flips.** Its lean is capped at **3.5 degrees**, and lower toward any way an underside **5 px** up between the
  axles would come within the solver's reach (**1.5** px) of level ground: a car pitches at most about 2.9 (nose down) and 3.0 (nose
  up), rolls 3.5 and leans 2.3 toward a corner; a van 2.4, 2.5, 3.2 and 1.9. Crashes, blasts and hits at the roof, sill, nose or a
  corner only rock it. A wall met far past the top speed can still drive the body into the floor; it is lifted back out.
- **The hull never touches a floor or a kerb**, full braking and steering included: its underside is **7.5 px** up between the axles
  and rises to the drawn sill (car **9**, van **11**) at nose and tail. The cap is worked out 2.5 px lower, so that is the room the
  springs and the driving lean dip into. No solid piece of furniture is low enough to pass under it (the lowest that is not a
  walk-over item, the hotplate, is 12 px).
- **A car still stops a grenade, and a line along the floor.** Under those raised ends and flanks a skirt fills the outline from the
  floor up to the underside (`PhysicsLayers.TWIN_SKIRT`): lines and what lands meet it, on every side; nothing that walks or drives,
  no wheel and no hull does. To a round or a fragment the skirt and the hull are one body: a pass through both is one hit. The skirt
  is where the vehicle is, at speed too, moves with it at once when a script moves it and leaves with it.
- **It drives only through the wheels on the ground.** An axle with one wheel down has half its sideways grip, with none it has none.
  The engine and every brake (the handbrake and rolling resistance too) work by the share of the four wheels that are down. With no
  wheel down nothing acts, not the engine, the brakes, the steering, the handbrake, drag or the static hold: it keeps its velocity and
  spin. An axle in the air makes no skid. There is no grip from weight shift.
- **It leans from its own driving**, gently: tail down under the engine, nose down braking, the body rolling outward in a turn, on
  the same springs (so it settles at 2 Hz, damping 0.5). It is the drive's forces at the ground that do it, acting `lean_height`
  (car **12** px, van **26**, `VehicleConfig.kinds`) below the centre of mass; with the engine off there is none, so a blow only
  rocks a parked or empty vehicle. On the flat the path, speed, turning circle and stopping distance are what they were without it.
  Measured: a car pitches about 0.8 degrees under the engine and the brakes (1.0 at most) and rolls about 1.1 in a hard turn (1.86
  at most, in a handbrake turn), a van 0.7 and 0.7 (0.85 and 1.21). The tilt cap bounds it with whatever a kerb leans the body.
- **It sleeps** once settled with the engine off, on a road, on a sidewalk or tilted across a kerb. A vehicle built or placed by a
  script settles to the ground under it (a parked one on one level is set down there asleep). Where one wheel asks a lean past the cap
  (up a kerb and on a body or a leaf), it lies at the cap and sleeps there too.
- **Each drawn wheel stands on the ground under it** while the body rocks above: it moves along the body's up axis to the floor the
  suspension felt there, down at most the **5** px of `droop` (with nothing under it, it hangs that far) and up as far as the
  underside clears (`clearance`), never into the body. It steers and rolls as before. A parked vehicle asleep, also across a kerb,
  shows these heights, and a body at rest is compared, not written.
- Over the street's kerb (3 px), from 100 px/s to the top speed, up, down, straight and at 45 degrees: it rises at most 9 px (measured
  under 0.9), loses at most 5 % more speed than on the flat (measured under 0.1 %) and is steady within 1 s (measured 0.3 s).
- Across a street, down one kerb and up the other before it has settled (roads **150** to **450** px wide, straight and **10**, **70**
  and **80** degrees off straight across), the same limits hold. It pitches up to about 1.9 degrees (car) and 1.4 (van) and rolls up to
  about 2.2 and 1.8.
- Each wheel says whether it touches the floor (the drive reads that) and how high that floor is (`VehicleSuspension.touching` and
  `ground`). A wheel in the air over a road still feels the road, never the ground plane above it.
Tests: `vehicle/drives_over_street_seams_and_kerbs` (the kerb and the seams between slabs, far from the origin),
`vehicle/crosses_a_street_before_it_settles`, `vehicle/feels_the_road_from_above` (thrown up off a road near the origin),
`vehicle/tilts_over_a_kerb_and_settles`, `vehicle/stands_still_on_flat_street` (parked and idling: no bob, no lean, asleep when parked),
`vehicle/bumps_over_a_body` (dead bodies and fallen doors at every speed, one side and both, and a body across the kerb),
`vehicle/checkpoint_barriers_are_not_climbed`, `vehicle/drives_along_a_barrier_run`, `vehicle/pinned_against_a_barrier_row`,
`vehicle/checkpoint_wheels_read_the_floor` (a checkpoint's hardware),
`vehicle/a_fallen_door_on_a_kerb` (a leaf propped on a kerb raises a wheel 6 px, a kerb under a leaf still jolts),
`vehicle/a_vehicle_at_its_tilt_cap_sleeps` (one wheel up a kerb and on a body or a leaf: held at the cap, asleep, outlines not read
again), `vehicle/a_body_under_a_vehicle` (a plate is no bump, a living character is struck not climbed, a car sleeps on a body and is not woken
by a death beside it, no kick), `vehicle/a_thrown_body_is_felt_where_it_lands` (read, blasted away, felt again where it came to
rest), `vehicle/rests_on_a_sidewalk_and_across_a_kerb` (placed or built there: each wheel, felt and drawn, on its floor, leaning as they
lie, asleep, idle, its skirt in place),
`vehicle/rocks_but_never_flips` (and never near the floor, struck at nose, flank and corner), `vehicle/hull_clears_the_ground` (the
underside, lines and grenades stopped at every side; braking and steering into kerbs it touches nothing and its lean never snaps),
`vehicle/wheels_follow_the_ground` (each drawn wheel's bottom on its floor, parked flat and with one wheel up a kerb, and driving up
and down one straight and at an angle; a wheel over nothing and one pressed up stop at their limits),
`vehicle/a_round_through_skirt_and_hull_is_one_hit` (one hit, dent and loss of speed, lengthwise along the body's underside and
falling out through it), `vehicle/skirt_goes_with_its_vehicle` (moved, removed and at the top speed), `vehicle/no_drive_in_the_air`
(airborne nothing acts; with chosen wheels over a pit, each axle's grip, the engine and the brakes fall as they should; no skid from
an axle in the air), `vehicle/leans_when_braking_and_turning` (the way and size of each lean, car and van; it settles without a
snap, the engine stopped under it too; the flat stopping distance and turning path are unchanged).

## How the rules are enforced

- **Vehicles** (`scenes/vehicle/`): `VehicleConfig` (one `kinds` and one `looks` row per kind) and the topic holders (the shared numbers), `vehicle.gd` (the plan handle, the
  contracts, `still_for()`, idle at rest and the `rested` signal), `vehicle_twins.gd` (builds the 3D body: hull, cabin, skirt),
  `vehicle_body.gd`, `vehicle_suspension.gd` and `vehicle_ground.gd` (the 3D body, its wheels and what they stand on),
  `vehicle_rest.gd` (whether it stands, and since when: V10's nudge), `vehicle_events.gd` (every `vehicle` event),
  `vehicle_cabin.gd` (seats and doors), `vehicle_contacts.gd` (contacts and harm), `vehicle_paint_config.gd`
  (`VehiclePaintConfig`: V9's paints),
  `vehicle_drive.gd` (the bicycle, the drive intent, the engine and the skids), `vehicle_door.gd` (the open
  amount, the pose, the stand point, the blocked check), `vehicle_boarding.gd` (the ride's phase machine), `character_vehicle_use.gd` (the
  character's component), `art/` (the painters and the 3D meshes: `art/vehicle_mesh*.gd`, `VehicleMeshConfig`).
- **Character**: the forwards `use.try_interact()` (Space: a chair, a door or the vehicle, `docs/doors.md` DR6), `use.vehicle()`, `use.is_in_vehicle()`, the ride API `use.set_ride_pose` / `use.end_ride`, `use.is_busy()`
  over the ride, `inventory.current_item()` null while posed, `health._die` abandoning the ride. **General**: `Keybinds.INTERACT` and the camera's zoom
  out. **Audio**: the `vehicle`, `engine` and `skid` topics, the profiles and the loops. **Testing**: `TestSetup.vehicle`, `t.vehicle`,
  the puppet's `use()` and `drive(throttle, steer, handbrake)`.
- **Parked in a match** (V9): the spec's `vehicles` (`match_builder.gd`), `MainRun.parked_vehicles`, `MatchHandle.vehicles()` and
  `match_vehicles.gd` (`MatchVehicles`: the bays, kinds and paints, `van_share`; parked before the bake).
- **Navigation** (V10): `nav_vehicles.gd` (`NavVehicles`: which vehicles are stopped, `stop_time`, their holes and the versioned
  list `NavWorld.stopped_vehicles()`, read through `still_for()` and `rested`); every bake, re-bake and the avoid maps take those
  holes, and `clear_of_furniture` keeps spawns off them.
- **Civilians** (V12, `docs/civilians.md` CV19): their lanes (`ai/civilian/civilian_lanes.gd`, `civilian_lane.gd`) read the
  stopped vehicles from Navigation and go round them.
- **The driving tests (V1 to V8) reach all of it duck-typed** (`has_method`, `call`, groups, the Vehicles holders read by name), so a read that is missing fails a
  `require` instead of a script error.

## Numbers

| | Car | Van |
|---|---|---|
| Body | 220 x 110, mass 400 | 260 x 125, mass 700 |
| Engine, top speed | 372000 (930 px/s² from rest), 1280 | 350000 (500 px/s²), 880 |
| Reverse | 160000 up to 350 | 210000 up to 250 |
| Brake / handbrake / rolling (px/s²), drag | 850 / 40 / 25, 0.00005 | 480 / 40 / 25, 0.00005 |
| Bounce, friction | 0.025, 0.4 | 0.025, 0.4 |
| Steering: lock, rate, demand at speed | 0.65 rad, 3.5 rad/s, 1 | 0.62 rad, 2.5 rad/s, 1 |
| Grip front / rear (px/s²), handbrake | 850 / 1100, 0.8 % | 330 / 420, 0.8 % |
| Surface | metal, penetration 90 | metal, penetration 90 |
| Doors | four swing doors | two front swing doors, a slide door (right), two rear doors |

Shared: reach 60; board and exit below 20; doors 0.35 open and shut, a slide 0.5; fold 0.5; slide across 0.6; turn 9 rad/s; harm from 90,
lethal at 300, one blow per run-in (0.5 s); a pile's bodies within 4 px, at most 4; crash from 60; camera zoom out 0.35 at top speed.
Suspension: 2 Hz, damping 0.5, droop 5, tilt cap 3.5 degrees, underside 7.5 px between the axles (the cap worked out from 5).

## This game's own rules

Everything numeric; the bicycle model itself (all it takes from the suspension is which wheels are down: no grip from weight shift; no
gearbox beyond the engine sound's rev bands, no engine braking beyond rolling and drag); the capped lean (a vehicle never flips); the static grip below 1 px/s; the handbrake as the run key; boarding only below 20 and getting out braking to a stop
first; the slide across from the passenger seat; the steering lock at speed set by the front grip; harm proportional to the closing
speed between 90 and 300 with a fixed bounce, one blow per run-in; a character and what it is pressed against struck as one pile; harm
through a piece only from a vehicle; a dead body rolled over, its wheels riding over it; no destruction; no vehicle parked in a
match unless it is asked for.

## Not modelled

An AI using a vehicle, or NPCs perceiving one; cars that drive themselves; pulling a driver out; a setup-window setting for parked
vehicles; rolling over, vehicle destruction, tyres
shot out, occupants hit through the body or the glass; shooting from a vehicle; a horn; headlights at night; damage to the vehicle from
crashes (only bullets dent it); a locked or jammed door.
