# Interface 7, the AI controller

The AI controller's surface, part of interface 7 (`interfaces/07-character-and-controller.md`).

**The AI controller** (`ai/goal_controller.gd`, orchestrating `domain-ai`'s sub-domains):
- Its node in `ai/npc.tscn` authors the group `npc_controllers` (held before it joins the tree). HUDs find it
  as the NPC's child in that group (`hud_probe.gd`; a player's is never one).
- The other sanctioned one is a civilian's (`CivilianController`, `ai/civilian/`, `docs/civilians.md`): brainless, outside
  that group, handed its walk and its crowd's `CivilianHideSpots` by `walk_on` (23).
- `NpcScenes` (`ai/npc_scenes.gd`: `DEFENDER`, `INVADER`, `CIVILIAN`) are the scenes a composer places.
- Every NPC is one goal-driven agent: `ai/npc_defender.tscn` and `ai/npc_invader.tscn` inherit
  `ai/npc.tscn` (from the controller-less `character/character_base.tscn`) and differ only in scene data: `goal`
  and the tunables of its `tuning` (`NpcTuning`, `ai/tuning/`: the `Tuning` child, a node per topic, `tuning.<topic>.<name>`; a
  preset overrides them). A composer or test sets one by path (`set_indexed("tuning:entry:enabled", …)`)
  before it joins the tree.
- A composer brings an NPC in by `enter_site(site: SiteInfo)` (`doorways`, `entrance`: `squads-build.md`) before it
  joins the tree: the controller takes the house's `doorways` (`ai/perception/doorways.gd`, the one object everyone in
  the house shares; its `rooms` are their rooms) and, when its side heads for the entrance, `entry_point` (23). An NPC
  brought into no site holds an empty `Doorways`. `Squads.build` then has it `join(squad)` (21). A composer may set
  tunables by path (above) but writes none of the controller's own vars.
- Observers: `current_act()` (live decision path ids, e.g. `combat/t_12/flank/side_left`), `debug_status()` (as labels),
  `debug_state() -> Dictionary` (deep: the command server's `ai` dump), `debug_zones() -> Array` (the spectator inspector's pick points;
  `debug_focus` rings one on the tactics overlay, `Vector2.INF` clears it), `known_contacts_for_display()`, and the overlays' `debug_*`
  getters (`debug_entry_view()`, `debug_grenades()`).
- Each overlay is a child of the NPC with a `show_<x>` export named in the UI's `OverlayRegistry`; `MatchBuilder.set_overlay` and `set_overlay_scope`
  (Main, Testing; 23), the spectator inspector and Testing's actor spawn set those flags by that name, so an overlay's export
  is part of this surface, as are its words (`text_in_world`, `card_lines()`, `brain_labels`: 22).
