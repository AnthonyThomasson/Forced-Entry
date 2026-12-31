23. **Main / Testing → MatchBuilder: building a match** (`scenes/match_builder.gd`, `class_name MatchBuilder`, a `RefCounted` of statics; in the
    composition root with `MatchHandle`, `MatchHuman`, `MatchCivilians`, `MatchVehicles` and the placement helper `match_spawner.gd`; flow and placement: `domain-main`).
    Main and Testing (13) build through it; no domain knows it.
    - **The match spec**, a plain dict: `MatchBuilder.spec(overrides := {}) -> Dictionary` lays `overrides` over the defaults. `seed` (the
      house's; also pins placement, guns and styles; 0), `plan` (floorplan key, "" = by the seed), `entrance` (where the front entrance
      lands), `house` (a house, layout or arena already built, staged instead of a generated one; null), `defenders` / `invaders` (`{ count,
      loadout, at }`: 1 each, the side's loadout, optional explicit start points, one NPC each; a side given keeps the defaults of what it
      does not name), `human` (`{ node, side, lead, at }`: the human's character, `&"defender"` / `&"invader"`, whether it leads its side's
      squad, an optional start; `{}` none), `civilians` (`CIVILIANS_BY_WORLD`, -1: 100 in a district, else none; a count: that many), `vehicles` (parked in the district's bays; 0; `docs/vehicles.md` V9), `wait_nav` (true), `spawn_clearance` (20), `invader_margin` (80), `front_step` (px out of the front door an invading human with no `at` starts; 0: where it stands; defenders ignore it. Main: `run.entrance_distance`), `overlays` (`{ show_<x>:
      bool }` by `OverlayRegistry` flag; a flag not named starts off). Side loadouts: `INVADER_LOADOUT` (a stun, a frag, helmet, shirt, plate
      carrier with steel III plates, tactical pants, boots; the gun is the `LoadoutConfig` default) and `DEFENDER_LOADOUT` (`{}`). Faction ids: `Factions` (11). NPC and civilian scenes: AI's `NpcScenes` (7).
    - **The handle**, a typed `MatchHandle` (read by field, not string key), 15 fields: `world`; `house` (where the match is
      fought) with its `rooms` and `doorways`; `district` (null for a lone house); `site_rooms` (the site's every room); `nav` (9);
      `twins` (29); `combatants` (spawn order, the human last); `crowd` (`MatchCivilians`, made with the handle: its civilians are never in `combatants`, armed or squads); `squads` (faction
      -> `Squad`); `player_stack` (17, or null); `leader_overlay`; `view` (the human's `PlayerView`, 25: null with no human or with
      `VisionConfig.enabled` off); `human` (null with none). Also `squad_of(faction)`, `site()`, `vehicles()` (those under
      `world`; a method: the handle is at its variable cap). No overlay scope.
      `MatchHuman` (`node`, `side`, `lead`, `at`): the spec's `human` through the one parser, `_human_of`; read
      `handle.human`, never the spec's.
    - **Building:** `build(match_spec, world: Node2D) -> MatchHandle` (coroutine): `stage`, then `populate`; null when torn down during
      the wait.
      - `stage(match_spec, world) -> MatchHandle` (coroutine) is the world stage: `world` is registered with `WorldRng` (11), the spec's
        `house` moved under it, or a district generated from its `seed`, `plan` and `entrance` (1), its parked vehicles added under
        `world` (`MatchVehicles.populate(world, site, count, seed)`), and the twin space (29) built. Then its
        nav: one `NavWorld.add` (9) over the district root (or house) with every tower's rooms, the house's as `focus`,
        `WorldGen.district_bounds` (a house: none), the holes overlay set by the spec's `overlays`, and one `NavWorld.start(wait_nav)`; then the match's one `Doorways` (AI). It lights nothing (20). Makes the handle, `world` to `twins` set; null if `world` is
        freed in the wait.
      - `populate(handle, match_spec) -> MatchHandle` fills and returns the staged handle (null for a match torn down): defenders and
        the invader team placed through `match_spawner.gd` from one RNG seeded with `seed` (or at the sides' `at`); the human joined to
        its side (faction, start, drawn just above the site); civilians
        (`MatchCivilians.populate`); the combatants armed, styled and ranked (`arm`); `squads_over`; every overlay but the holes (the
        stage's) started through `set_overlay` (scope `all`) by the spec's `overlays`; the human watched (`PlayerView.watch`, 25).
    - **Entering:** `enter(handle, character, at)` places `character` at world point `at`, hands its controller the site
      (`enter_site`, 7), then adds it under `handle.world`, in that order. The site is a `SiteInfo`: the handle's
      `doorways`, the front entrance; which side heads for it is the AI's.
    - **Civilians, once** (`handle.crowd`): `civilians` (spawn order, the dead until they leave).
      - `static populate(handle, count, match_seed, placed := [], clearance := 20.0) -> Array` (starting crowd and test actors): stands `count` new ones outside (negative: the default; none where `CivilianController.shut_in(ground, at)`
        says), dresses them, lists them in `crowd.civilians`, and hands them and the `placed` ones (not listed)
        `walk_on(ground, seed, spots: CivilianHideSpots)` (`domain-ai` (`civilian.md`); ground: 1), one spots object a match. Returns
        those new (`domain-main` (`placement.md`)).
      - `join(at := Vector2.INF) -> Node2D` adds one by the same steps: at exactly `at`, or a drawn clear spot (off stopped vehicles); null with
        none (`docs/civilians.md` CV17).
      - `leave(civilian)` removes one of `civilians` at once: the controller's `let_go`, off the list, `queue_free`,
        `WorldRng.forget`. Nothing for any other character, or a second call (CV18).
    - **Arming and squads:**
      - `arm(characters, match_spec)`: each by its faction's side loadout through `LoadoutConfig.apply` (6), the guns drawn from `seed` XOR
        `LOADOUT_SEED_SALT`.
      - `style(characters, match_spec) -> Array`: one `apply` style per character, from `seed` XOR `STYLE_SEED_SALT` (`docs/outfits.md`;
        ranks: `domain-main`). Read off `CharacterStyleConfig.styles`, `styles_of(faction)`.
      - `squads_over(handle, members, human: MatchHuman, leaders := false, claim_ttl := Squads.CLAIM_TTL_OF_NPCS)` (matches and test
        worlds): `Squads.build` (21, `squads-build.md`) over `members` and the handle's site, then the squad-leaders
        overlay (shown when `leaders`), both under `handle.world`; fills `handle.squads`, `player_stack`, `leader_overlay`; returns
        nothing. `human`'s character must be in `members` (`squads-build.md`).
    - **Overlay routing:** `set_overlay(handle, flag, on, scope, extra := [])`: `NAV_HOLES` to `nav.show_holes`, `LEADERS`
      to `leader_overlay.show_leaders`, any other non-global flag to the handle's `combatants` plus the caller's `extra` NPCs. `PERF` is
      the caller's (22). `set_overlay_scope(handle, flags, scope, extra := [])` applies `flags` at once to the same NPCs. Both go
      through the one gate, `apply_overlays(npcs: Array, flags, scope)` (Testing also calls it per spawned actor): `OverlayRegistry.apply`
      as given for an NPC `OverlayRegistry.in_scope` of `scope` (`all`, `defenders` or `invaders`), all-off for the rest, nothing for a
      character with no AI controller (the human). The caller keeps the scope. A null handle: only `extra`.
    - **Setup specs** (Main's): `spec_from_setup(config, base := {}) -> Dictionary` reads the setup window's config (22) into a spec
      over `base` (its `seed`, each side's `count` and loadout keys, the human on its `side` with `lead` in a played match, none in Watch or
      Endless); `random_spec(rng, base, most) -> Dictionary` draws an endless run's next one (seed 0, each count in 1..its most, a random
      gun and outfit per side keeping the grenade counts).
    - **Main's one way in:** `Main.start_match(spec) -> MatchHandle` builds `spec` under a fresh `World` node (`MatchBuilder.build`, the
      spec's `overlays` replaced by Main's flags) and wires the HUDs on the handle (17, 18, 21, 22); null as `build`.
    - **Testing (13):** `TestWorld` holds the handle it stages (`match_handle`); `TestSession` reads its `site_rooms`.
