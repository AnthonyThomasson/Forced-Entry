21. **Main / Testing (through `MatchBuilder`) → AI team: the squads, their leaders and their orders** (`scenes/ai/team/squad.gd`; spec
    `docs/leadership.md`, rules LD / D; implementation `domain-ai` (`team.md`), the UI `domain-ui` (`command.md`))
    - **Build:** `MatchBuilder.build_squads` (23) makes one `Squad` per side after arming: `Squad.setup(roster: SquadRoster, openings,
      rooms)`. `SquadRoster` (`ai/team/squad_roster.gd`): `faction`; `members` in spawn order; `human` when the human leads, else null;
      `claim_ttl` (the side's `tuning.radio.callout_ttl`, `MatchBuilder.callout_ttl_of(members)`,
      7); `ambush_attacks` (below). Each member gets its squad through `MatchBuilder.bind_squad(member, squad, stack := null, own_claims :=
      false)`: the controller's `squad`, and the human's `PlayerStack.squad` through `stack` (17), `own_claims` true for the invaders only
      (D29). The squad reads members only through the Character API (`wardrobe.rank`, `health.is_dead`, `health.died`, `global_position`, the leader's
      `facing`; an NPC = a child in the group `npc_controllers` at `setup`) and lays stacks and spots on the nav map and physics space of
      its own viewport's `World2D` (`NavBuilder.snap`, 9). 
    - **Reads:**
      - `leader() -> Node` (LD3: the human when it leads, else the highest `wardrobe.rank`), `members() -> Array`, `alive(member) -> bool`.
      - `view() -> Dictionary` is what observers draw: `{ leader, members: [{ node, order, step, held, follow_spot }], stacks, trail, leash
        }`. `order` is a `SquadOrder` or null (`released()` once a go released it); `step` its latest `order_step` (`done` with null
        once done; `refused` stays); `held` is true while its order is a stack waiting for the leader's go (LD13, the one rule the UI
        reads; released by the squad's `go` or read off the claims by `DoorStack.released(order_id, into, since)`, D13 / D14 / D38).
        `stacks` is every stack the side forms, read off its entry claims through the squad's own `ClaimLedger` (unlimited range) and laid
        by each doorway's `DoorStack.layout`: `[{ opening, into, door, slots: [{ n, point, holder, held, there, mine, side, row }] }]`
        (LD18; `holder` an instance id, 0 free; `row` 1 against the wall, 2 a step out), from a stack's first claim until everyone is
        through. `trail` is the leader's trail (points, oldest first), `leash` px (LD28).
    - **Following** (LD19 to LD23): `follows(member) -> bool` (alive, a leader exists, not the leader, an NPC), `follow_spot(member) ->
      Vector2` (`Vector2.INF` when it does not follow: on the leader's trail while it moves, a ring slot once the leader stood
      `SquadFollowConfig.still_time`). `SquadFollowConfig` (`ai/team/squad_follow_config.gd`, static holder, all squads; the follow
      distances, `leash`, `leash_break`). The squad lays spots through its `SquadFollow` (`squad_follow.gd`); the controller's
      `npc_reflexes.gd` reads `follows` / `leader()` / the leash, the `follow` primitive `follow_spot`.
    - **The order, `SquadOrder`** (`scenes/ai/perception/squad_order.gd`, preloaded): made only by the squad, no public property or
      setter, `to()` read-only. Reads `id()`, `kind()`, `leader()` (untyped: may be freed), `faction()`, `to()`, `frame()`, `pos()`,
      `room()`, `beyond()`, `opening()`, `into()`, `stack_at()`, `mode()`, `wait_go()`, `go()`, `go_mode()`, `split()`, `bang()`,
      `is_join()` (claims, leaf params: `StackClaim.is_join`); unset "", false, -1, `Vector2.INF`, null. `released(mode := "")` -> the holder's new order once the go came. The UI
      reads it duck-typed. Codec `squad_order_codec.gd`: `encode(fields)` (the read-only `&"order"` data, 10; derives a stack's
      `split`, `bang`), `decode(data) -> SquadOrder` (null for {}).
    - **`Squad.issue(request) -> SquadOrder`:** a leader's request `{ kind, to: [characters], pos?, room?, bang?, mode?, wait_go? }` (no
      `to` = every living member but the leader; `mode` one of `Squad.MODES` `quiet` / `stun` / `frag`; `Squad.JOIN` is posted only by the
      squad's rally, `order.is_join()` tells it) resolved into the AI's order and posted as `&"order"` (10). Returns the order,
      or null.
      - `defend_room`: a room key, or the room under `pos`.
      - `stack`: the doorway nearest `pos`; `into` the room across the wall plane from `pos`; `stack_at` = `pos` or `split`; `mode` from
        the request, else `bang` true = stun.
      - `ambush`: the same doorway; `room` the one on `pos`'s side; or named by `{ kind: "ambush", to, opening, room }` (`{}` for an
        unknown id or a room the doorway does not join).
      - `{ kind: "go", pos, mode? }` posts a `go` to every living member holding an unreleased held stack at the doorway nearest `pos`,
        whatever its `to` (D13; null when none waits), with `mode` when one of `Squad.MODES` (a held rally's mode, D38). When a leader who
        gave held stacks dies, the squad posts their `go` itself (`auto: true`, D12).
    - **`Squad.resolve(request) -> Dictionary`** (read-only): the same resolution without posting: `{ room, pos }` for `defend_room`, `{
      opening, pos, into, split, stack_at? }` for `stack`, `{ opening, pos }` for `go`, `{ opening, pos, room, beyond }` for `ambush`; {}
      when it names nothing. The one rule for which doorway a click means; the command menu uses it.
    - **Leader change:** on the leader's `health.died` the next in line leads within the frame and the squad posts `&"leader"` (10); orders stand,
      except that a dead human leader's `defend_room`, `ambush` and rally joins get one `cancel` (LD26, D38).
    - **The squad's own orders:** the rally (LD24, LD25: `join` stacks, never offered by the menu) and, with `SquadRoster.ambush_attacks`
      (defenders only, 23), the ambush rule (LD29; `SquadAmbushConfig.reorder_gap`, `SquadAmbushConfig.min_recipients`). `domain-ai` (`team-squad.md`).
    - **UI (14, 17 shape; no AI reference, only the Character API and `view()` / `resolve()`).** With the setup window's "Lead the team" on
      (`current_config()["lead"]`, saved by `Settings.set_setup`; played matches only; read into the spec's `human.lead` by
      `MatchBuilder.spec_from_setup`) the builder hands the human to `Squad.setup` (ranked lead by `MatchBuilder.style`) and Main's
      `_build_command_menu` builds under `World` the `CommandMenu` (`ui/command/command_menu.gd`, `CanvasLayer`): `setup({ rooms,
      teammates, view, resolve, leader, right_clear })` (`rooms` = `WorldGen.get_rooms`; `view` / `resolve` the squad's callables; it opens
      only while the view names `leader` the leader; `right_clear` = the overlay bar's `RESERVED_WIDTH`, else 0), `open_at(world)`,
      `close()`, `is_open()`, `items() -> Array` (`[{ label, disabled, why }]`; LD11 / LD16), a "Hold for my go" checkbox (D19; widgets in
      `command_panel.gd`). Signals `order_requested(request)` (`{ kind: "stack", to, pos, bang, mode, wait_go }`, `{ kind: "go", pos, mode?
      }`, `{ kind: "ambush", to, pos }`, `{ kind: "defend_room", to, room }`, `{ kind: "cancel", to }`; Main connects it to `Squad.issue`)
      and `selection_changed(nodes)`. `Keybinds.COMMAND` (right mouse) is read by the menu alone. `OrderMarkers`
      (`ui/command/order_markers.gd`, an overlay, 11): `watch(view)`, `set_selection(nodes)` (Main connects the menu's `selection_changed`), `drawn() ->
      Array` (test read): `[{ kind, point, node, from?, label?, refused? }]`, `kind` `order` / `selected`.
    - **Squad-leaders overlay** (`ui/overlays/leader_overlay.gd`, LD12, an overlay, 11): `MatchBuilder.squads_over` (23) builds a hidden
      `LeaderOverlay` over the squads, the handle's `leader_overlay`: `watch(views)` (every squad's `view()` callable), `show_leaders` (the
      global `OverlayRegistry.LEADERS` row, off by default, set through `MatchBuilder.set_overlay`), `drawn() -> Array` (test read; `{
      kind, ... }` of `crown`, `leash` (`radius`), `spot`, `line` (`from`, `to`) and `trail` (`points`), LD28).
