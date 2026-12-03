13. **Testing → every domain** (a second composition root, like `main.gd`; the domain is `domain-testing`)
    `scenes/testing/` builds a test's world and drives it through the other interfaces only. Nothing depends on Testing.
    - **World:** WorldGen (1), or an arena / hand-laid layout from the three factories (2, with `WallFactory.openings_for`), staged by the
      match builder (23): `MatchBuilder.stage` bakes the world's nav and waits until it is `settled` (9), before any actor enters. Each enters by `MatchBuilder.enter` (bound before the tree).
      `t.world.match_handle` is the staged `MatchHandle` (23) in every world, and the world's `house`, `district`, `rooms`,
      `openings`, `squads` and `player_stack` are read-only getters over it. `TestSetup.declared_match` runs `MatchBuilder.populate`
      over it; `TestSetup.squads` runs `MatchBuilder.squads_over` (read `t.world.squad(faction)`, `t.world.player_stack`).
    - **Nav:** `t.world.match_handle.nav` (9): `rebake_now`, `settled`, `region`, the `updater` (its `timer`) and the `overlay`'s holes. Never find
      them by child-node name.
    - **A district world:** `TestSetup.district(seed, plan := "", entrance := Vector2.ZERO)` declares `{ kind: "district", seed, plan,
      entrance }` (`--seed=N` pins its seed too). `TestWorld` builds no district itself:
      `MatchBuilder.stage` (23) generates (1) and bakes it. `t.world.district` is the district
      root (null in any other world); `t.world.house`, `rooms` and `openings` are the centre tower's, so every injected NPC is bound as in a
      house. A district world takes no placed objects (a `push_error`); the tower reads are `DistrictReads` (1). Pin parking: `worldgen.curbs`.
    - **Actors:** character scenes plus the controller contract (7): a puppet `ScriptedController` or `player_controller.gd` on
      `character/character_base.tscn` (controller-less). `TestSetup.vehicle(id, kind, pos, rotation := 0.0, props := {})` instances
      `res://scenes/vehicle/<kind>.tscn` under the world root after the bake (not carved) and waits one physics frame; `t.vehicle(id)` reads
      it back (19); the puppet presses Space with `use()` (what is nearest its aim: a chair, a door in reach or a vehicle), turns a door with `turn_door(steps)` (the wheel
      with Space held) and drives with `drive(throttle, steer, handbrake)`, writing `movement.move_input` / `movement.run_input` as the
      player's keys do.
    - **Doors:** a hand-laid layout's doorway may declare `door: { material, style, hinge, swing_into, angle?, name? }`; the layout builder
      builds it with `WorldGen.door_definition` and `DoorFactory.spawn` (1, 2, 24) and `t.object(name)` finds it. A generated house is
      built with its doors unless the switch `worldgen.doors` (`WorldGenDoorConfig.enabled`) is off.
    - **Events:** `EventBus` and character signals (7, 10) feed its event log.
    - **Behaviour switches** set existing exported props and config-holder `static var`s by name, and an NPC's tunables by the indexed
      path `tuning:<topic>:<name>` (7). A name the holder lacks fails the test. `Settings` (14) starts each test at its defaults; then these apply, and all are restored after. Examples:
      `BloodConfig.enabled`, `PhysicsConfig.debris_enabled`, the Audio `audio.sound` switch.
    - **Perf replays:** the switch `testing.allocation_padding` (`AllocationPadding.enabled`) has `TestWorld.build` allocate loose nodes
      and physics RIDs first, shifting every instance id and RID; a catalog entry's `extra_switches` (name -> on, set by `TestSession`
      after the test's `configure`) lets a test replay another's world under its own terms (`tests/_perf/guard_replay.gd`).
    - **Von without a server:** script the answers through the AI decision sub-domain's `DecisionStub` statics and read what was asked off
      `DecisionStub.requests`, or (`requires_von`) replay the test's recording (`VonRecording`, `<name>_test.von.json`) through the stub's
      REPLAY mode, which `TestVonGate.mode_for` picks from the run flags (`--record-von`: RECORD, `--include-von` / `--require-von`: LIVE;
      a `live_only` test: no stub); the session's `von` part drives `DecisionServerLauncher` where a run needs the real server;
      `DecisionBudget.per_frame` (work units a frame's decisions may spend, default 6: a unit is about half a millisecond, a build lands in three frames with a hostile, four with two; a test that needs one to run whole in a frame sets the pool to 1 and every `cost_*` but `cost_start` to 0, `tests/_ai/job_fakes.gd` `whole_prices()`), its `cost_*` piece prices (`cost_throw_block` / `cost_throw_rank` / `cost_throw_route` price the throw piece's steps, `throw_block` the raw candidates a block step works through; `cost_group_unit` the group and grenade pieces' steps) are set the same way (at most one decision begins in a frame whatever `per_frame` is, `decision_roster.gd`); a native suite steps the decision job (`decision/decision_job.gd`, the controller's `_job`, a preloaded part with no `class_name`) by `DecisionBudget.frame_source`, ending with `DecisionBudget.reset()` (which also forgets the jobs in flight). `DecisionBudget.Roster.claims()` counts the decisions that have begun (a perf test's worst-frames report reads its rise).
    - **The twin space:** `MatchBuilder.stage` builds the world's `TwinSpace` (29) as a match's, so a test casts 3D rays into the solid bodies' twins: `t.world.twin_space()` (helper `tests/_general/twin_probe.gd`); a body placed after the stage is twinned on the next physics frame.
    - **The picture:** the in-game runner and a `--shots` run show a test world by Main's 3D view (27; `TestSession.picture`), a test that builds its own declares `TestSetup.own_picture()`; a headless world builds no 3D view.
    - **Runner:** `TestSetup.lock_interaction` (`camera` / `pause` / `overlays`) shuts out user input a test would trip over; the test
      sends its own through `TestContext.inject`, which the lock lets through. The runner builds the UI's `PerformanceOverlay` for the
      bar's `PERF` toggle and hands every other toggle to the world's `set_overlay`, which routes by the match's one rule
      (`MatchBuilder.set_overlay`; the bar is 22): any NPC flag reaches the NPCs in the bar's scope, and its "Show on" row (`OverlayRegistry.scopes_of(MODE_PLAY)`: `defenders`,
      `invaders`, `all`, default `all`) reaches the world's `set_overlay_scope(scope)`, applied by `MatchBuilder.set_overlay_scope`. Its scene carries General's camera (`general/camera_controller.gd`; `GameTestSuite`
      makes one of its own): `frame(targets, within)` points it at the setup's camera targets (every actor by default); clear `pan_enabled` where a
      human-driven player walks on WASD or the test locks the camera.
    - **Pointer:** `Pointer.inject(screen)` (26) stands a screen point in for the mouse wherever its position is polled (the player's aim,
      the camera's look-ahead, the command menu's non-mouse fallback) until `Pointer.release()`, and never warps the real mouse; a test
      re-injects each frame to hold a world point while the camera eases. `TestWorld.restore` releases it after each test.
    - **Sandboxes** (`sandboxes/`) may draw through Art (12: `PixelCanvas`, `PixelArt.render_flat`) and render a sound with `SoundBank.recipe_for(profile)` / `SoundSynth.render(recipe, seed_value) ->
      AudioStreamWAV`, played on their own `AudioStreamPlayer2D` (not the `Sound` service, 16).
    - **Main ↔ Testing:** Main reaches Testing only by changing scene to `testing/test_browser.tscn`; the browser's Back returns
      to `main.tscn`. Beyond that Testing knows only the match builder (23). The UI widgets it shows (`test_browser_window.gd`,
      `test_browser_list.gd`, `test_result_hud.gd`, and the `TestBrowserState` value object) take plain dicts and emit signals.
    - **gdUnit4** (`addons/gdUnit4/`, v5.1.1) is Testing's one outward dependency: `GameTestSuite` and `UnitSuite` extend
      `GdUnitTestSuite`, and the session hook `test_report_hook.gd` (named in `project.godot`'s `[gdunit4]`) writes a run's report; no
      game domain names the addon (`domain-testing`).
