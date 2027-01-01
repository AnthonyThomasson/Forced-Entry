# Forced-Entry

A top-down Godot game in seventeen domains under `scenes/`; these are the words its code, tests, skills and tickets
share. The domains and their interfaces are the `architecture` skill.

## Language

### Matches

**Match builder**:
The one module that builds a match, `MatchBuilder` (`scenes/match_builder.gd`), beside Main: a match spec goes in and
a match handle comes out. Main's played, Watch and Endless matches, the Testing domain's worlds and the perf guards
all build through it, so a test measures the match Main plays.
_Avoid_: spawner (its placement helper, `match_spawner.gd`), match setup (the setup window's choices)

**Match spec**:
The plain description of one match the match builder takes: the house (a seed, a plan, an entrance, or a house
already built; a generated one stands in the centre of a district), each side's count, loadout and optional start points, the human (its side, whether it leads), whether
to wait for the navigation maps, and the debug overlays it starts with. Unnamed keys take the defaults, so the
invaders' default kit is the same everywhere.
_Avoid_: config (the setup window's choices, which are read into a spec), match settings

**Match handle**:
What building a match returns, the typed record of the match as built (`MatchHandle`): its world, house, rooms and
doorways (the house's alone), every room of the site, the district when one was generated, its nav, debug overlay and twin
space, its combatants and civilian crowd, its squads by side, the human, and the human's stack radio and view. Main wires its
HUDs onto it; a test reads it.
_Avoid_: match state, match object

**Match human**:
The human of a match, read once from the match spec into the typed `MatchHuman`: its character, its side, whether it
leads that side's squad, and where it starts. The match handle holds it; a match with no human has none.
_Avoid_: player (the scene's `Player` character, or its controller), human spec

**Civilian**:
A character in a match on no side (a district's, or one whose match spec asks for some): unarmed, walking the sidewalks
and crossings, no part of the match's verdict. No NPC ever
takes one as hostile, though a round hurts one like anyone.
_Avoid_: pedestrian, NPC (a combat AI), neutral, bystander (any body in a line of fire)

**Civilian crowd**:
A match's civilians as one (`MatchCivilians`, the match handle's `crowd`), listed in spawn order, the dead among them
until they leave. The **starting crowd** is those the match was built with; a **joiner** is one added while it runs.
_Avoid_: population, civilian list, civilian spawner

### The world

**House**:
The building a match is fought over, the one the AI's rooms and doorways describe: defenders spawn in it and the
invaders enter it. In a district it is the tower in the centre block; a test world may also be a lone house standing
by itself. Every other tower is scenery to the AI, outside the house.
_Avoid_: building (any structure), base

**District**:
The whole world a match is generated into: a 3×3 grid of blocks, the streets between and round them, and a ring of
shells past the outer street, open only at its checkpoints. One seed reproduces all of it. The house is the centre
block's tower.
_Avoid_: city, map (the navigation map), level

**Block**:
One cell of the district's grid: a tower and the sidewalks round it. The streets run between blocks.
_Avoid_: lot (a parking lot is the lot, below), plot, cell

**Tower**:
An enterable building of a district whose ground floor is built: the walls, doors, furniture and lit rooms of a floor
plan, with one front door onto its block's street, at most one back exit and one elevator lobby. It reads as tall (a
long shadow, a podium, an awning over its door) but has nothing above its ground floor. Nobody spawns in a tower that
is not the house.
_Avoid_: building, skyscraper

**Shell**:
A roofless closed building past the district's outer street: a solid outer wall with no doorway, a floor and a few
partition walls, bare, under construction or derelict. It cannot be entered, is no room for the AI and is left off the
navigation map.
_Avoid_: ruin, building (a tower)

**Checkpoint**:
A way out of the district for civilians and their cars only, where the seed opens the ring of shells at an end of a road
between blocks: a barrier arm over each lane, a pedestrian gate, a booth with no guard, barriers and fence, and a tunnel
mouth with a closed end (`docs/checkpoints.md`). Its **arms** and **gate** are its moving parts.
_Avoid_: blockade, roadblock, border post, exit (a house's back door)

**Fighter**:
A character not of the civilian faction: the player, a defender or an invader. No fighter passes a checkpoint.
_Avoid_: combatant (a match's armed sides), hostile

**Passage**:
Whether something may pass a checkpoint, one rule (`Passage`) for the arms, the gate and the unseen line: a living
civilian may, and a vehicle with a living civilian at the wheel and no fighter aboard.
_Avoid_: permission, access

**Unseen line**:
A checkpoint's collision line across its whole opening, on the city's side of its hardware: it stops fighters and every
vehicle without passage, whatever the arms and gate are doing, and rounds, sight and throws cross it.
_Avoid_: invisible wall, barrier (the concrete ones)

**Walkway graph**:
Where someone on foot goes in a district: waypoints at the corners of every block's sidewalk and straight walks between
them, along the sidewalks and over the crossings of the inner roads. It enters no tower.
_Avoid_: sidewalk graph, path network, nav map (the navigation map)

**Parking lot**:
A stretch of asphalt inside a block, beside or behind its tower, where cars park: painted bays, an aisle and a driveway
across the sidewalk to the street it borders. The seed gives 2 or 3 blocks of a district one (`docs/parking.md`). Not a
block, and not sidewalk: no civilian starts in it. Called a **lot** for short (the code does: `get_lots`).
_Avoid_: car park, garage

**Bay**:
One painted parking space, in one of three bay variants: a lot's, nose-in, straight or angled, or a road's (a **curb
bay**). Published by `DistrictReads.get_bays` with its angle, its four corners and the way a parked nose points.
_Avoid_: stall, space, slot (a squad's)

**Parked vehicle**:
A car or van standing in a bay when a match begins, placed by the match (the spec's `vehicles`; none by default), its
driver's seat empty (`docs/vehicles.md` V9). The garage's car is not one: it is a prop, furniture.
_Avoid_: ambient car, static car

**Bay angle**:
How a lot's bays lie to its aisle, in degrees: 90 (**straight**) or 60 or 45 (**angled**), drawn per lot by the seed. An
angled bay is the straight bay of its variant turned: a parallelogram whose sides run along the car's axis and whose back
and mouth run along the aisle, its nose leaning away from the driveway (a herringbone in a lot with a row each side of
its aisle). Its painted side lines are the lot's **slants**. A curb bay's angle reads 90: its lines are square to the
curb, and it is parallel because its facing runs along the curb.
_Avoid_: bay slant, diagonal parking

**Bay variant**:
A bay's size class: **compact** (a car, tight), **standard** (a car, room to open both front doors whatever is parked
beside) or **large** (a van, room to open its front-left door). Every lot has one of each.
_Avoid_: bay type, bay size

**Parking lane**:
The strip of asphalt beside a road's driving lanes where cars park along the curb: `lane` (145 px) wide, a floor of its own
(`curb_lane`), with parallel curb bays painted in it. A road draws none, one (one side), or two (`docs/parking.md`). Not a lot's
aisle, and not a driving lane.
_Avoid_: parking strip, curb lane (the code's role name for its floor)

**Curb bay**:
One parallel parking space along a parking lane or in a cut-in bay, in one of the three bay variants (compact 250, standard 280,
large 320 px along the curb, a lane across), its `facing` along the curb the way traffic drives. Laid in groups with gaps and
published by `DistrictReads.get_bays` with `kind` `curb`. A lot's bay is nose-in; a curb bay is parallel.
_Avoid_: street bay, parallel bay (the word is "curb bay")

**Cut-in bay**:
A curb bay (a group of one to three) notched as asphalt into a **kerb extension**, with curbs on the sidewalk sides facing it:
what a cut-in road has instead of a parking lane. Also called a **notch** in the layout, as a loading zone's cut is.
_Avoid_: lay-by, pull-in, indent

**Kerb extension**:
Raised sidewalk added beside a road's driving lanes, one lane deep, on top of the block's own sidewalk, on a cut-in road or a
**forced side**; cut-in bays and loading zones are notched into it and a lot driveway's mouth crosses it as plain asphalt. Floor
role `kerb`.
_Avoid_: bulb-out (a crossing's, out of scope), curb extension

**Driving width**:
The width of a road's two driving lanes together: 340 px on every road of a district, parked or not, so each lane is 170 px (a
van with a margin). A parked road is built wider by a parking lane per parked side; the road tile, its centre dash and its glyphs
are the driving width alone.
_Avoid_: road width (the built width, with the parking lanes)

**Door band**:
The strip of sidewalk past a curb bay or a loading zone, its length by 55 px (`door_band`): a parked vehicle's kerb-side door
reaches 54 px out and whoever steps out stands within it. Lamps and clutter keep out of it. A bay whose band would meet a tower's
body is not laid; a tower's podium does not stop a zone (`docs/parking.md` P30).
_Avoid_: door zone (a tower doorway's, `StreetLamps.door_zones`)

**Junction approach**:
The stretch of a road segment at each end that no curb bay stands in: the crossing (58 px) plus `approach` (60 px) from the
junction, so a bay never blocks a crossing or a turn. A loading zone may reach into it.
_Avoid_: stop zone

**Loading zone**:
The stretch of curb in front of a tower's front door where a van can stop: 320 px along the curb, a lane across, painted with a
yellow outline and the word LOADING. Every block without a parking lot has one. Published with the bays
(`DistrictReads.get_bays`, `kind` `loading`).
_Avoid_: loading bay, drop-off, stopping bay

**Forced side**:
A road's side parked only because a loading zone must lie on it, whatever the road drew: a kerb extension of its own.
_Avoid_: override side

**Sidewalk strip**:
The band of a block's sidewalk along a side with notches, laid as floors of its own so that only they are cut at the notches'
ends.
_Avoid_: verge

**Aisle**:
The strip of a lot that cars drive along to reach its bays, at least a van's width and a margin: 170 straight, narrower
at 45 degrees only (160), since a car enters at an angle, but wider at 60 (195 against 170), because the bay's axis lies
steeper to the aisle there. Either way it is long enough along the axis of a bay for a car backing out of it (a car's
length).
_Avoid_: lane (a road's), road

**Driveway**:
The curb cut where a lot's aisle meets the street: sidewalk paving with no curb on its road side, so walkers on it stay
on the sidewalk. Its mouth is kept clear of lamps and clutter.
_Avoid_: entrance, ramp

**Lot finish**:
What a lot is dressed with, drawn per lot: a structure (**open**, **lamps** or **low fence**) and, apart, worn or fresh
paint.
_Avoid_: lot style, lot decor

**Lot fence**:
The low, solid, anchored kerb wall (`lot_fence`) stood along a fenced lot's sides away from its street and its tower; the street
side stays open.
_Avoid_: lot wall, barrier

**Lot lamp**:
One of the one or two lamp posts of a lamp-lit lot, on its back edge, off its bays, aisle and driveway. Published apart from the
street lamps (`get_lot_lamps`).
_Avoid_: parking lamp

**NavWorld** (a world's nav):
The one node that owns a world's navigation (Navigation): what its maps are baked from (the root read, its rooms, the
focus, the bounds), those maps (planning, steering, a district's ring), the holes overlay and the re-baker. A world is
baked by adding one, and is **settled** when its planning and steering maps answer with this world's navmesh.
What hangs on those maps (the steering, ring and avoid maps, what each awaits, the snaps and routes learned) is its `state` and ends with it, at one teardown.
_Avoid_: nav manager, navigation server (Godot's), nav map (one of its maps)

**Steering tile**:
One 512 px region of a district's steering map (`NavTiles`), re-baked only when what reaches it changed. A tick that finds several due tiles starts their bakes a physics frame each on worker threads, never two on a frame (the tiles holding a walker, a living character moving at `REST_SPEED` or more, first, nearest first, then the grid's order), and lands them all together `NavBakeConfig.tile_frames` after the last: the steering map synchronises once a tick, not once a tile (its edge-connection pass is off: ~0.3 ms, it was ~12 ms). A tile's polygon edges along a border are split at the vertices its neighbour has there (the **seam weld**, `NavSeams`), so both sides hold the same edges to the server; the tiles lie on the bake's 4 px cells (`NavTiles.on_cells`).
_Avoid_: chunk, nav cell

**Elevator lobby**:
The empty placeholder room in every tower, marked on its floor "WIP ELEVATOR LOBBY", where stairs and elevators to
the upper floors will go. It holds no furniture and has one interior doorway and no door to the street. In the house it
is an ordinary room to the AI.
_Avoid_: lobby (a tower's front room), elevator

**Dent**:
A hit's shown mark on a wall segment or a vehicle: a wall's is cut into its outline and twin, a vehicle's is a patch
on its mesh. Furniture pieces and characters show none and only count damage (`damage_total`); a door only loses hit
points.
_Avoid_: deformation (the Physics math behind it), wear (the decay a building is dressed with)

### Vehicles

**Suspension**:
The four sprung wheels a vehicle stands on. Each feels the ground under its own point and pushes there, so the vehicle
rises, falls, pitches and rolls with what is under it. A wheel is **down** while its ground is within reach, and the
engine, brakes and tyres act only through wheels down (`docs/vehicles.md` V13, ADR 0023).
_Avoid_: grounded

**Lean**:
How far a vehicle stands from upright, pitch and roll together: the ground under its wheels and its own driving tip it,
and the **tilt cap** bounds it, so it rocks and never flips.
_Avoid_: tipping (a piece of furniture going over), turn (about up)

**Underside clearance**:
The gap under a vehicle's hull over level ground, more than a kerb between the axles and rising to the drawn sill at
nose and tail, so the hull never rests on a floor.
_Avoid_: ride height

**Skirt**:
What closes the underside clearance to a line or a lob, from the floor up to the hull. Nothing that walks or drives
meets it, and to a round or a fragment it and the hull are one body.
_Avoid_: bumper, lower hull

### Height and cover

**Top height**:
How high a piece of furniture really stands, in px above the floor at 1 px to a 3D unit and 42.3 px to a metre (a 1.75 m
person is 74 px): the top of its mass (`PieceHeights.top_of`), with its parts (a sofa's seat, arms and back; a bed's
mattress and headboard) and the base of a piece that hangs or stands over the head. The meshes' sizes are the one truth
(`ObjectMesh*Config`), the height reads them, and `docs/research/3d-cover-heights.md` gives the real sizes. A piece at
least as tall as a posture's head top hides that posture. (The garage's car is a prop, 40 to 60 px; the drivable cars' own heights, `VehicleMeshConfig`, are the vehicles').
_Avoid_: coverage (the 0 to 100 abstract height, gone: cover is the real 3D line against real heights), cover height

**Stance** and **pose**:
A character's stance is what its controller chose, stand or crouch; its pose is the real height of its body, a `BodyHeights`
pose: standing, the duck, or the one a ducked body has risen to. Both are `character.posture`'s (`CharacterPosture`), with the
rise to fire and the headroom check. A hand's stance (`CharacterStanceConfig`) is another thing: how one hand is held.
_Avoid_: body posture (the pose's old name)

**Health** (a character's):
What a character can be hurt and killed by, `character.health` (`CharacterHealth`): its hit points (`current`, `maximum`),
the hittable surface and strike, the armour in `take_hit`, the death and `died`. A striker reaches it through
`Hittable.of(body)`, which answers a body's `health` component, or the body itself when it has none (a piece, a wall, a
door, a vehicle: they implement the hittable contract on themselves). ADR 0020.
_Avoid_: `max_health`, `character.is_dead`, `character.take_hit` (the body keeps none of them)

**Item user**:
Whoever uses an item, as the item sees them: `ItemUser` (Items), the only thing an item, its parts and a throw call on
their user. The domain holding items subclasses it; a character's is `character.item_user` (`CharacterItemUser`), which
forwards to its components. Its `body()` is the user's node, who a shot or a thrown grenade is credited to; its spare
magazines are its `magazines`. ADR 0021.
_Avoid_: item owner, passing an item the character node

**Duck**:
The low posture of a character behind cover: a head top of about 0.85 m (36 px) (`BodyHeights.DUCK`), so a piece of at
least that top hides the whole body. The crouch (C, `character.posture.set_stance(&"crouch")`) is the duck: the drawn body, the twin and sight
are all 36 px tall. A ducked character fires by rising to a fire-over (or standing) pose.
_Avoid_: kneel

**Fire-over**:
The pose a ducked character rises to for a burst when the cover it is behind blocks its muzzle line: its bore about 1.02 m
(43 px), clearing 0.9 m cover with the head and shoulders exposed (`BodyHeights.FIRE_OVER`); it drops back after a short
dwell (`CharacterRiseConfig`, `character.posture`: `docs/cover-and-stance.md` P6). Player and NPCs alike. It rises only as far as it must (`BodyHeights.lowest_clearing`): fire-over for cover up to
its muzzle (about 1.0 m), standing for taller cover up to a standing muzzle (about 1.55 m), and above that it does not rise: it fires from where it stands and the round meets the cover.
_Avoid_: pop-up, peek

**Level shot**:
A shot aimed with nothing under the cursor but floor: it leaves the muzzle (its posture's bore, `BodyHeights.muzzle`) and
flies level toward the floor point, striking whatever stands in that line at that height (a table under the bore is cleared,
a wardrobe over it is not). With a body or the cover hiding one under the cursor the shot is aimed at that point instead
(`Pointer.aim_hit`); an NPC aims at the middle of its target's torso.
_Avoid_: flat shot, fly-over (the old chance a round cleared cover)

**Plan space**:
The floor plan the AI, world generation, navigation and most tests think in: a `Vector2` `(x, y)` that is `(x, z)` on the
3D ground. `PlanSpace` lifts a plan point and a height to a `Vector3` `(x, height, y)` and back, on the render's one
scale (`RenderConfig.unit`); height enters only where it matters (an eye, a muzzle, a top, a grenade's altitude).
_Avoid_: world space (the 3D world's own axes), 2D space

**Plan handle**:
The plain `Node2D` that stands for one sim root (a wall, a floor, a piece, a door, a vehicle, a character) in plan space: its place,
facing and plain data (outline, footprint, groups `BODIES` and its kind's). It is no physics body and holds no shape or layer: no 2D
physics exists. The twin is the truth, the handle the footprint written from it (a wall's, once).
_Avoid_: 2D body, collider

**Twin**:
A 3D body in the twin space (`TwinSpace`) that stands for one solid root, with its real heights: a wall (96 px; its dents are kept as polygon
data on the `Wall` handle, `segment_shapes()`, and cut into the twin), a floor slab, a piece of furniture as one box per part (`PieceHeights`), a door's leaf, a vehicle's body with its skirt, a
character's upright cylinder whose height follows its posture (`BodyHeights`; off while it rides, when nothing reads it). Built by each
domain from outline data lifted by `PlanSpace`; a free piece, a vehicle and a character lead their plan handle, which is written from the
twin each physics frame (only when it moved); mapped back by `TwinSpace.owner_of` (ADR 0014).
_Avoid_: mirror (the old registry that followed the 2D bodies with meshes of its own; it is gone: a mesh is carried on the twin), shadow, proxy (the old stand-in box; there is none)

**Twin space**:
The 3D physics space of the twins (Jolt), the only physics space: no 2D physics is left (`World2D` is read only to find the twin world, whose navigation map the nav is on). Built by `MatchBuilder.stage` for every match and test world, headless too. Gameplay reads it: a 3D ray for a bullet, a
fragment, a sight line.

**Seam**:
A stretch of a room's wall that an earlier room's wall already stands on (`Wall.seams`, `BuildingWalls.add_room`): two rooms that touch share
one wall there, built once by the room built first (one 3D wall, one lintel over a doorway in it). The other room's `Wall`
keeps it as a segment, so its doorways stay cut, with no twin shape.
_Avoid_: shared wall (as two walls), coincident wall

**Walk-over item**:
A small piece (`ItemBody`: a plate, a cup, a bowl, a book) whose highest point is within a step (`DoorFallConfig.step_over`, 10 px) of the floor.
It lies on `PhysicsLayers.TWIN_WALKOVER`: a walker or a car does not meet it and nothing pushes it, the nav map has floor under it, while a round, a
blast and anything that falls onto it still meet it. Stood up, tipped or set on a table it is on `TWIN_WORLD` and an obstacle. `docs/stacked-items.md`.
_Avoid_: flat item, small item (as a rule)

**Emptied piece** (a piece that carries):
A piece whose look used to build loose things in (a shelf's books, a crate stack's crates, a pallet's wrapped boxes, a hotplate's plate and pan, a desk's monitor and mug, a counter's board) and now carries them as items, set where they were drawn (`PieceCarries`, `RoomItems.carry`; its catalogue row's `carries`, or a shelf's `art_opts.loose`). It is drawn and built bare, and the random few-per-top fill skips it. A **place** is one with no mass or art of its own (`crate_stack`, `wrapped_pallet`). `docs/stacked-items.md` SI13, SI14.
_Avoid_: unbaked piece (the decision's name, D21)

**Top** (of a piece):
A flat surface a small item can rest on: a table, desk, counter, shelf or cabinet (`ItemsCatalog.TOPS` by key, `TOPS_BY_ART` by painter; an
empty row, a basin or a mirror is no top). `RoomItems` sets 1 to 3 items on about half of them (a plate or book may be stacked on one) and stacks boxes and crates 2 to 3 high
on a storage room's floor, from an RNG stream of its own after the furniture. `docs/stacked-items.md` SI9. A piece that `carries` items
(a desk's monitor, keyboard, mug and papers; a counter's cutting board: SI13, SI14) holds them from the start and takes no random fill.
_Avoid_: surface (a `SoundSurface` is a floor's sound)

**Lintel**:
The header of a wall over a doorway, from the door's top (84 px) to the wall's (96 px): a twin of the doorway (`ObjectTwins`), so a
ray or a grenade at that height is stopped where one lower passes under. Not the door's leaf, which stands only as high as the door.
_Avoid_: header, transom

**Release height**:
How high (px above the floor) a thrown grenade leaves the hand: the thrower's posture's, standing about 72 px, ducked about 55,
a risen pose between (`BodyHeights.release`, from `CharacterPosture.pose()`).
_Avoid_: throw height, hand height

**Arc planner**:
`GrenadeArc`, Items' one planner of a throw, for the human's throw and the AI's judgment of one: from the release height to the aim,
the lowest arc (by its peak) that clears what is in the twin space and lands near the aim, flown by the same `SmallFlight` stepper the
node uses. Only a roof caps a peak (96 px under a house's or a tower's; `GrenadeConfig.max_apex` in the open).
_Avoid_: trajectory, lob test (the AI's `can_lob` asks the planner)

### Game tests

**Simulation test**:
A game test that declares a world (an arena, a hand-laid layout or a generated house), the actors and objects in it
and which behaviours are on, runs it on the sim clock and asserts what happened: a `GameTest`, `tests/**/*_test.gd`,
named by its id (`projectile/pistol_shot_wounds`). It is what proves a behaviour.
_Avoid_: GdUnit test, integration test; for a test of one AI situation against Von, say scenario test (a Von test)

**Static ledger**:
The one list of what a test changed (`StaticLedger`, General): the overrides of statics, autoload properties and
`Engine`'s, and the resets domains register where they make state. Testing arms it for each test world and unit suite
case and restores it after, newest first; in a match it records nothing.
_Avoid_: restore list, cleanup hooks, saved statics

**Von recording**:
The Von answers of one `requires_von` test, kept beside it as `<name>_test.von.json`: each ask's key (state text, question
and sorted option descriptions) with the pick Von gave. Replay answers from it, so the test needs no server.

**Replay mode** / **record mode** / **live mode**:
How a Von test's decisions are answered. Replay (every normal run) reads the recording; record (`--record-von`) asks a live
server and rewrites the recording; live (`--include-von`, `--require-von`) asks the server and touches no file. All three
deliver each answer the same number of physics frames after its ask.

**Live-only test**:
A `requires_von` test marked `live_only` that never replays: it tests the Von transport itself, or a fight no replay
reproduces. It is skipped without a server.

**Own-process test**:
A test marked `own_process`, run by `run_tests.sh` after the others in an engine process of its own, because its replay
matches its recording only in a fresh process (a debt that needs a follow-up ticket).

**Wrapper suite**:
The gdUnit4 suite that runs one folder's simulation tests unchanged, one case per test id, its cases read from the
folder's files: `tests/<domain>/<domain>_suite.gd`, or `tests/ai/<topic>/<topic>_suite.gd` for an AI topic folder.
The harness's own tests have one apart, run only by `--self-test`.
_Avoid_: test suite (any gdUnit suite), runner

**Unit suite**:
A native gdUnit4 suite of pure logic (`tests/<domain>/<name>_suite.gd`, extends `UnitSuite`): gdUnit's own asserts on a
pure function, no world. It always supplements the simulation tests, never replaces them.
_Avoid_: unit test (for a simulation test), native test

**Change's tests**:
The game tests (`tests/**/*_test.gd`) a change added or modified since its merge-base with `origin/main`, committed or
not; deleted tests, test helpers and sandboxes are not among them. `tools/play_tests.sh` plays them in a window.
_Avoid_: new tests, my tests, ticket tests

**Instruction counter**:
The Mac's native shim (`tools/frame_counter/`) that tells a perf guard how many instructions its main thread retired in
each frame. In a run it is working (a frame-loop guard passes or fails on the counts, and on the milliseconds only in a
quiet run), broken (the guard fails) or gives no counts (the guard judges the milliseconds).
_Avoid_: profiler

**Instruction ceiling**:
The most main-thread instructions a frame of a perf guard may retire, one per figure (average, 95th percentile, worst
frame): the figure's millisecond budget at the guard's own instructions per millisecond, measured in quiet runs (ADR 0024).
_Avoid_: instruction budget

### Runtime coverage

**Run source**:
What a coverage run measures: **matches** (seeded matches played with no human, the Von server live) or **tests** (the
game tests). A report combines the newest run of each source for one commit.
_Avoid_: mode (a match's Watch or Endless mode)

**Instrumented copy**:
A throwaway copy of the repo, in the repo's gitignored `artifacts/tmp/`, in which every statement of the game's
scripts counts its own hits, on the statement's own line so lines match the source. Only the copy is changed; the
real tree stays byte-identical. A run removes it however the run ends, unless kept (`--keep`, `instrument`).
_Avoid_: build, sandbox

**Statement map**:
The list of every counted statement of one instrumented copy: its file, line, kind (function entry, branch arm or
plain statement), function and inner class. Hits are read through it, so a map belongs to one build.

**Hit file**:
The hit counts a run produced, kept apart by unit: one per match, or one per test plus one for the hits made while no
test ran. The hit files of parallel processes merge into one with the same totals.

**Uninstrumented span**:
Code the scanner was not sure how to count and left without counters. The report lists it in its own section and never
reads it as dead.

**Uninstrumented run**:
Matches played with the probe but no counters: the baseline for the counters' cost and for whether they change what a
match does. A report never reads it.

**Failed under instrumentation**:
A game test that failed or timed out in the instrumented copy. Its hits still count; a wall-clock budget can fail from
the counters' cost alone, any other failure is worth checking in the real tree.

**Von starvation**:
A match whose NPCs got fewer Von decisions per game minute than a floor (half the rate of quiet single-process
matches), because the decision server was busy. Its NPCs hold steady, so AI and combat code reads as less run than it
is; the run and the report warn.

### Report tags

Zero hits means "did not run in the sampled matches or tests", never unreachable: every tag is a lead to confirm.

**Dead**:
No hits in any run, and nothing references it.
_Avoid_: unused, unreachable

**Dead branch**:
A dead branch in a live function: an arm of an `if`, `match` or loop that never ran, inside a function that did.

**Test-only**:
Hits in the tests, none in the matches.

**Untriggered system**:
No hits in any run, but referenced: wired up and never triggered in the sample.

**Rare**:
Ran in fewer than 10% of the matches.

**Live-but-unpinned**:
Hits in the matches, none in the tests: live code no test holds in place.

**Noise**:
Code that is not play: the test harness, the dev command server, the debug overlays, the settings menu. Tagged, never
hidden; matches never drive it, so its zeros say little.

### The decision

**Decision job**:
One NPC decision as a resumable job (`decision_job.gd`): the claim against the frame's pool, the snapshot build, the order-refusal step, the prepare steps and the planner's walk, run piece by piece (the radio callouts are read again as the prepare steps end, the last thing before the walk). The controller only asks it for a decision (`request`) and advances it (`advance`); a claim over a job in flight drops that job without a signal, and a refused one leaves the job and the NPC's wish as they were.
_Avoid_: decision walk (the planner's part of it), decision task

**Work unit**:
What `DecisionBudget` counts: a pool of `per_frame` units a physics frame shared by every NPC, spent by pieces at their static `cost_*`. Counted, never timed, so a decision starts the same frame on any machine. A unit is about half a millisecond and the default pool is 6 a frame (`decision-prices.md`). The pool is served by the claim's reason rank, then oldest first (`decision_roster.gd`), at most one decision beginning in a frame.
_Avoid_: tick, time slice, budget (the pool's own name is `DecisionBudget`)

**Piece**:
One step of a decision job with its own price: the snapshot build's start, one analysed hostile, its finish, the order-refusal step, one prepare step, or one planner level. A frame whose pool is untouched runs the next piece even if it costs more than the pool.
_Avoid_: stage, chunk

**Snapshot**:
What one decision knows, worded for Von (`Snapshot`): the facts, the state sections, the option groups, the gun's name and the frozen confinement. Read by `fact`, `group` and `section`; what a walk rarely reads is built when first read.
_Avoid_: snapshot dict, demand (its private builder)

**Decision context**:
What one snapshot build is built over (`DecisionContext`): where the NPC stands, the hostiles and allies it knows of, the radio's calls, the house rooms, what it knew as the build started (its knowledge, split into world and combat) and the decision's own caches (`DecisionCaches`). Each build makes its own, so the snapshot's authors hold nothing of a decision.
_Avoid_: decision scope, know, scratch

**Prepare steps**:
What a decision job builds ahead of the walk, after the order-refusal step, as one priced stepper (`Snapshot.prepare`, `PrepareSteps`): the **group piece** (`leads`, and `entries` first while a stun can be thrown, only for a decision that starts at the root), the **throw piece** (the `grenade_ready` search, in blocks of candidates, a rank pass and routes) and the **grenade piece** (the throws at the hostile the search found one at). What it builds equals the one-shot build's.
_Avoid_: prefetch, group stage, throw stage

### Behaviour

**Primitive**:
What a decision's leaf runs, by name: move, engage, melee, interact, hold, reload, entry, throw, defend, ambush or
follow.
_Avoid_: action (a decision's option), skill

**Primitive module**:
One primitive's own script (`scenes/ai/behavior/primitives/<name>.gd`, loaded by that name): its steps, its state and
its answers to the question set. The running leaf holds one of its own; the behaviour's shared rules ask it and never
switch on a primitive's name. A new primitive is a module and a node in the decision tree.
_Avoid_: adapter, primitive handler

**Question set**:
The fixed set of questions the shared rules ask a primitive module, each with the answer of a primitive that does
nothing special: its life and its walk (`primitive.gd`), and its gait, gaze, entry guard and read-out parts.
_Avoid_: interface (the cross-domain ones), traits

**Walk** (a primitive's):
A stage of a primitive on its way somewhere, its module's `walking()`: the one answer an order, a sealed way, the entry
guard, the doorway views, the leash break and running read, each through its own filter (a fight's walk is one an order
does not stop).
_Avoid_: travelling, walk list

### Where an NPC acts

**Confinement**:
An NPC's four rules for where it may act: its territory (a defender keeps inside the house), the room a `defend_room`
order keeps it to (`docs/leadership.md` LD8), its squad leash (a follower holding no order fights within the leash of
its leader, LD23) and the room a stack held for its leader's go is to enter, which a member of it keeps out of (LD13, D38). All of them must hold at a point. It is one perception part, `confinement`
(`scenes/ai/perception/perception_confinement.gd`), refreshed each tick by the controller; the planner's COMBAT filter
reads the copy frozen into the decision snapshot, behaviour and Combat the live one. An option is judged where it acts
(the spot a grenade is thrown from, else its point), so a territorial defender inside may throw onto a spot outside.
_Avoid_: confines, territory (one of its three rules), leash (another), hold ground (the fight's answer to a contact
where it may not act)

### Tactical entry

**Stack**:
A doorway's stack: the members going into a room through one doorway together, each holding a numbered slot beside it
(slot 1, the point, nearest the door; on one side of the door, or both for a split stack), as the radio describes it
(`docs/tactical-entry.md`). The human invader is a member like any other.
_Avoid_: queue, team (all of a side's members), file (one side's line of slots)

**Claim**:
One member's place in a stack as it radios it: an `&"callout"` with an entry step (`claim`, `ready`, `bang`, `going_in`,
`in`, ... `abort`, `done`), the doorway, its slot and side, and the fields every reader settles the stack by, encoded and
decoded only by `StackClaim` (`scenes/ai/perception/stack/stack_claim.gd`). A member's latest claim replaces its
earlier one; the human's is a full claim too.
_Avoid_: reservation (the human's slot in an allied stack, E16, is one claim), callout (any radio call)

**Claim ledger**:
The claims one listener has heard, the latest per speaker, current for its ttl on the game clock: a `ClaimLedger`, one
each for an NPC's perception, the human's `PlayerStack` and a side's `Squad`, each hearing its own side within its own
range (the squad's unlimited).
_Avoid_: claims cache, heard callouts (the perception's memory of what allies say they do)

**Door stack**:
A doorway's stack built from its geometry and the claims a ledger holds: a `DoorStack`, the one place every slot rule is
settled (same-frame ties and move-up, the human's slot, sides, files, tail and dead ends, the crossing order, the
thrower, whether the stack is held for its leader's go and its release, the mode it goes in) and a slot becomes a
point, so every reader gets the same answer.
_Avoid_: stack layout (its `layout()`, what the markers draw), slot rules

**Stack member**:
One member's own claim in a stack, as it keeps it: a `StackMember` (`scenes/ai/perception/stack/stack_member.gd`)
holding its slot, side, claim frame and spot, step, grenades and order fields, and running claim, keep and settle
against a `DoorStack`, the side it asks for handed in. Each NPC's entry and the human's `PlayerStack` own one, and the
snapshot's slot guess, the perception's held room and the human's look for a team build one for a moment; its `me()` is what a `DoorStack` reads of a member asking about itself.
_Avoid_: me dict, reservation (the human's E16 slot is one stack member's claim)

**Doorways**:
What everyone in a house knows about getting through its doorways into its rooms: one `Doorways`
(`scenes/ai/perception/doorways.gd`) a house, built by the match builder and handed to every NPC, squad and human stack.
It works out each way in, doorway view, ambush ranking and set of bodies once, for all of them, and ends with its match.
_Avoid_: entry geometry (one way in's is its doorway geometry), doorway cache, AgentEntry

**Doorway geometry**:
One way in, through one doorway into one room: the door's frame, the room, its corners (hard: unseen from just outside
the threshold), the pie arc and how many it takes. A read-only `DoorwayGeometry`, answered by the house's doorways.
_Avoid_: entry geometry, geometry dictionary, layout (where the stack stands is its stack ground)

**Stack ground**:
Where a way in's stack stands: the slots against the wall on either side and, past what the wall holds, the open floor
and the tail, or the cap at a dead end (`docs/tactical-entry.md` E20). A read-only `StackGround`, held by the doorway
geometry.
_Avoid_: stack layout (`DoorStack.layout()`, what the markers draw), slot positions

### Squads and orders

**Squad order**:
What a leader told the members it names to do (defend a room, stack on a doorway, ambush it, cancel, go): a `SquadOrder`
(`scenes/ai/perception/squad_order.gd`), made only by the side's `Squad`, carried on `&"order"` and changed by nobody; a
go gives its holder a new one (`released`). Why a member's order ended is that member's own record, not part of it
(`docs/leadership.md` LD5).
_Avoid_: command (what the human picks in the command menu), request (what a leader asks the squad to order), order
dictionary

**Attack doorway**:
The doorway into the AI defender leader's room that an attack from a threat its side's radio placed comes through: the
last doorway on the shortest way, doorway to doorway, from the threat's room (outside counting as a room) into the
leader's (`scenes/ai/team/attack_door.gd`, `docs/leadership.md` LD29). Its crew is ordered to ambush it.
_Avoid_: entry door, front door (an attack doorway may be any doorway of the leader's room)

**Rear guard**:
The member an AI defender leader keeps back when it orders three or more to ambush the attack doorway: the last spawned
that is not the leader. It holds no order, follows the leader and is free for the next order (`docs/leadership.md`
D34).
_Avoid_: lookout, sentry (it watches no approach of its own)

**Primed ambusher**:
An NPC holding the ambush of its live order at its post: its sight tests every character in its view cone every frame
and its body moves after every other in the frame, so it wins a same-frame tie with an entrant (`docs/leadership.md`
D37).
_Avoid_: posted ambusher (one still walking to its post is not primed), camper

### Doors

**Doorway**:
The gap in a wall between two rooms, or between a room and the street, as `WorldGen.get_openings` reports it: its centre
(`pos`) and its `width` (60 px inside, 69 px for the front and the exits), cut in the wall's centreline. A wall's outline
reaches half its thickness into the gap, so the free passage between the jambs is narrower by a wall's thickness. A
doorway with no door is an open gap.
_Avoid_: door (the leaf that may stand in it), opening (the data record of one)

**Door**:
The hinged leaf standing in a doorway: a `Door` (`scenes/objects/door/door.gd`), a body driven by code, in four materials
(hollow-core, solid, steel, glass-panel) and their styles. It opens one way only, is damaged, bursts open at a kick and is
knocked down at 0 HP. It publishes the door contract (architecture interface 24).
_Avoid_: door stack (the AI's stack of members at a doorway), vehicle door (a car's, `VehicleDoor`)

**Leaf**:
The swinging panel of a door, which the door's body is: a rectangle a little shorter than the door's `width` (`DoorConfig.leaf_slack`) and `leaf_thickness` thick (`leaf_size()`), turned about its
hinge between shut and `open_angle` (90°). Knocked down, it comes off its hinges as a free body that lies where physics leaves it (flat, or leaning on something) and is no longer a leaf in the doorway.
_Avoid_: panel

**Push side / pull side**:
The two sides of a door. The pull side is the room the door swings into (`swing_into`): the leaf comes toward someone
standing there as it opens. The push side is the room it swings away from: a kick or a blast from there drives the leaf the way it
opens and wears its latch; from the pull side it only damages the door.
_Avoid_: front/back, inside/outside (a door between two rooms has neither)

**Latch side**:
The side of a door's doorway opposite its hinge, where the latch jamb and the handle are: where someone stands to work the
door (`latch_side_spot(from)`). The hinge side is the other.
_Avoid_: handle side, open side

**Ajar**:
A door open part way: more than shut and less than wide open. A door is shut at 0°, wide open at its `open_angle`, ajar between; one
passes a character once its `gap()` is wide enough. An ajar or open door is not latched: one kick from its push side throws it open, a
walker turns it about its hinge, away from the walker (`docs/doors.md` DR10).
_Avoid_: half-open

### The player's view

**View**:
What the screen shows of a match for the human: the live world inside the view cone, the memory outside it and nothing that
moves out of the cone. It is built for one character, the human in a played match; Watch and Endless have none.
_Avoid_: fog of war, vision mask, player view (the node's name)

**View cone**:
The exact area one character sees right now: the cone round its facing out to its view distance, joined to the near bubble round
it, bounded by whatever breaks its line of sight (walls and tall furniture, not low furniture or a glass-panel door).
_Avoid_: field of view (only the cone's angle), sight cone, vision cone (the NPCs' debug drawing of the same area)

**Cone job**:
One rebuild of the view cone, stepped `slice_units` of engine work a physics tick (`ViewCone.begin` / `step`, run by `ViewPipeline`) and published when done: the cone shown is the exact cone of the pose the job started from, usually 2 to 4 frames old (up to 6, at most 10 for the longest job), in the world as it was then. A change of the world between slices restarts it from the live pose; a change of the viewer's pose alone does not.
_Avoid_: rebuild (the whole of it in one frame is still `ViewCone.rebuild`), pose lag (the old one-frame wait, gone), decision job (the AI's)

**Published pose**:
The eye and facing a cone job started from, which the cone shown is the exact cone of (`PlayerView.published_pose()`): a pose the viewer stood at usually 2 to 4 frames ago (at most 10), never one made up.
_Avoid_: current pose, live pose (the viewer's now)

**Memory**:
The picture of the world as the human last saw it, drawn in greyscale outside the view cone and black where it never looked. It
holds only what was on screen when seen, starts empty with the match and never fades.
_Avoid_: fog, explored map, the AI's memory of what it knows

**Moving / at rest**:
Whether a thing is drawn only inside the view cone or is remembered where it lies. The living, bullets, grenades in flight,
hit particles, flying debris, blood spray, a burst's look and a vehicle under way are moving; a dead body once its ragdoll
sleeps, a dropped item, a spent casing, a grenade lying still, a parked vehicle and the house and street are at rest.
_Avoid_: dynamic / static, live / baked

**Seen area**:
The part of the world the view cone shows live this frame (the cone last published). A character or a blood pool wholly outside it is not repainted, since
nothing would show it.
_Avoid_: visible region, culled

### The 3D render

**3D render**:
How every match is drawn: the near top-down view of the twin space's 3D world, 80 degrees, wearing the 2D painters' flat art (there is no 2D render and no render mode: there is no mirror, ADR 0015). The 2D world is
hidden and never drawn; a test world is shown by the same view in a window.
_Avoid_: render mode, view mode, graphics setting, 2D render

**Mesh carrier**:
Art's `MeshCarrier`: the view draws the twin space's 3D world, and the carrier hangs each body's mesh (the one its domain's builder makes) on that body's twin, so the picture is where the twin is and nothing writes the mesh. A body no body kind claims, or no builder answers, has no mesh (there is no stand-in box); the drawn things that are no body (a floor stencil, a lying item) are shown by Art's `MeshFollower`. 2D `(x, y)` is 3D `(x, 0, y)` at the one scale `RenderConfig.unit` (ADR 0015, which supersedes ADR 0013's mirror).
_Avoid_: 3D mirror, proxy

**Mesh kit**:
Art's code-built low-poly solids (`MeshKit`: box, wedge, cylinder, sphere, capsule, cone, extrude, loft, revolve, and `pose` to turn and place a solid), their cache (`MeshCache`: the same inputs, the same `Mesh`) and node helpers (`MeshNodes`: the
shared toon material, a decal), in the art's px so a builder never multiplies by `RenderConfig.unit`. Each domain builds the meshes of its own things from it, beside its painters.
_Avoid_: model, asset (no model files are imported)

**Body kind**:
What a domain registers for one kind of body it owns (`BodyKind`, Art): which bodies are of it, and how they and their meshes behave in the 3D render (turning, being seen first, the wall fade, riding, death). Art reads it instead of probing the body.
_Avoid_: body type

**Mesh hook**:
How a domain plugs its meshes into the 3D render: into Art's `MeshRegistry` (`MeshCarrier.registry`) it adds its body kinds and its builders, each a key (a kind's, or a finer one for a single art id) to the function that builds a body's mesh; the follower's `track` / `track_group` do it for drawn things that are no physics body. A mesh node may update itself (`mirror_update`), be rebuilt (`remirror`) and decide its death (`on_body_died`).
A body no kind claims, or no builder answers, has no mesh.
_Avoid_: plugin

**Pixel post**:
What makes the 3D picture read as pixel art (`PixelPostConfig`, Art): the scene is drawn at a low internal resolution (a picture pixel is one art pixel,
`round(zoom)` screen pixels wide, `RenderConfig.texel_match`; at most `max_lines` rows) and shown with nearest filtering, through toon materials that share
one light (the sun stepped into `PixelPostConfig.bands` bands, a lamp's pool shaded by `ToonLightConfig.pool_levels`) and an outline pass under the camera.
_Avoid_: shader (it is the material, the outline and the resolution together), filter

**Flat paint**:
A painter's own art with no light baked in (`PixelArt.render_flat`, Art): what the 3D meshes wear, so the toon bands shade it and the picture is the 2D art, not a second look.
_Avoid_: albedo render, unlit paint

**Textured toon**:
The toon material of a mesh that wears flat paint (`MeshNodes.textured`, `toon_tex.gdshader`): the art projected straight down onto the top faces, the art's edge texels on the sides, every texture read from one texture array.
_Avoid_: texture mapping, UVs (the art is projected, no mesh carries UVs)

**Quarter turn**:
What Q and E do in the 3D render: the camera yaw steps 90 degrees, eased, and rests only at north, east, south or west (`CameraRig.turning()`). The map spins; north is up at rest.
_Avoid_: rotate, orbit

**Ground plane**:
The flat 3D plane the 2D world lies on (`y = 0`); a 2D point is a point on it, and the 2D overlays (the view cone, debug markings) are
drawn on it.
_Avoid_: floor (a room's `Floor` object), map

**Ground layer**:
The `CanvasLayer` (`GroundLayer`) a 2D debug overlay is moved under in the 3D render (one shared layer for all the match's debug overlays), so it draws over the 3D view
flat on the ground plane: its transform is the 3D camera's ground-to-screen affine, so it lies on the floor at any yaw.
_Avoid_: overlay canvas, HUD layer

### Lint

**Lint rule**:
A project-specific check over the tree that the engine's analyzer cannot make, one module per rule. It reports lines
and never fixes them, one failing rule fails the lint, and a justified exception is a visible allow entry with a
reason.

### Setup

**Von home**:
The per-user folder that holds Von's install: its software and its weights.
_Avoid_: Von folder

**Bootstrap**:
The one command per operating system that installs or upgrades everything the game, Von and the dev tooling need on a
machine, at the pinned versions. It does only what is missing or out of date, so running it again installs nothing and
carries on from where an earlier run stopped.
_Avoid_: installer, setup script
