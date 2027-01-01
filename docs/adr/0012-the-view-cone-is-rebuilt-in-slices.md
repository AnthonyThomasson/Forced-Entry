# The player's view cone is rebuilt in slices, and the cone shown is usually up to 2 frames old, at most 8 (10 held)

The view's cone (`docs/player-vision.md` V1) costs 6 to 11 ms a physics frame in a district match while the viewer walks or turns:
it is rebuilt almost every frame (the eye changes every frame), whole, in one tick. In a 10v10 with the view on an NPC that tick is
what the match's frame budget cannot spare (issue #195). The rebuild is now a **job stepped by work units** (`ViewCone.begin` / `step`, a unit being a ray cast, a
region shape query or a far-face probe), run `VisionSliceConfig.slice_units` (about 3.5 ms) a physics tick by `ViewPipeline`, and the
cone is published when the job is done. The cone the player sees is therefore the exact cone of the pose the job started from, usually up to 2
frames old (a job of 2 ticks, the median), up to 4 (3 ticks) and at most 8 in the district grid (5 ticks; measured loaded on 2026-11-19, the corners priced at 225 units); `vision/pose_lag_bounds` holds a job to 6 ticks, 10 frames. Before the corners were priced for the twin space (2026-11-12) it was 2 to 4, up to 6 and at most 10. This record says why that latency is accepted and what was not done.

**Addendum, 2027-01-01 (#371).** The corners' prices are `cost_shape` 60 and `cost_hits` 35 a chunk (165 for a median read),
pinned at the user's 150 (2027-01-01) within 15 % by `perf/cone_corner_cost`; the figures above and below are those of their
dates. In the district the test reads, a job is now a median 3 ticks (34 to 37 % over three, at most 5), so the cone shown is
usually up to 4 frames old and at most 8. The measurements and why the query got cheaper: ADR 0017, 2027-01-01.

## What the pipeline does, and what it never does

- A stale view starts a job from the live eye, facing and sight; each tick steps it; on completion the cone, bubble and eye are
  swapped in together (double-buffered, `ViewConeBuffer`), `SeenArea` is written and the memory paints from them.
- It **never shows a mix of two worlds**: a change of the world between slices (a blocker moved, changed shape, joined or left, a
  blocking character, a changed sight number) drops the job and starts it again from the live pose. After `restart_cap` (2) restarts in
  a row the next is built whole in one frame, so a world that changes every frame still gets a cone, every fourth frame (a whole build a frame was the cost before).
  Amended (#194): not when the change is slow moves only (every blocker in reach within `settle_px`, 1 px, of the job's snapshot, no signal, no joined blocker, the sight as built): that restart begins a settling job, still a slice a tick, which treats those moves as where they were; the cone it publishes is the world's to that (V1), and a settling job restarted is built whole.
- It **never extrapolates**: the cone published is a fresh cone of an eye the viewer stood at, so the memory (V4, never cleared)
  never holds area no eye saw. A change of the viewer's pose alone lets the job finish on its start pose (restarting for it would
  mean a moving viewer never publishes).
- An eye that jumps (a teleport, a vehicle: past `jump_px`, 48) is built whole at once, so the cone is never more than a jump behind;
  so is a view's first cone.

## The latency accepted

A walking viewer's cone is usually up to 2 frames (about 8 px at a run, 5 px walking) behind its eye, the facing 2 frames behind its
turn; in about a tenth of a district's views (a job over 3 ticks) up to 8 frames (about 34 px at a run), and the test holds 10 (about 42 px at a run). (Before the corners were priced for the twin space it was up to 4 frames, in a quarter of the views up to 6, at most 10.) The longer bound is the
corners' price: they cost about 2 ms, as much as a slice of rays, and priced as one unit they made a start tick of 6 to 7 ms. `cost_shape` was 450, so
a job was the corners' tick plus its rays' ticks, one more than before (a district job a median 3 ticks, 26 % over 3, the most 6; before a median 2,
11 % over 3, the most 5). The user accepted the longer lag on 2026-11-12 (#195, the frame tail) over a larger slice or a cheaper price that would fit a start tick
with some rays. On 2026-11-19 (#194) the user chose the cheaper price: the corners are a 3D shape query in the twin space now, about 200 to 225 units, so `cost_shape` is 225,
the start tick holds the corners and the first rays, and a district job is a median 2 ticks (the most 5, 10 % over 3: measured loaded, to be measured again quiet). The user accepted that (issue #195, Agent Brief rule 7) because the alternative is a frame budget the 10v10 cannot meet. It
replaces the earlier pose lag (`rebuild_gap`: an eye 5 px or a facing 1 degree off waited one frame), which was the same trade at
one frame, and only for a slow walker: a quick turn (6 degrees a frame) was past its bounds and rebuilt every frame.
Now the job's length is the lag and a moving viewer's cost is a slice a frame, whatever the pose does. A mover entering or leaving the
seen area (V11) shows when the next cone publishes.

## Not done

- **Porting the cone to native code** (GDExtension / C++). It would cut the GDScript half of the rebuild (about 4 of 10 ms), not the
  engine's ray casts and shape query, and it adds a native build step to a project that is pure GDScript. The slice is a bound on a tick whatever the code is made of; a native port would shorten the job,
  not remove the need to cut it.
- **Two slices instead of a work-unit budget.** Half the cone in each of two frames halves the age but leaves a 5 ms tick, and the
  cost of a world with more shapes grows with no bound. Units bound the tick, and what a job costs (the rays of a district job a median 511 units and the corners about 200 to 225 (`cost_shape` 225), a house's rays far fewer) decides its length, not the other way about.
- **Freezing the world for the job** (a snapshot of the blockers). The rays read the live physics space, so a snapshot would have
  to copy every shape in reach each job; checking `ViewWatch` each slice (0.005 ms) and restarting costs less and keeps the cone
  the plain one's, vertex for vertex.
- **Extrapolating the cone** to the live pose (turning or shifting the old polygon). A polygon from a pose the eye never stood at is
  a made-up cone, and the memory would paint it.

## Where it lives

`scenes/vision/view_pipeline.gd` (`ViewPipeline`: the start, restart, whole and publish rules), `view_cone.gd` (the job; the vision
skill's `cone-job.md`), `view_watch.gd` (`world_changed`: what the job asks each tick), `vision_slice_config.gd`; the reads
`PlayerView.starts()`, `building()` and `published_pose()` (interface 25). Tests: `vision/pose_lag_bounds`,
`vision/cone_restarts_on_world_change`, `vision/cone_skip_exact_sliced`.
