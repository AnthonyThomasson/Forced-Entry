# Interface 21, building the squads

The build half of interface 21 (`interfaces/21-squads.md`), the AI team's. Its one composer is
`MatchBuilder.squads_over` (23), for matches and test worlds alike.

- **`Squads.build(world, members, site, human, claim_ttl := Squads.CLAIM_TTL_OF_NPCS) -> Squads.Built`**
  (`ai/team/squads.gd`), once, after arming has ranked the members:
  - gives the `human` its stack radio first (`PlayerStack`, 17, handed `site.doorways`). `human`'s character must be one of `members`, with its faction already set:
    left out, it gets a stack radio but joins no squad and never leads;
  - then, for each side of `SquadSides` with members (household, then invader), one `Squad` named `Squad_<faction>` under `world`:
    `Squad.setup(roster: SquadRoster, site.doorways)`, then each member joins it: an NPC's controller by `join(squad)` (7), the
    human's stack by `join(squad, own_claims)` (17);
  - `claim_ttl`: how long each squad keeps a member's entry claim; negative: the `tuning.radio.callout_ttl` of the side's first NPC
    (0 with none).
  - `Built`: `squads` (faction -> `Squad`) and `player_stack` (null with no human).
- **Inputs, facts only:** `SiteInfo` (`ai/site_info.gd`): `doorways` (the house's one `Doorways`, its openings and rooms, 23; empty
  when nothing is set), `entrance` (the front entrance's world point, ZERO with none). `SquadHuman` (`ai/team/squad_human.gd`): `character`, `leads`; null with no human.
- **`SquadSides`** (`ai/team/squad_sides.gd`), the one side-policy table, by faction (11):
  - `ambushes_attacks(faction)`: the household only (LD29; the roster's `ambush_attacks`);
  - `own_claims_rally(faction)`: the invaders only (D29; `PlayerStack.own_claims`);
  - `heads_for_entrance(faction)`: every side but the household (the controller's `enter_site`, 7).
- **`SquadRoster`** (`ai/team/squad_roster.gd`): `faction`; `members` in spawn order; `human` when the human leads, else null;
  `claim_ttl`; `ambush_attacks`.
