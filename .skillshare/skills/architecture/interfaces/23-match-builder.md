23. **Main / Testing → MatchBuilder: building a match** (`scenes/match_builder.gd`, `class_name MatchBuilder`, a `RefCounted` of statics; part of
    the composition root with `MatchHandle` (`match_handle.gd`), `MatchHuman` (`match_human.gd`) and its placement helper
    `match_spawner.gd`, which only it uses; flow and placement: `domain-main`).
    Main's matches and Testing worlds (13) build through it; no domain knows it.
    - **The match spec**, a plain dict: `MatchBuilder.spec(overrides := {}) -> Dictionary` lays `overrides` over the defaults. `seed` (the
      house's; also pins placement, guns and styles; 0), `plan` (floorplan key, "" = by the seed), `entrance` (where the front entrance
      lands), `house` (a house, layout or arena already built, staged instead of a generated one; null), `defenders` / `invaders` (`{ count,
      loadout, at }`: 1 each, the side's loadout, optional explicit start points, one NPC each; a side given keeps the defaults of what it
      does not name), `human` (`{ node, side, lead, at }`: the human's character, `&"defender"` / `&"invader"`, whether it leads its side's
      squad, an optional start; `{}` none), `civilians` (`CIVILIANS_BY_WORLD`, -1: 100 in a district, else none; a count: that many), `wait_nav` (true), `spawn_clearance` (20), `invader_margin` (80), `front_step` (px out of the front door, along its way out, an invading human with no `at` starts; 0: where it stands; a human defender ignores it. Main: `run.entrance_distance`), `overlays` (`{ show_<x>:
      bool }` by `OverlayRegistry` flag; a flag not named starts off). Side loadouts: `INVADER_LOADOUT` (a stun, a frag, helmet, shirt, plate
      carrier with steel III plates, tactical pants, boots; the gun is the `LoadoutConfig` default) and `DEFENDER_LOADOUT` (`{}`). Factions: `DEFENDER_FACTION` (`household`), `INVADER_FACTION` (`invader`), `CIVILIAN_FACTION` (AI's `AgentHostility.CIVILIAN_FACTION`: no side, never hostile).
    - **The handle**, a typed `MatchHandle` (read by field, never by string key), 15 fields: `world`; `house` (where the match is
      fought) with its `rooms` and `openings`; `district` (null for a lone house); `site_rooms` (the site's every room); `nav_debug`;
      `twins` (29); `combatants` (spawn order, the human last); `civilians` (never in `combatants`, armed or squads); `squads` (faction
      -> `Squad`); `player_stack` (17, or null); `leader_overlay`; `view` (the human's `PlayerView`, 25: null with no human or with
      `VisionConfig.enabled` off); `human` (null with none). Also `squad_of(faction)`. It holds no overlay scope.
      `MatchHuman` (`node`, `side`, `lead`, `at`) is the spec's `human` through the one parser, `_human_of`; callers read
      `handle.human`, never the spec's.
    - **Building:** `build(match_spec, world: Node2D) -> MatchHandle` is a coroutine: `stage`, then `populate`; null when the match was torn
      down during the wait.
      - `stage(match_spec, world) -> MatchHandle` (coroutine) is the world stage: the spec's `house` moved under `world`, or a district
        generated from its `seed`, `plan` and `entrance` (1); `NavBuilder.build` over the district root with every tower's rooms and
        `WorldGen.district_bounds` (house: its own), the `nav_debug.gd` overlay, the `nav_updater.gd` re-baker (9; ticks after the wait);
        it lights nothing (20); `world` is registered with `WorldRng` first (11). With `wait_nav`: two physics frames, then until
        `NavBuilder.ready` holds on the planning map and its steering map (at most `NAV_SYNC_MS`, else `push_error`). Builds the twin
        space (29); makes the handle, its world fields (`world` to `twins` above) set; null if `world` is freed in the wait.
      - `populate(handle, match_spec) -> MatchHandle` fills and returns the staged handle (null for a match torn down): defenders and
        the invader team placed through `match_spawner.gd` from one RNG seeded with `seed` (or at the sides' `at`); the human joined to
        its side (faction, start, reparented just above the district or lone house); civilians on sidewalks outside, none where the
        controller's `shut_in` says; the combatants armed, styled and ranked (`arm`); `squads_over`; every overlay but the holes (the
        stage's) started through `set_overlay` (scope `all`) by the spec's `overlays`; the human watched (`PlayerView.watch`, 25).
    - **Entering, once:** `enter(handle, character, at)` places `character` at world point `at`, binds it (`bind_npc`), then adds it
      under `handle.world`, in that order. Its `entry_point` is the front entrance for an invader (ZERO in a house with none), ZERO
      for a defender. The spawner and the Testing world's actor spawn both use it.
    - **The bind rule:** `bind_npc(npc, rooms, openings, entry_point := Vector2.ZERO)` hands the NPC's controller (group
      `npc_controllers`, 7) its `rooms`, `openings` and, when given, `entry_point`, **before the NPC joins the tree**.
      `bind_civilians(civilians, site, walk_seed)` (`site`: district root or lone house) hands each civilian's
      `walk_on(ground, seed)` its walking ground (`domain-ai` (`civilian.md`)).
      `bind_squad(npc, squad, stack := null, own_claims := false)` (21), `bind_player(player, rooms, openings) -> Node` (17)
      and `callout_ttl_of(members) -> float` (21) are the squad's and the human's.
    - **Arming and squads:**
      - `arm(characters, match_spec)`: each by its faction's side loadout through `LoadoutConfig.apply` (6), the guns drawn from `seed` XOR
        `LOADOUT_SEED_SALT`.
      - `style(characters, match_spec) -> Array`: one `apply` style per character, from `seed` XOR `STYLE_SEED_SALT` (`docs/outfits.md`;
        ranks: `domain-main`). Read off `CharacterStyleConfig.styles`, `styles_of(faction)`.
      - `build_squads(world, squads_spec: SquadsSpec, stack := null) -> Dictionary`. `SquadsSpec` (`scenes/squads_spec.gd`): `members` (the
        combatants), `openings`, `rooms`, `human` (a `MatchHuman`; null: none), `claim_ttl` := `CLAIM_TTL_OF_NPCS` (any negative value =
        `callout_ttl_of` the side). One `Squad` per faction (21); the roster's `ambush_attacks` is set for the defenders' side only (LD29).
      - `squads_over(handle, squads_spec, leaders := false)`: the human gets its stack radio (`bind_player`), then `build_squads` and
        the squad-leaders overlay (shown when `leaders`), both under `handle.world`; fills `handle.squads`, `player_stack`,
        `leader_overlay`; returns nothing.
    - **Overlay routing, once:** `set_overlay(handle, flag, on, scope, extra := [])`: `NAV_HOLES` to `nav_debug.show_holes`, `LEADERS`
      to `leader_overlay.show_leaders`, any other non-global flag to the handle's `combatants` plus the caller's `extra` NPCs. `PERF`
      is the caller's own (22). `set_overlay_scope(handle, flags, scope, extra := [])` applies `flags` at once to the same NPCs. Both go
      through the one gate, `apply_overlays(npcs: Array, flags, scope)` (Testing also calls it per spawned actor): `OverlayRegistry.apply`
      as given for an NPC `OverlayRegistry.in_scope` of `scope` (`all`, `defenders` or `invaders`), all-off for the rest, nothing for a
      character with no AI controller (the human). The caller keeps the scope. Both accept a null handle: only `extra`.
    - **Setup specs** (Main's): `spec_from_setup(config, base := {}) -> Dictionary` reads the setup window's config (22) into a spec
      over `base` (its `seed`, each side's `count` and loadout keys, the human on its `side` with `lead` in a played match, none in Watch or
      Endless); `random_spec(rng, base, most) -> Dictionary` draws an endless run's next one (seed 0, each count in 1..its most, a random
      gun and outfit per side keeping the grenade counts).
    - **Main's one way in:** `Main.start_match(spec) -> MatchHandle` builds `spec` under a fresh `World` node (`MatchBuilder.build`, the
      spec's `overlays` replaced by Main's flags) and wires the HUDs on the handle (17, 18, 21, 22); null as `build`.
    - **Testing (13):** `TestWorld` holds the one handle it stages (`match_handle`); `TestSession` reads its `site_rooms`.
