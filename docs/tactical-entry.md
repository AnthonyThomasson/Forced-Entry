# Tactical entry

How an invader gets through an opening into a building, alone or as a team, and the real-world tactics
that rule is modelled on. Behaviours E1 to E9, E11 to E22 are enforced; each has its tests
in `tests/ai/entry/` (`tools/run_tests.sh entry`; E16's in `tests/ai/stack/`), named under the behaviour, following the convention of
`docs/flanking-behavior.md`. They are tests on the Terrace house of
`tests/_ai/flank_maps.gd`, read through `tests/_ai/entry_probe.gd`; E20 to E22 also sweep every generated floorplan
(`tests/_ai/slots_probe.gd`), and the reach tests of E2 and E20 run ordered stacks across three floorplans (`tests/_ai/reach_probe.gd`).
E10 (the clear-time benchmark) is met and its test is green. E1 to E9 are scripted-Von tests. E10 to E16 are tests that run
the whole pipeline with recorded Von answers (`requires_von`: each test replays its recording, `--record-von` refreshes it), as are E18's and E19's: the world gives the AI the situation
and the test judges what the shipped AI does with it; E15 and E18 also have scripted tests of their mechanism. A rule the AI does not
follow yet is written the same way before it is built: the behaviour here, and a test that is red on purpose and tagged `gap`
(`tools/run_tests.sh gap` lists them; one is open: `stack_slot_reached_through_another`, below).

An *opening* is a doorway in a wall (`WorldGen.get_openings`: `pos`, `width`, `front`/`exit`, the rooms it
joins). Doorways are open archways to the entry: a door may stand in one (`docs/doors.md`) but the entry does not work it beyond
opening it fully as any walker does (DR14; the tactical use is #159), so forced breaching is not
modelled (see *Not modelled*). The AI's side lives in `scenes/ai/`: `perception/` (what it knows of the
opening, `sight.visible_points`), `decision/` (the ENTER tactic) and `behavior/` (the entry phases and their aim in `entry.gd`,
`search_coverage.gd` for clearing). See `domain-ai` (`perception.md`, `decision.md`, `entry.md` for the entry phases,
`behavior.md` and `coverage.md`).

## The real-world tactics being simulated

**The fatal funnel.** The doorway and the strip just inside it is where an entrant is most exposed: a
shooter inside sees only that narrow gap and everyone passing through it, silhouetted. The overriding rule is
never to stop in it. Time spent in the threshold is the cost of every technique below.

**The stack.** The team lines up in single file beside the opening, against the wall, out of the line of sight
through the door. Position fixes the job: the first two enter and take opposite corners, the third follows and
covers what the first two have not, and the last man faces back and holds the hallway behind (and carries any
breaching charge). Three can clear a room; a fourth adds flexibility; two should enter alone only when there is
no choice.

**Three ways to enter.**
- *Dynamic entry*: speed, surprise and violence of action. The point man goes through without stopping.
  Sources give 5 to 6 seconds to clear an average room as a training target. Fast, but every operator is
  committed the instant they cross.
- *Limited penetration, "slicing the pie"*: before anyone crosses, an operator sweeps the opening in
  small angle steps from the side, exposing only the weapon and one eye, so most of the room (75% or more in
  one account) is seen from outside, and what is visible is engaged from outside. Only then does the team
  enter, and only to clear the corners that could not be seen. Slower, farther from any threat, and more time
  to decide.
- *Deliberate*: stage, gather information, then choose one of the above.

**Buttonhook and cross.** Entering a room, the first operator turns round the door jamb to the near
corner and clears the large part of the room as they enter; the second crosses the doorway to the far corner.
Together they take the two *points of domination* with interlocking sectors of fire so each covers the other's
back. Once started, the move is committed. A team stacked on both sides of a door enters by the *criss-cross*: the
first man from each side crosses to the corner on the far side, one after the other, their paths crossing in the
doorway; who goes first and the order of the rest are this game's rules (E19).

**Hard and soft corners.** A *soft* corner can be seen from the entry point; a *hard* corner cannot. A box room
fed at its centre has two hard corners, one fed at a corner has one. Entry is planned around the hard corners
because they are where an unseen threat can be. A room too small for the team is called short: only two enter,
the rest hold security outside.

**Moving through a building.** Stop, look and listen before a hallway junction and slice it before exposing
yourself. Two officers move by bounding: one covers from behind cover while the other advances to the next
position, then covers in turn; about 5 to 10 feet apart, offset so fields of fire stay clear, and 8 to 12 inches
off walls (a wall hug gives false cover, invites ricochet and carries sound). Every doorway passed is searched or
secured first, so nothing is left behind the team.

**Alone.** The training sources agree on the same principles for a single officer: stand off the frame, show
as little as possible, clear what you can from outside before crossing, never linger in the funnel, and prefer to
wait for backup when the risk is high. None gives a public step-by-step solo procedure. The solo behaviour
below (E7) is this game's adaptation of the team principles, not doctrine.

## Behaviours

**E1. Approach off the line of sight.** Heading for an opening, an invader does not walk down the line
that looks straight through it. It goes to a staging point beside the opening, on the outside of the wall and
clear of the doorway's view into the room, and arrives along the wall side, not across the door (from a point past its slot, short of
the next slot a teammate claims: E2). Why: the
funnel is exposed to anyone inside; staging out of sight keeps surprise.
Tests: `entry_stages_beside_opening`, `entry_approach_off_door_axis`.

**E2. Stack beside the opening.** Several invaders heading for the same opening queue in single file on
the wall beside it, one slot each, ordered by arrival (the order of the claims on the radio: a member takes the lowest slot the claims it
has heard leave free; two claims made on the same frame settle by distance, the member nearer the slot taking it, so their walks do not
cross; the human's claim among them, settled the same way, since it radios the frame and spot it claimed on as any member does, E16), each clear of the one in front (`DoorwayConfig.stack_spacing`, 44 px: outside
the footprint a body on the next slot keeps clear around it, so no slot is a spot inside a teammate), none in the doorway's line of
sight. The file forms on one side of the door, unless a member would have to cross the doorway's view to get there (E19). A member
walks into its slot along the wall from a point past it (`APPROACH_LEAD`, 60 px), which stops a body's clearance (`WalkModel.PASS_CLEARANCE`,
32 px) short of the next slot along its side a teammate claims, re-planned as claims come in, so the walk into a slot never aims at a
teammate's body (`Entry.claim.approach_lead`). A member walks round the teammates already in the stack (the human among them), stops short of one on its own slot and takes a
free spot beside it, and gives way to one walking across the way its walk still goes (`domain-ai` (`behavior-locomotion.md`), Locomotion). When a body seals the only way to where a phase
walks and stays, the member re-plans within a few seconds rather than waiting on it: on to its next point the hold does not seal (the
point it was walking to is dropped, and with it each next one at the slot or whose plain way passes the body holding it, `entry.gd`
`approach.drop_sealed`; test `ai/entry/entry_held_walks_unsealed_waypoint`). With none left, and on a walk straight into the slot, it walks on into the slot unless the slot is sealed, by a body between the member
and its slot, not on it (one standing within `WalkModel.PASS_CLEARANCE` of the slot is Locomotion's body on the goal: the walk goes on and ends
at a free spot beside it, test `ai/movement/npc_dest_taken_stops_nearby`): its plain way passes that body and no way reaches it with the holder and every other body at rest the member sees, or saw within half a second,
standing in the way at body width, teammates of this stack still at `claim` (on their way) left out: no route on the plan map that ends at
the slot, or short of it by a last stretch walked straight and clear of those bodies, as a walk goes into a slot between two taken ones
(`approach.slot_sealed`, `AgentPerception.entry.slot_reach`). So a member walks round by another way (out by the hall and in) rather than give
its slot up. The bodies within `Doorways.BODY_CORRIDOR` (64 px) of the plain route to the slot are carved first (a body further off cannot be met by it: none near, and the plain map answers); when the way round that map leaves the corridor and passes a body not carved (within a carved body's margin and the agent's radius of it), that body is carved too and the way asked again, once (a bake only for a set not seen before). One avoid map stands for every set of bodies that stand within `EntryBodyMaps.TOLERANCE` (4 px) of the same bodies of a kept one (a body swaying, one seen twice, an ally asking about the same stack; the sets are the house's, kept on its `Doorways` until the match ends),
so a hold bakes a district-size map only when the bodies about its way really are another set. The map is asked for only in the last `EntryApproach.warm_lead` (`WARM_LEAD`, 0.6 s, longer by the frames the avoid bake's count is over 22 on a bigger district floor: `NavWorld.avoid_frames_over`, so the margin of 14 frames holds) before a reader of the verdict, not from the first frame of the hold (the bodies it carves move on, and each set asked for is a bake): the held walk's re-plan (`crowd.replan_in`), the end of the wait on a stack forming at `HELD_BY_FORMING_CAP` (`_end_forming_wait`), and a waypoint a hold sealed put back by a re-plan of the approach (`_redrop_sealed`). A verdict read on a map not baked yet (-1: the bodies moved more than the tolerance since it was asked for) is no seal, and pulls the walk's next re-plan in to `WARM_LEAD` s from then (`crowd.pull_replan`, instead of `REPLAN_EVERY` s), where it is asked for again, with the map landed (`NavBakeConfig.avoid_frames`, 22 frames, more on a bigger floor) unless its bake was held: when more bakes are asked than run at once (`NavBakeConfig.at_once`) the map's waits its turn and lands later, and one held over 14 frames (the lead's 36 less the 22; the wait has no bound) has not landed by its reader. A first bake then reads -1 (one more pulled re-plan, about 0.6 s); a map being re-baked after the planning bake changed answers from its old mesh, as a ready one. One still waiting that the hold has stopped asking for (the bodies moved, or the hold ended) is not baked (a re-bake dropped so leaves the old mesh answering until it is asked again). Tests: `slot_reach_shares_body_maps`, `slot_reach_carves_bodies_off_the_plain_route`, `entry_held_by_forming_cap_moved_body`, `held_bake_nobody_asks_for_is_dropped`, `entry_warm_lead_follows_the_avoid_count` (the lead over 200 seeds' floors, parking on and off), `entry_lead_reads_the_floor` (the verdict's reader and a re-plan pulled in take it on a big floor). A walk round the bodies that ends short of the slot and walks the rest straight, held there, keeps looking for a way round:
one that ends at the slot, or another last stretch clear of every body at rest it knows of (`Locomotion`, test
`ai/entry/entry_last_leg_sealed_goes_round`). One the stack itself keeps
from its slot takes the back of the stack (the slots go by arrival), and with no slot left gives the claim up (`abort`) and re-decides; a
walk held by a teammate of the same stack that is still on its way to its own slot (its claim at `claim`: walking there, or moving up) is
the stack forming, not the stack keeping the member out, and the member keeps its slot and waits for it, at most 3 s from when the hold
began (`EntryApproach.HELD_BY_FORMING_CAP`), after which, the walk still held, the whole rule above is weighed again; never for the human, whose claim stays at `claim` however long
it takes (tests `ai/entry/entry_held_by_forming_stack_keeps_slot`, `entry_held_by_forming_stack_cap`). A hold is timed by how long the
member has stood held: its walk aimed again while it stands (its slot's point moved by the claims), a free spot tried or a body read as
moving for a frame is the same hold going on, not a new one (`Locomotion`'s `crowd.HOLD_GAP`, `Locomotion.HOLD_MOVED`), so the cap and the re-plans come on
time (test `ai/entry/entry_held_cap_despite_reaim`);
a pie step is skipped; a corner, cover or rear spot is held from where it stands. Slots are claimed over the radio (the same claim pattern as a flank side), so two
invaders never take the same one. The walk to the slot keeps out of the room being entered and out of its doorway's view (E18), and is
given up (`abort`) only once it has taken its own walking time at walking pace plus `tuning.entry.approach_time` (20 s): the walk is measured, leg
by leg as it will be walked, when the approach is planned and again at each re-plan (`Entry.approach.walk_time`). In its slot a member stands
within `StackClaim.SLOT_REACH` (6 px) of it, and steps back in when it is pushed, or kept by a body, further off.
**The stack moves up.** A member standing in its slot looks every `MOVE_UP_EVERY` (0.25 s) for a lower slot of its own side (either row)
within `MOVE_UP_REACH` (66 px) whose holder is not there yet: its claim still at `claim`, the holder farther from that slot than this member
(its last radioed position), not the human, not moving up itself and the only one claiming it; the slot must lie on this member's side once
the two swap and be reached by a short plain walk (at most 1.5 x the straight line plus 32 px). It waits while the latecomer's way to the
slot it would take runs through the step: the latecomer may be within `MOVE_UP_REACH` + a step (`MOVE_UP_MARGIN`, 132 px in all) of that
slot, and its straight way from there passes the vacancy closer than a body's clearance (`WalkModel.PASS_CLEARANCE`), or the two meet
mid-swap, each a stride off the other's slot, and the stack jams. Where the latecomer may be is a worst-case bound: its newest known place,
seen or radioed, brought nearer by its age x its walking pace (`Entry.claim._latecomer_crosses`). It is the crossing that makes it wait, not
the distance alone: a latecomer coming up behind the mover on the same lane follows it in (tests `stack_move_up_waits_for_near_latecomer`,
`stack_move_up_lets_follower_in`). It steps straight into it and takes that
number; the latecomer takes the slot it freed. Both are radioed as claims (the one that moved up carries `move_up`, the slot it left, until
it radios `ready` in the new one, and holds the slot against the latecomer's claim). Never into the human's slot (the human never moves up itself either), never once a member has
begun the pie (its claims say `pie`), the bang or the crossing, and once per vacancy, so nobody moves back and forth (a later vacancy may move
it up again). Why: a stack is the formation every technique starts from; crowding the door
makes a target and blocks the point man. The slots go by arrival: a member already against the wall does not stand behind an empty slot
while its holder is still on the way, and the latecomer comes in at the back without walking past it.
Tests: `entry_stack_orders_slots`, `entry_stack_no_double_claim`, `entry_spots_clear_of_each_other`, `order_stack_hold_for_go` (the third
member claims after the second has set off: the second's walk is re-planned to come in short of the third's slot, `docs/leadership.md` LD13), `entry_team_no_bumping` (four invaders
placed as in a match, recorded Von: nobody walks into a teammate, standing or walking), `stack_move_up_keeps_slot_reachable` (a member moving up
leaves the latecomer a way into the slot it frees), `entry_held_walk_replans`, `stack_ai_goes_round_player_in_slot`
(a match built as `main.gd` builds one: the AI goes round the human standing in its slot); the reach tests `stack_reach_terrace_back_door`,
`stack_reach_terrace_hall_door`, `stack_reach_terrace_kitchen_six`, `stack_reach_garage_home_kitchen_door`, `stack_reach_garage_home_garage_exit`,
`stack_reach_garage_home_garage_six`, `stack_reach_bungalow_kitchen_door`, `stack_reach_bungalow_laundry_six` and `stack_reach_vestibule_tail`
(ordered stacks of 3 or 4, and of 6 at a short wall, at doorways of the Terrace house, the garage home, the bungalow and a hand-laid
vestibule, the rest of the AI on, scripted Von; members start in the stack's room near the door, far along the wall and on the wrong side of
it, in the room beyond, at the far end of the house and outside: each ends in the slot it claimed (6 px), never radios `abort`, its slot
rising only as the latecomer's half of a move-up (and each move-up a real one: the mover in its own slot, into a lower one of its side,
ending in it), within its route's walking time plus 8 s from its last detour (`docs/leadership.md` D4), never in the doorway's view nor
across the door's front close in when a way round exists, and never bumping a teammate).
A known gap: on the bungalow's seed 1 the furniture leaves slot 4 in a pocket whose only way in runs past slot 3's holder, and the member sent there never arrives
(`stack_slot_reached_through_another`, tagged `gap`, the same reach check; `stack_reach_bungalow_kitchen_door` runs on seed 8; issue #170).

**E3. Slice the pie.** The first in the stack walks a short arc outside the opening (`DoorwayConfig.pie_steps` points, 100 px from
the threshold, from 55° to 25° off the door's axis), turning its gaze through the doorway at each, before it crosses. What it sees from outside it engages from
outside, and it notes the share of the room seen and which corners are still hidden. Why: it is the cheapest way
to learn the room, and the farthest the entrant ever is from a threat. Built on the perception's `sight.visible_points` and the
search-coverage sweep.
It fires in every phase, the approach and the stack as much as the pie (`docs/gaze-and-fire.md` W2); a threat in sight holds the
entrant's eyes there, and a pie step the gaze cannot settle on because of it counts as settled; with a line of fire to the hostile the pie then holds and nobody crosses (E14), and without one the entry goes on.
A doorway with a standing door whose `gap()` is below its `width` and whose surface is not `transparent` (any opaque door not open all the way across the doorway: shut, or turned less than 60° from shut; a glass-panel door's panes pass sight, so it keeps its pie) has no view to slice: the point does not walk the arc, it stays in its slot until the stack is ready and then crosses (E4), the door opened on the way in by the walk that crosses it (`docs/doors.md` DR14); a split stack's other-side front man does not slice either and follows (each member decides the skip the first time it looks at the door and keeps it for the entry, so the door the point opens on its way in does not bring the pie back for the other side's front man, who has looked before the point can cross). A door at the edge counts as the geometry says: open to 59° it shuts the view, open to 61° it does not. A knocked-down door shuts nothing. A hostile in the gap of an ajar door is not seen from the stack (the slots stand off the doorway's view, and a leaf under 60° leaves no line through the gap to one), so it shows when the point sets off to cross; E14 then holds as at a bare doorway: nobody crosses while it stands in view, no pie is sliced, and the point fires on it from outside the wall. The stun's hold (E17) comes first. This is an interim rule until #159 gives the stack its side of the door, the opener's role, cracking and breaching. Where the pie is sliced, followers standing on its arc can hold its steps (#178, open); the perf guards' match runs with the doors off until then.
Tests: `entry_pie_sees_room_from_outside`, `entry_pie_engages_from_outside`, `entry_guard_fires_from_outside`; at a door: `entry_shut_door_skips_pie`, `entry_ajar_door_skips_pie`, `entry_glass_door_keeps_pie`, `entry_open_door_keeps_pie`, `entry_door_just_under_sixty_skips_pie` and `entry_door_just_over_sixty_keeps_pie` (59° and 61°), `entry_knocked_down_door_keeps_pie`, `entry_split_stack_shut_door_skips_pie` (two invaders on opposite sides of a shut door), `entry_ajar_door_hostile_in_gap` (a defender steps into an ajar door's gap while the invader waits in its stack).

**E4. Never stop in the funnel.** Once an invader commits to crossing, it keeps moving until it is
through the threshold and off the door axis. It does not stop to aim, reload or re-decide in the threshold unless
it is hit. A hit while crossing finishes the crossing, then fights from the first position inside. Why: the one
thing every source forbids.
Nor does it run, there or on the way to the door: running lowers the gun.
Tests: `entry_no_pause_in_threshold`, `entry_hit_in_threshold_clears_it`, `entry_never_runs`.

**E5. Take opposite corners, hard corner first.** Entering as a team, the point turns to the near
corner on its own side and the second crosses to the door-wall corner on the other side, the hard corner (a stack split across
the door criss-crosses instead: E19). They do not
take the same corner, and each turns its gaze across the room as it goes so the sectors interlock. Each walks all the way into its
corner: in a small room a corner a stride short stands in the doorway the next one crosses. A corner is a spot inside its room, on
the floor nearest the room's corner (past its furniture) that the doorway reaches, never one through the wall beside it on the street
or in the next room, nor one in a pocket of floor furniture walls off (whose only route runs round the outside), nor one on an open
door's leaf. A point that set off alone and was joined at its stack by the time it crosses (a shut door skips the
pie, E3, where the pie would have told it) enters as one of a team: it takes its own side's corner and the second the other one. Why: two
interlocking sectors cover the whole room and each other.
Tests: `entry_pair_take_opposite_corners`, `entry_pair_hard_corner_first`, `entry_shut_door_pair_takes_opposite_corners` (two
invaders at the kitchen's shut back door), `entry_front_door_corners_in_room` (a generated house's front door, seed 2, where the plain
snap of a corner filled with furniture lands on the street), `entry_front_door_corner_reachable` (seed 10, where furniture walls
the great room's south-east corner off from the doorway).

**E6. Ready barrier and "going in".** The point does not cross until every invader in range holds its
slot (or a ready timeout runs out), on either side of the door (the other side's front man of a split stack is ready once it has
sliced its half of the pie, E19), and it radios that it is going in. Followers pour in behind it: each
sets off the moment the member just ahead of it in the crossing order starts its own crossing, so the whole file moves at once at
walking pace, one behind the other through the doorway, never two shoulder to shoulder; each still takes its own corner or spot
(E5), by its place in the crossing order. Across the door (a split stack's criss-cross, E19) or behind the human (E16) a follower
waits until that member is through, so two never cross the doorway abreast nor does an AI walk into the human. A member killed is dropped from the barrier at once; one that never arrives is dropped by the ready timeout (or gives
its own approach up after its walk there plus `tuning.entry.approach_time`, E2). Why: a team that
trickles through the funnel is a series of solo entries; the radio is the team's only signal. The barrier is a
hold-until-ready, not a fixed delay. A stack its leader ordered to hold for the go holds past the barrier, no pie and no bang, until that
go (`docs/leadership.md` LD13), and so does a stack the human leader's own claim rallied, with no ready timeout, until the human steps in
or gives the menu's go (LD24, D38); a held member fights only on the stack's side of the doorway.
Tests: `entry_waits_for_stack`, `entry_ready_timeout`, `entry_going_in_callout`, `entry_team_flows_in`.

**E7. Solo entry.** An invader with no ally in radio range runs the same sequence without a barrier (it still
claims slot 1 on the radio, so an ally that turns up joins its stack): stage (E1), slice the pie from one side then the other (E3), and, if nothing is hostile in
view, one committed entry (E4) that goes directly to the hard corner (E5, alone) and clears the rest by sight.
It is slower than a team and takes more of the doorway's angle, but is never in the funnel longer than a team
member. Why: the same principles with nobody to cover it. An ally that comes into range mid-sequence is joined
at the next slot, not mid-crossing.
Tests: `entry_solo_pies_both_sides`, `entry_solo_commits_once`, `entry_ally_joins_stack`,
`entry_solo_even_wall_goes_in` (a door with the same wall either side: crossing to the second side must not
send it back to the start).

**E8. Clear, mark, cover, move on.** When the corners and the room's points are seen, the room is marked cleared
(the `cleared_room` memory; the room's `visited_room` entry comes from standing in it). Then the team holds the room it has taken, guns on what it
has not: each member covers a different one of the room's doorways on into a room nobody has cleared (doors to outside
and the one they came in by do not count), standing back inside the cleared room off that doorway's axis with its gun
through it. A member left over, when there are more of them than such doorways, holds the doorway they came in by as rear
security, facing back the way it came, each at a spot of its own just inside it (taking turns either side of the doorway); a room with no doorway on leaves only the last one in on the rear. The team holds
until one of them moves on (its next entry, or `tuning.entry.cover_time` without one), and then the rest go too. Alone, the
invader looks through each doorway on in turn before it moves on. Then they take the next opening or unsearched room. A
room whose door is past is never passed without being searched or secured first. Why: a cleared room that is not marked
is searched again; the doorways on are where the next threat comes from, and a doorway left unwatched is a hole in the
team's rear.
Tests: `entry_marks_room_cleared`, `entry_pair_covers_remaining_doors`, `entry_solo_covers_remaining_doors`,
`entry_cover_holds_until_team_moves`, `entry_rear_security`, `entry_spots_clear_of_each_other`.

**E9. No unguarded thresholds.** A walk that would cross into a room that is not cleared goes in by tactical
entry, whatever order sent the NPC there: a search or explore, an investigation lead, closing in on or flanking a
hostile, the way to an object or to a throw spot (`docs/grenades.md` G17), the front entrance. And at every such doorway on the way, not only the last: sent two
doors deep, it enters by each. Within `tuning.entry_guard.reach` (300 px of walking) of the doorway the walk is paused, the
entry runs (E1 to E8) and the walk then carries on from where the entry left the NPC. A room is cleared when an entry
into it ran to the end, when an ally radioed it clear, or when a search covered it by sight; walking through a room does
not clear it. Exempt: a retreat; an NPC under fire (one that began an entry gives it up and radios `abort`); and a
crossing already under way (E4). *(issue #51, R10.)* The under-fire exemption does not cover a walk into the room the shots came
from: shot at from a room it is outside of (the line back from the shot, `shot_from`, runs into it, counted from where it leaves the room the shot
landed in: that room is only where the NPC stood), whether it sees the shooter or not, the NPC
does not walk in through that doorway unguarded. It fights from outside (E14), GRENADE is offered (G17: at the hostile it sees there, or, unseen,
where the shots came from), LOCATE is not offered toward that room (GRENADE at the shots' origin, or RETREAT, instead; LOCATE stays for shots from the
open or from the room the NPC is in), and any walk in (a rush, an advance) stops at the doorway as an entry, a bang one when the stack carries a stun
(E17: the room is suspect); an entry into that room is not given up for the shots, and a decision made under fire leaves it running. The room
counts as suspect (`docs/grenades.md` G18: "shots at you came from there"). The exemption stays for shots from anywhere else. Why: the shooter is
a barricaded hostile, and walking through its doorway under its fire is the funnel at its worst. A decision made while the entry runs, such as a fight that began, replaces the walk
paused behind it and does not tear the entry down (the entrant fires at what it sees meanwhile, `docs/gaze-and-fire.md` W2). Why: E8's last sentence, "a room whose door is past is never passed
without being searched or secured first", and the plain walk through the funnel that skipping the entry is. *(Issue #51, R12.)* Whatever the room, LOCATE (the walk
to where the shots came from, also offered as the "where the shots came from" lead) and a RETREAT spot are not offered when their walk would end where
the NPC already stands (within a stride, 32 px of walking) or on a character it knows of: shots from beyond the walkable ground give no LOCATE (the
navmesh pulls the point back to the NPC), a cover spot off the navmesh is judged where its walk ends, and falling back to an ally is to a spot beside
it, behind it from the threat, not onto its body. A RETREAT takes the NPC out of sight of every threat when it stands in sight of one, else at least a
stride farther from them. Other leads need no such rule: they lie at fixed points, and reaching one spends it. Why: a move that ends the tick it
begins leaves the situation as it was, so the same order is offered and taken again, every other frame. Nor is adopting an order news: the
order it has just adopted, setting or clearing the hostile it fights, is not a change of hostile belief, so it starts no decision of its own.
Other hostile-belief changes (one spotted, lost or newly hostile, or the one it fights crossing the house's boundary) within
`tuning.decision.belief_redecide_interval` (0.5 s by default) coalesce into one pending decision at the window's end, with reason
"hostile belief changed". The first hostile known while no target is engaged still forces at once, as do losing engaged contact, a hit
or coming under fire, orders, grenade reactions and resolved tasks; any such forced reflex consumes the pending belief decision.
Tests: `ai/decision/belief_change_coalesces`, `ai/decision/reflexes_skip_belief_window` and
`ai/decision/adopt_target_no_redecide` (an order on a hostile in sight is adopted: no decision forced in the second after) (R12; scripted).

A combat decision gives full per-target analysis to at most `tuning.decision.max_analysed_targets` hostiles (two by default), also
capped by `max_options_per_level`. The engaged hostile always takes a slot without changing the nearest-first contact order; the other
slots go to the nearest others. Every known hostile remains in contacts, shared facts and the hostile bind, but those beyond the cap
receive only their cheap line facts, not fire, flank, advance, melee or grenade groups and no per-target sections. Test:
`ai/decision/analyses_engaged_and_nearest` (the farthest engaged hostile and the nearest other are analysed; the third stays known).
An NPC that is not engaged with any hostile analyses ONE, whatever the cap (the second slot is for the one it is fighting): the nearest in sight now, else the nearest by its last known spot, so a remembered hostile behind a wall does not take the slot from a farther one in view; the others are listed with their line only. Test: `ai/decision/analyses_one_when_not_engaged`.

Tests: `entry_guard_explore`, `entry_guard_search_room`, `entry_guard_advance`, `entry_guard_cleared_room_free`,
`entry_guard_under_fire_exempt` (shot at from behind, in the garden: straight through), `entry_guard_shot_from_room_ahead` (shot at from the
kitchen it is ordered to rush: fights from outside, in only by entry), `entry_guard_landing_room_not_the_shots` (shot at in the kitchen from the
living room, then in the hall: straight back into the kitchen; scripted), `entry_guard_retreat_exempt`, `ai/grenade/stun_entry_shot_from_room`
(R10, unseen shooter, recorded Von), `ai/combat/locate_not_into_shots_room` / `locate_toward_shots_from_open` (no LOCATE toward the shots' room, LOCATE
toward shots from the open; scripted), `entry_guard_bang_suspect_room` / `entry_guard_quiet_unsuspected_room` (a guard's entry into a suspect room
goes in with a bang, into an unsuspected one quietly; scripted), `ai/combat/retreat_never_where_it_stands` (falling back to an ally it stands
beside: a spot behind the ally, once), `ai/combat/locate_never_where_it_stands` (shot at from beyond the garden's walkable edge: no LOCATE onto
its own spot), `ai/combat/retreat_out_of_sight_goes_farther` (out of sight of the shots: no retreat nearer them) and
`ai/decision/adopt_target_no_redecide` (an order on a hostile in sight is adopted: no decision forced in the second after) (R12; scripted); with `entry_fallback_aborts` (an entry is given up when
Von cannot be reached) and `entry_decision_in_flight_during_cross` (a decision already in flight waits for the crossing).

**E10. Clear an average room within the benchmark.** From the point's `going_in` to the `clear` call a team takes 6 s
at most, the 5 to 6 second training target for an average room. Why: speed is the dynamic entry's protection; a team
that lingers in a half-cleared room is a team in the open.
Test: `entry_clear_within_benchmark` (a pair, the furnished kitchen; recorded Von, `requires_von`).

**E11. Reload at the stack, never in the funnel.** An entrant crosses with a topped-off gun: a magazine part spent is
swapped for a full one while it is stacked, the one lull before the crossing, and never in the threshold or the room
just taken. Why: doctrine starts an entry with a full magazine, and a reload in the fatal funnel is a stopped, unarmed
body in the one place it must not stop (E4). In the code, a stack member short of a full magazine with a spare to swap in
(`Combat.top_off`, a tactical reload) stands still and reloads from `stack`, before the point starts the pie or a follower
crosses, and again after the pie before the point crosses (a pie that fired); it waits for the reload to end. Not while a
hostile holds its eyes (it fires instead, E14), and not for more than `TOP_OFF_CAP` (8 s) in one entry. Nothing reloads in
`cross`. A gun that is already full costs no time.
Test: `entry_reloads_before_crossing` (7 of 12 rounds, above the band Von calls low, so only the entry has a reason to
reload; recorded Von, `requires_von`).

**E12. The last man covers the rear of the stack.** While the stack waits at the door, the last slot faces back the way
the team came and holds the approach; the point and the second face the door. Why: the stack's rear is its blind side
(the "The stack" paragraph above: the last man faces back and holds the hallway behind). In the code, the last slot of a
stack of three or more (`Entry.readiness._covers_rear`: the last of its side's file, with two or more crossing ahead of it) turns its gaze
along the wall away from the door, the line the team came by, from `stack` until the member ahead of it goes (E6); then
it turns to cross in its turn (a threat in sight still takes its eyes first, `docs/gaze-and-fire.md`). A stack of two has no
rear guard, and the last man in the room still takes the rear watch there (E8). A stack split across the door (E19) has a rear guard
per side: the last of each side's file that is not one of the two front men.
Test: `entry_stack_last_covers_rear` (three invaders in the garden, the point's pie slowed so the last man reaches his slot while it
still slices; judged from his `ready` to the `going_in` of the member ahead of him; recorded Von, `requires_von`).

**E13. Short room: two go in, the rest hold outside.** A room too small for the team is entered by two, who take its
corners; the later slots hold the stack side as security and never step into the doorway. The game's rule for "too
small": a room under 150 px on either side (three bodies), whose door wall cannot hold a third corner. Why: a third
body in a box room has no point of domination to take and blocks the two who do. In the code, the doorway's geometry
carries a `capacity` (`Doorways.geometry`: 2 for a room with a side under `DoorwayConfig.short_room`; else
every slot). A member with that many ahead of it in the crossing order (both sides of a split stack, E19) stays in `stack` (`Entry.readiness._holds_outside`,
`readiness._tick_security`), facing back along the line (E12), while the two ahead are still on the radio and after the room is
called clear, and radios `done` once a teammate that held the room has moved on (or `rear_security_time` after the call).
It does not stand in for the two: with nobody ahead and the room not called clear (they died or gave up) it takes the lead,
and it gives up after 30 s with the room never called clear.
Test: `entry_short_room_two_go_in` (the box room of `flank_maps.gd`; three invaders in its corridor, recorded Von,
`requires_von`).

**E14. Engage from outside; no crossing on a hostile in view.** A hostile seen through the door is fought from outside,
and nobody crosses while it stands in view, whatever tactic is chosen for the fight. Why: what is visible is engaged
from outside, a room that can be cleared without entering is not entered, and a known gun on the door is the funnel at
its worst (E3, E7's "if nothing is hostile in view"). In the code, `Behavior` tells the entry when a hostile is in view (the
threat holding the NPC's eyes is seen now, or was within `tuning.watch.lost_gaze`, 2 s, and there is a line of fire to it, within
range and with a clear line, so it can be engaged from outside: `Entry.state.hostile_in_view`; a hostile seen with no real 3D line of fire to it
(`AgentVision.fire_line_clear`: behind glass, or the like) gives nothing to engage from outside, and does not hold the entry). The pie then stops where it is (the point neither walks on to the next step nor crosses), a follower
does not cross after the member ahead, and the watch stage fires; the entry goes on, and crosses, once the hostile is out
of view. This holds whatever order brought the NPC to the door: the ENTER tactic, or a COMBAT advance or engage whose walk the
entry guard (E9) turns into an entry. Under fire from the room it is about to enter, it holds outside like any other time (E9);
under fire from anywhere else it still gives a detour up and walks straight in (E9's exemption). For `BANG_WINDOW` (3 s) after a stun or frag its own team threw went off in the
room, the hold does not apply (E17).
Tests: `entry_hostile_in_view_holds_outside` (a defender that cannot be killed, in view from the pie arc; recorded Von,
`requires_von`), `entry_guard_shot_from_room_ahead` (the same under its fire, scripted).

**E15. A doorway view a walk has to cross is secured first.** When the only way (E18) crosses the view of an open doorway into a
room not clear for passing, the NPC covers the doorway with its gun from beside the jamb before it is in the view, then crosses
the view in one go without stopping, and never goes in. Why: a door left open behind or beside the team is a threat on its
side (E8's last sentence), and a view crossed at a run is crossed once. In the code the entry guard looks for the doorway views a
walk goes **into** without entering the room behind them (`AgentDoorViews.passing_ahead`, `Behavior.entries._passing_gate`): the walk comes
from outside the view of a doorway (E18) into it within `tuning.entry_guard.reach`, however far out from the wall, inside the house or
out, at an exterior door too. The view of a doorway of a room the walk goes into (by any of the room's doors) is left to E9, whose entry clears that room and
covers its doorways (E8), and so is the room the NPC stands in. The NPC then secures it: an `entry` run in `secure` mode stacks beside the jamb on the side it comes from,
slices one side of the pie with its gun on the doorway (so it fires at what it sees, E3, and holds on a hostile in view, E14),
and walks on across the view, the doorway left alone for `tuning.entry_guard.secure_time` (30 s). It never crosses the doorway and says
nothing on the radio (no claim, no going in), and it is not started for a doorway a teammate is working. A walk to a doorway's own
stack (an ENTER order, `entries._guard_approach`) secures the doors it passes the same way; a member heading for a stack that others have
claimed does not (the team goes to its door as one, so the point is not left to go in alone). Exempt, as in E9: a retreat, an NPC
under fire, and the doorway it is entering itself. Left open: a team passing a door on the way to its own is not made to secure it.
Tests: `entry_secure_exterior_door_then_cross` (no way round the front door's view: it covers the door from the jamb, crosses
without stopping, never goes in; recorded Von), `entry_pass_far_out_secured` (the view crossed 300 px out from its wall; recorded Von),
`entry_corridor_doors_not_passed` (gunfire heard in the far room of the corridor spine draws the invader past two open
doors; recorded Von, `requires_von`), `entry_guard_secures_passed_doorway` (the same walk as a plain investigation, scripted Von: both
doors covered from beside the jamb, neither entered, nothing claimed on the radio), `entry_guard_enter_walk_secures_passed_doorway`
(an ENTER order for room C: each door secured once, then C stacked and entered) and
`entry_guard_enter_walk_with_team_keeps_together` (an ally has claimed C's stack: nothing secured on the way).

**E16. The human stacks up with the team.** A human invader near the doorway an AI team is stacking at is one of the
team. Its place is reserved over the radio as a full claim, an NPC's in every field (`scenes/ai/perception/stack/stack_claim.gd`): the frame
and spot it was claimed on, so two claims on one slot made on the same frame, one of them the human's, settle by distance as for any two
members (E2); `bang` true and no `stuns` or `frags`, so the human never holds a stack back from its bang nor turns it, and never throws the
stack's grenade (E17). Every reader lays it out the same way (`scenes/ai/perception/stack/door_stack.gd`), so the human's markers show the
stack the AI stands. Its slot is the first free one, on the side the team stacks on (on the side the human
stands on when its way to the team's side would cross the doorway's view: a split stack, E19), kept
for as long as the human stays near (`PlayerStack.reserve_range`, 300 px of walking, as the entry guard; dropped beyond 1.5 times
that) and the stack is still on: someone else holds a place in it (a claim at `claim`, `ready`, `bang` or `going_in`, so a stack whose
only other member is on its bang still holds the human's slot) or has just gone in (`in`); an AI that claims the doorway later takes a slot behind it. The human is never ordered: its radio step is read from
where it stands (`claim` away from the slot, `ready` in it, `going_in` in the doorway, `in` once through). The AI's own
rules then do the rest: the point waits for the human at the ready barrier (E6, up to `tuning.entry.ready_timeout`; a stack the human
leader's own claim rallied waits for its go instead, with no timeout, `docs/leadership.md` D38), a lone AI
with a human near is a team of two and slices only its own side (E7), and an AI behind the human crosses after the human's
`in` (the follow gap). A human who does not follow is not waited for for ever: once the AI ahead is through and the human
has not crossed within `PlayerStack.go_timeout` (6 s), its claim is withdrawn (`abort`), the marker goes and the AI behind goes
in. Once through, the human's `in` stays on the radio at least `PlayerStack.IN_HOLD_MIN` (1 s) and until nobody behind it is still
waiting, at most `PlayerStack.IN_HOLD_MAX` (8 s), then its claim ends (`done`); a member behind it at `bang` counts as waiting, as
at any other stacking step (`claim`, `ready`), so the human's `done` can wait up to `IN_HOLD_MAX` through that member's bang.
After the entry the AI's corner, clear and cover roles ignore the human. The floor shows it: every slot of the doorway
numbered in the order they were claimed, each where it stands (on both sides of the door when the stack is split), the human's own
highlighted, the AI's dimmer (`scenes/ui/hud/stack_markers.gd`; in a played match every stack of the human's side shows its rings,
`docs/leadership.md` LD18). No AI member moves up into the human's slot (E2), and a dead end with no room left holds none for it (E20). Only invaders enter, so only a
human invader is ever offered a slot. A human who leads a squad with members also claims of its own, stepping up to a doorway nobody stacks
at, and its squad brings the team in to it (`docs/leadership.md` LD24). Why: a stack is a formation the human can only join if it can see where it forms and the
team can count on it to be there; the number says how many go in ahead.
Tests: `stack_ai_goes_round_player_in_slot`, `stack_player_reserved_slot`, `stack_player_keeps_slot_late_ai_behind`, `stack_far_player_ignored`,
`stack_point_waits_for_player`, `stack_point_goes_when_player_ready`, `stack_follower_waits_for_player`,
`stack_player_idle_withdrawn`, `stack_player_leaving_withdraws`, `stack_defender_player_none`, `stack_player_slot_von` (recorded
Von; `tools/run_tests.sh stack`), `stack_player_kept_through_bang` (the human's slot kept through its one
AI teammate's bang, recorded Von), `stack_player_nobody_stacking_withdrawn` (withdrawn once its only teammate aborts),
`stack_player_dead_end_withdrawn` (E20, office_loft's bathroom), `stack_player_follows_team_side` (E19), `ui/stack_markers_draw`,
`general/stack_player_wiring`; beneath them the unit suites `ai/stack_claim_suite` (the claim's codec) and `ai/door_stack_suite` (same-frame
ties with the human, the human's slot never moved into).

**E17. A stun before the crossing (the bang entry, `docs/grenades.md` G18).** A stack that carries a stun grenade and has a reason to
think a hostile is in the room (gunfire or footsteps heard there, shot at from it, an ally's fight in it, a hostile seen going in, lost
by its doorway or heading in: G18's suspect room) goes in with a bang, whatever brought it to the doorway: STUN ENTRY, an ENTER (run, and named, as
the STUN ENTRY it is) or a walk the entry guard turned into an entry (E9); the
mode is the first claimer's and every claim on the radio repeats it (`bang`, with the stuns the member carries), so the stack goes in
all one way (one member giving the bang up makes it quiet for all: its claims say `bang_off`, and nothing turns that stack back).
**A late reason turns a quiet entry** *(issue #51, R11)*. While nobody has crossed (approach, stack, the pie) and the stack carries a stun, a
reason to suspect the room (one that comes up after the entry began, or one a member knows when it joins a quiet stack, or a stun that joins the
stack; read every `SUSPECT_EVERY` 0.25 s) turns the quiet entry into a bang: the member's
claims say bang, and a teammate whose claims said quiet follows as soon as it hears that (the whole stack goes in one way, as above); a
point slicing the pie goes back to its slot to hold for the bang. Then the thrower throws as below, with the same fallbacks. Not once anyone
is crossing (`going_in` or through): a member that turned waits for the rest to follow (it holds for the bang, no pie, until their claims say
so too) and gives the bang up if one goes in quietly first.
**A quiet stack listens first** *(issue #51, R17)*. A quiet entry whose stack carries a stun holds at the stack `tuning.entry.listen_time` (3 s, a
tunable of the NPC's) from the point getting to its slot before the point slices the pie, so a late reason (above) has time to arrive; a hostile
in view (E14) or coming under fire ends the hold early, and it is not taken up again in that entry. A stack without a stun, one that gave the bang
up or one already over a burst does not hold. Why: a team about to open a door listens at it first, and a reason heard then is a stun put in
rather than a room walked into.
**The thrower is committed to the bang** *(issue #51, R16)*. From its `bang` call until the stun leaves its hand (the walk out to its spot, the
stun taken in hand, the wind-up) the thrower starts and adopts no new decision, as a member crossing does (E4): a hostile seen on the walk out or in
the wind-up does not make it leave. It throws, then decides again from where it stands (a decision that came back meanwhile is taken again the
moment the stun is away). `BANG_BURST_CAP`, the stun lost, a walk to its spot with no way through and the thrower killed still end it. A member that
leaves the stack for a fight does not cancel the bang (its `abort` takes it off the stack), and in the `bang` phase any stun its own team threw that
goes off in the room counts as the bang (one thrown by GRENADE included): the members still at the door go in on it (R8, below). Why: a stun
half-thrown is the worst of both, a lowered gun with nothing gained, and the team in the stack is waiting on it.
**Go in on the burst** *(issue #51, R8)*. Not only the bang's own stun: once a stun or frag its own team threw (the NPC or an ally) goes off in the
room, an entry into it that nobody of it has crossed yet (approach, stack, the pie), or one that begins within `BANG_WINDOW` (3 s) of the burst (a
GRENADE thrown into the room, then the walk in), goes in on it: the point does not slice the pie (or stops slicing it) and crosses from where it
stands as soon as the stack is ready (E6), without waiting on a top-off (E11), the rest follow as in E6, and for `BANG_WINDOW` after the burst the
E14 hold on a hostile in view does not apply. A quiet entry that went in on a burst does not turn into a bang. Why: whoever is in the room is blind
and deaf, or down, for a moment, and that moment is the entry's.
**A frag, on an order** *(`docs/leadership.md` LD14)*. A stack its leader ordered in with a frag throws a frag in place of the stun, by the
same roles: the thrower is the second of the stack if it carries a frag, else the lowest slot that does (every claim carries `frags`); it aims only
where the burst leaves every claimed slot, its own included, out of the frag's danger zone (a clear line within 370 px, `docs/grenades.md` G16:
the wall beside the door is the stack's cover), and gives the frag up (quiet, `bang_off`) when nowhere does; it radios `frag_out` as the frag
leaves its hand; the stack holds its slots crouched and turned away until the burst (at most `FRAG_BURST_CAP`, 7 s, from the call), and the
point crosses on it with no pie. A member whose slot is out of the zone does not run from the frag (the slot is its cover); one whose slot it
reaches does (G16). Nothing else throws a frag at entry: an unordered stack, STUN ENTRY and the suspect-room bang throw a stun. Why: a team
that expects resistance preps the room with a frag, and keeps a wall between itself and the burst, since its fragments reach past the room.
Why: a stack hears the room as it lines up, and a team that hears someone behind the door it is about to open puts a stun in first. The stack forms as in E1 and E2 (split across the door when it must
be, E19: neither front man then slices the pie). Once it is ready, the **thrower**
(the second of the stack, by slot on either side, if it carries a stun, else the lowest slot that does; alone, itself) radios `bang`, steps out in front of the
door's edge, throws the stun to the room's far side through the doorway (in a room deeper than a stun reaches, as far in as it reaches) and comes back to its slot; every member holds its slot
turned away from the door (phase `bang`, nobody looks at a threat in the doorway) until the stun goes off. The point does not slice
the pie (E3): on the burst it crosses at once (E4), and the rest follow as in E6; for `BANG_WINDOW` (3 s) after it the E14 hold on a
hostile in view does not apply, as whoever is in the doorway is blind and deaf. With no stun left, no clear lob into the room (from
the thrower's hand, clear of the jamb), a thrower that is not ready within `BANG_CALL_CAP` (8 s) or a stun that does not go off within
`BANG_BURST_CAP` (5 s) of the call, the stack goes in quietly. Why: a stun grenade is how real teams take a room they think is
occupied, and the entrants go in the moment it goes off; the stack stays beside the wall, out of the burst's line, turned away from the
flash. Tests: `ai/grenade/stun_entry_suspect_room`, `quiet_entry_unsuspected_room`, `stun_entry_ally_radioed`, `stun_entry_hostile_lost_near_door`,
`stun_entry_footsteps_heard` (the steps heard after the stack's first decision: R11) (recorded Von) and, scripted, one fallback each:
`ai/grenade/bang_fallback_no_clear_lob`, `bang_fallback_stun_lost`, `bang_fallback_never_called`, `bang_fallback_never_goes_off`, the aim into a room deeper than a
stun reaches: `ai/grenade/bang_into_long_room` (scripted), and the late reason:
`ai/grenade/quiet_entry_turns_bang` (gunfire heard while the quiet stack lines up: a bang before anyone goes in), `quiet_entry_crossing_stays_quiet`
(the same as the point crosses: it stays quiet); the listen hold (scripted): `ai/grenade/quiet_entry_listens_at_stack` (about 3 s in the slot before
the pie; a lone entrant without a stun does not hold), `quiet_entry_listen_turns_bang` (steps heard during the hold: a bang before anyone goes in),
`quiet_entry_listen_ends_on_hit`, `quiet_entry_listen_ends_on_hostile_in_view`; the committed thrower: `ai/grenade/bang_kept_through_fight` (a householder
shows itself in the doorway at the call: the point leaves for the fight, the thrower throws the planned stun, then fights, and a member at the door
goes in on the burst; recorded Von); going in on the burst: `ai/grenade/burst_then_cross` (its own stun thrown by GRENADE at a householder
holding the kitchen's back doorway from inside, in its line of fire, then the walk in: no pie, across from its slot at once; recorded Von); a guard's entry: `ai/entry/entry_guard_bang_suspect_room` (a search
walk through the back door into a kitchen gunfire was heard in: a bang), `entry_guard_quiet_unsuspected_room` (the same walk, nothing heard: quiet), scripted;
the ordered frag (scripted): `ai/grenade/order_frag_entry` (at the burst no member has a clear line to it within the zone; in on the burst, no pie),
`order_frag_no_frag_goes_quiet`, `order_frag_held_then_go`.

**E18. Keep out of a doorway's view; a cleared room is safe to pass for a minute.** Any walk the entry guard covers (a search or
explore, an investigation, an advance or flank, the way to an object or to a throw spot, the approach to a stack) stays out of the **view** of every
open doorway into a room that is not clear for passing, inside the house or out. The view of a doorway is the area outside it that
someone inside the room sees through it: bounded by the rays from the room's two far corners through the opposite jambs, `DoorwayConfig.door_view_depth`
(450 px) long, and stopped at walls (a doorway between two rooms: cut at the edge of the room in front of it, so a view does not run on through
the next doorway into another room). When the plain route goes into such a view and a route that keeps out of all of them reaches the
destination no longer than `door_avoid_ratio` (2.0) x the plain route + `door_avoid_slack` (300 px), the NPC walks that one: round the
far side of the house, or round the end of a view in a hall. Otherwise it walks the plain route, and E15 secures each view it crosses.
A room is **clear for passing** for `tuning.entry_guard.pass_clear_time` (60 s) after it was cleared (E8, an ally's `cleared_room`, or a search
that covered it): a doorway into it is then walked past freely; after that its views are avoided or secured again. E9 and ENTER keep
a cleared room cleared (nobody clears it twice) for the memory's own span. The route bands Von reads in the options ("short / medium /
long route") are the length of the route the NPC will walk, the door-avoiding one when it would take it (the planner is not offered
a short route it would not walk). Exempt, as in E9: a retreat and an NPC under fire. The approach to a stack (E2) keeps out of its own
doorway's view too, cleared room or not, and out of the room it goes into (a walk that starts in a view leaves it by the way it goes); with no
way round every view within the cap it goes round those two at least, and an ordered member takes that way round however long it is
(`docs/leadership.md` D4). Why: a threshold crossed in the open is how a team is shot from a room it has not cleared
(E4, E9); the real answer is to give an open door a wide berth, and cover it only when the way leads past it. In the code
the house's `Doorways` lays out each view once per doorway for everyone in it (`door_view`, a ray fan at a standing eye's height in the twin space that a wall or a door stops and looks through furniture and
characters), and each NPC's `AgentDoorViews` (`agent_door_views.gd`) weighs the route (`walk_route`); the Navigation domain bakes the house's planning bake with those views as extra holes
(`NavBuilder.avoid_route`, baked on the worker thread, cached per set of views), and `Locomotion` walks that map (its third way, beside the
plain and steering ones; a body at rest in the way still takes the walk to the steering map or holds it, and E15 secures the views that
route crosses; once the route on the avoid map passes no body it knows of, the walk goes back to it). A decision waits the few frames the avoid map takes to bake (`views.routes_ready`; a forced one does not) so its route bands are the
walked ones.
Tunables (the NPC's `tuning.entry_guard`): `door_avoid_ratio`, `door_avoid_slack`, `pass_clear_time`; the view's depth
is the house's, `DoorwayConfig.door_view_depth`. The entry plan overlay
(`show_entry`) draws the views the NPC keeps out of.
Tests: `entry_route_round_door_view_outside` (a one-room house, gunfire on its far side: the invader goes round the north side, never in
the front door's view; recorded Von), `entry_route_round_door_view_inside` (a hall with a store room's view across it: it goes round the
far end; recorded Von), `entry_cleared_room_pass_expires` (scripted: the cleared room is passed freely, a minute later its door is avoided or
covered), `entry_route_band_as_walked` (scripted: the lead's route band is the medium walked one, not the short plain one);
`navigation/avoid_map_carves_the_views` (the map); `ai/movement/npc_doors_walk_round_body` / `npc_doors_walk_body_on_goal` (scripted: a teammate at
rest on the way round a view, or on its end: gone round or stood short of, never pressed against); `ai/grenade/grenade_throw_walk_secures_doorway` (scripted: every throw spot in reach is past a
study's doorway, whose view fills the corridor: the walk to the spot secures the doorway from beside its jamb, then the throw).

**E19. A split stack and the criss-cross.** A member that would have to cross the doorway's view to reach the side the team stacks on
stacks on its own side of the door instead, so a team that comes at a door from both sides stacks on both, and nobody walks through the
view before the entry. Each side has its own file of slots against the wall; the slots are still numbered across both sides in the order
they were claimed, and every claim carries its side. Each side's front man slices its own half of the pie (E3). Then they **criss-cross**: the
point (the first claimer) crosses to the door-wall corner on the far side, hard corner first, and after its `in` the other side's front man
crosses to the opposite corner, the one on the point's side; the rest follow with the sides taking turns, each after the `in` of the member
ahead of it (the crossing order: the point, the other side's front man, then the second of the point's side, the second of the other side,
and so on; a side that runs out leaves the rest to the other). The ready barrier (E6), the bang thrower (E17) and the short room's count (E13)
take both sides together, the other side's front man counting as ready once its half of the pie is sliced; E12's rear guard is per side;
the human is given a slot on the side it stands on when the way to the team's side would cross the view (E16). A stack whose members all
arrive from one side is one-sided and behaves as E1 to E17 say. Why: walking across the door to reach the stack is the funnel crossed
outside it (E15, E18); the criss-cross is how real teams enter from both sides of a door, each man covering the half of the room the other
cannot see, and the crossing paths keep each entrant's sector clear of the other's. In the code, `StackLayout.stack_side_from` takes the
team's side (`StackLayout.stack_side`, `scenes/ai/perception/stack/stack_layout.gd`: the point's, else the side whose wall holds more of the file against it (E21), else its own) unless `cuts_view` says the member's plain route there
starts outside the doorway's view (E18) and crosses the door's axis inside it (a walk that starts in the view, or goes round it, does not
split the stack); `StackLayout.place` is a member's place in its side's file (its slot less the claims ahead of it on the other side), and
`StackLayout.crossing_order` the order the stack crosses in. `entry.gd` reads both off the doorway's `DoorStack` (`AgentPerception.entry.stack`;
`readiness.members_before`, `readiness.slices_own_half`, `readiness.follow`, `sweep._corner_for`); `PlayerStack` asks its own `DoorStack` the same for the human.
Test: `entry_split_stack_criss_cross` (two invaders at the Terrace house's back door from its north and south; recorded Von, `requires_von`).

**E20. Every slot in the stack's room.** Every slot of a stack, both sides and every row, lies in the room on the stack side of the
doorway's wall (at an exterior door, outdoors: outside every room of the house and out from the wall): never across a wall, round a
corner or in another room. It is on the navmesh, reached from the stack side by a route that does not go through the doorway, and out of
every other doorway's fatal funnel (its width, `HouseRooms.FUNNEL_DEPTH` 40 px either side of its wall) and view (E18). The file is sought in a band
beside the door: from a body (`SLOT_BODY`, 14 px) past the jamb to the stack room's corner (outdoors `OUTDOOR_REACH`, 320 px), and 14 to
110 px out from the wall plane (`SLOT_OUT_MIN` / `SLOT_OUT_MAX`; within `ROW1_DEPTH`, 50 px, a slot is against the wall, past it a step
out); it is the most bodies that band holds `DoorwayConfig.stack_spacing` apart, against the wall first, nearest the door first. Where the rule
cannot be met, a chain of fallbacks, in this order:
- *The fewest-seen spots.* When every spot against the wall beside the door is in some other doorway's view, the stack takes the band's
  spots seen from the fewest other doorways that still hold it (never one in a funnel).
- *A short wall.* A wall that holds fewer than the stack (both sides and the second file counted, E21), or fewest-seen spots that do,
  takes as many as it holds; the members past that go on down the chain, numbered after them.
- *The open floor* of the same room: off the door's axis by a body and out of its funnel and every other doorway's, nearest the door's wall
  first; past a short wall also off the wall band and out of every other doorway's view, the most it holds. With no spot against the wall
  beside the door at all, the whole stack starts here.
- *The tail.* The members the room cannot hold hold in the room they came by, at its doorway into the small room (the small room's other
  doorway nearest this one): against that doorway's wall, taking turns either side of it, else the nearest spots within `TAIL_REACH`
  (140 px), off its axis and out of its funnel. They radio `ready`, hold there as rear security and never cross (as E13's members outside).
- *The dead-end cap.* A small room whose only doorway is the one being entered (and the outdoors past a short wall) has nowhere for a tail:
  it takes only as many slots as its wall and open floor hold at the normal spacing, never squeezed. A member past that gets no slot: it
  claims nothing, holds where it is, and an ordered one shows its order refused (`docs/leadership.md` LD9).
It is the same for every stack, ordered or not, the human's included (E16): one layout for each way in, laid once per house (its `Doorways`) and
shared by every NPC, squad and the human's stack in it. Why: a slot across a wall or in another room is not a place in this stack: the member there cannot see the point
nor follow it through, and one in another doorway's view or funnel stands in the open before a room nobody has cleared (E15, E18). A room
too small for the team leaves the rest waiting where they came from, covering the way behind, as a short room's members do outside (E13).
In the code `EntrySlots.lay` lays a way in (`kind` `wall`, `views`, `open_floor` or `dead_end`; `wall_n` the slots its wall holds, `seq`
the open floor and the tail past them, `tail_from`, `capped`), and the static `StackLayout.slots(g, count, side)` (`[{ n, point, side, row
}]`, `scenes/ai/perception/stack/stack_layout.gd`) is the one rule the entry, `PlayerStack`, `Squad.view()` and the tests read, with `side_for`,
`point`, `holds_slot` and `is_tail`;
`warm_geometry` lays one way in a physics frame for the house, in the frames after the nav bake.
Tests: `stack_slots_sweep` (geometry, no simulation: every doorway of the 11 generated floorplans, 3 fixed seeds each, furnished, and the
Terrace house, both sides, stacks of 1 to 6; every slot read through `StackLayout.slots` and judged by the test's own geometry: in the
stack-side room, on the navmesh, reached, out of every other doorway's view and funnel, off furniture, spacing kept, and each fallback by its
rule, with the test's own fewest-seen bar and its own exhaustive packing of the wall, the open floor and a dead end), `stack_dead_end_refused`
(four ordered into a hand-laid 100 x 100 closet with no wall beside its door, which holds fewer by the test's own packing: exactly as many as
it holds claim slots in it and reach them; the others claim nothing, stay put and show `refused` while still holding the order), `stack_reach_vestibule_tail` (no wall beside a vestibule's door: two slots
in it, the tail of two in the lobby at its doorway), and the reach tests of E2.

**E21. A side that runs out of wall.** A side's file ends where its wall does: the stack room's corner, another doorway's funnel, or furniture
that runs to the wall's end (E22). The members past it stack on the other side of the door (a split stack, E19, numbered across both sides)
while that side's wall has room; when neither side has, a second file a step out from the wall behind the first, in the same room (its own
side first, then the other's). An ordered stack starts on the side its order names (`docs/leadership.md` D3), then the same rule. Why: real
teams split across a door whose wall is short, and enter by the criss-cross; a second row against the first is the last resort, since it stands
nearer the door's front. In the code `StackLayout.side_for(g, team, slot, preferred)` (a member's side, wanting `preferred`, among the claims)
and `StackLayout.point`.
Tests: `stack_slots_sweep` (the other side before a second file, against the wall or a step out, the point on the order's side), and the
six-member reach tests `stack_reach_terrace_kitchen_six`, `stack_reach_garage_home_garage_six` and `stack_reach_bungalow_laundry_six`.

**E22. A slot on solid furniture.** Solid furniture is carved out of the navmesh, so a spot on a piece is no spot: the file skips past the
piece along the wall, at the same spacing and in the same room; a piece that runs to the wall's end is the wall's end (E21). Why: a body
cannot stand in a cabinet, and a slot it cannot reach sends its member to the back. Test: `stack_slots_sweep` (furnished: no slot on a piece,
the spacing kept past it).

A stack a leader orders (its side, its mode, its wait for every member it names, its guarded way across the house, for a defender too) is
`docs/leadership.md` LD9: E1 to E22 hold for it but where LD9 says otherwise, and a stack nobody was ordered to is as written here. So
are a stack held for its leader's go (LD13), one the human leader's own claim rallied, held for its go (LD24, D38: the go names its mode,
which wins over E17's pick as an order's does), and one ordered in with a frag (LD14, E17).

A shut door in the way of the cross is opened by the point man as any walker opens one in its way (`docs/doors.md` DR14), pending the
tactical door use of #159. Test: `ai/movement/door_in_the_way` (an invader entry whose door is shut).

## The other side of the door

A defender reacting to a stack at its door is modelled in one piece, on its leader's order only: the **ambush** (`docs/leadership.md`
LD15). Ordered to ambush a doorway, a member waits in the room on its side at a post off the doorway's axis, back from its wall and out of
the fatal funnel, with a sight line to the threshold and hidden from every slot and pie step of an entry by that doorway (E2's and E3's
geometry, before it is snapped onto the navmesh: `Doorways.geometry`'s `lookouts`), crouched, its gun on the threshold, and fires the
moment a line opens. So the pie (E3) sees nothing of it, and the first entrant into the funnel (E4) meets its fire. Its order ends at first
contact, and it fights on its own. A stack's rules do not change for it. Tests: `ai/combat/ambush_door_post`, `ai/combat/ambush_ends_on_shot_at`,
`ai/combat/ambush_vs_stack` (recorded Von: a real invader stack against it).

## Situations

The two common room shapes, `#` wall, `D` opening, `S` stack slots outside (1 is the point), `p` the pie
arc, `H` hard corner, `c` soft corner.

```
 Centre-fed room                             Corner-fed room

   c ############## c                          c ############## c
   #                #                          #                #
   #                #                          #                #
   # H            H #                          # H            H #
   #######   D   #####                         ###  D  ###########
              S1 S2 S3                                S1 S2 S3
            p                                       p
```

The two maps of E13 and E15 (`#` wall, `D` opening): the box room (E13), 140 px square off a corridor, and the
corridor spine (E15), three rooms off one hallway.

```
        ########                          ##########################
        # BOX  #                          # A      # B      # C    #
   ######  D  ####################        ####  D  ####  D  ####  D #
   D   CORRIDOR                  #        D   CORRIDOR              #
   ###############################        ###########################
```

Hard and soft are judged as the definition above says, by sight from just outside the threshold: the far
corners are seen through the door and the two on the door's own wall are not, so both shapes have two hard
corners (the sources count one for a corner-fed room, whose short-side corner is a step from the jamb). The
stack forms on the side the point stacks on: for the point, the side of the door whose wall holds more of the file against it (an even
wall: the side it comes from), single file, slot 1 nearest the door; a member whose way there crosses the door's view stacks on
its own side (E19), and one past the end of its side's wall on the other side, then in a second file (E21). The pie arc runs from beside
the stack toward the door's axis, clear of the slots.

## How the rules are enforced

- **What the AI knows.** The match builder builds one `Doorways` (`ai/perception/doorways.gd`) on the house's openings
  (`WorldGen.get_openings`) and rooms and hands every NPC that one object (through the controller's `enter_site`, before it
  joins the tree; Main's match and the test world alike; the squads and the human's stack hold it too). It turns each opening,
  entered into one of the rooms it joins, into geometry: the door's outward normal and the axis along its
  wall (taken from the room edge it lies on; the data has none), the stack slots (E20 to E22), the pie arc, and the four corners of the
  room behind tagged hard or soft by a sight ray from a standing eye, whatever the asker's posture or sight. Laid once
  per way in for the house and shared by everyone in it, since walls do not move; laid one a physics frame in the frames after the nav bake (`warm_geometry`), so no decision waits on it.
- **What Von decides.** Whether to enter, and by which doorway. (With a stun grenade in the stack SEARCH offers **STUN ENTRY** beside
  ENTER: the same doorways, a bang before the crossing, E17.) SEARCH offers a child **ENTER**
  (`decision_tree.gd`) beside its rooms and unexplored areas; its options are the `entries` group
  (`snapshot_options.gd`): the doorways out of the NPC's area into a room it has not seen or not searched
  lately, nearest first ("the doorway into the kitchen — unsearched — short route"). A room a doorway leads
  into is not also offered as a plain walk in. The wording was checked with `tools/von_probe.py`
  (`tools/von_scenarios/search_enter_*.json`, `enter_*.json`). Only invaders enter this way
  (`tuning.entry.enabled`, on in `npc_invader.tscn`; test switch `ai.entry`).
- **The choreography.** The ENTER leaf runs the `entry` primitive, a phase machine in the behaviour
  sub-domain (`behavior/entry.gd`): approach (E1), stack (E2), bang (E17, a bang entry only), pie (E3), cross (E4, E5), corner, clear
  (E8), cover (E8), rear (E8). It does not ask Von again on the cadence until the entry is over, so it runs with the server down (a forced decision
  still replaces it, or aborts it when Von is down).
  While crossing, the controller holds every decision (`Behavior.committed()`); a hit or a hostile seen
  in the doorway is acted on once the NPC is through. So it does while the bang's thrower is between its call and the stun leaving its
  hand (`Entry.throwing()`, E17), and a decision that came back meanwhile is taken again once the stun is away (`EntryRun.held`). The room is cleared by sight with
  `search_coverage.gd`. Posture and running stay code-owned: it stands throughout (but for a frag stack's slot hold, crouched: E17) and never runs, not even
  under fire, because a running character cannot shoot (test `entry_never_runs`).
- **The guard (E9).** `Behavior.entries.guard` (`behavior_entries.gd`) runs after the running primitive has steered and reads the
  walk the nav agent was just given (`Locomotion.path_ahead()`), not the order's destination, so it sees every walk: a
  move, an engage or its repositions, the way to an object, a throw's walk to its throw spot (which starts afresh from the walk when the
  entry hands it back, `EntryRun`). Perception's `AgentDoorViews.threshold_ahead` finds the first
  doorway on it that leads into a room that is not cleared (`cleared_room` memory, written when an entry finishes, when an
  ally radios `cleared_room`, and when a search covers its room). `EntryRun` (`entry_run.gd`) then pauses the order, runs an `entry`
  primitive for that doorway (the same one ENTER runs) and puts the order back when it ends. Exempt are the nodes that
  carry `entry_guard: false` (RETREAT) and an NPC under fire, but for a doorway into the room the shots came from
  (`Behavior.fight.into_the_shots`, over `AgentPerception.hearing.shots_from_room`). Any entry into a room the NPC suspects (`AgentPerception.hearing.room_suspicion`,
  the shots' room among them) is a bang one when the stack carries a stun (`Entry.begin`, E17). The NPC's tuning holds `tuning.entry_guard.enabled`, `reach`
  and `rearm` (test switch `ai.entry_guard`). It acts only where entry does, on invaders (`tuning.entry.enabled`).
- **The views (E18).** `Doorways.door_view(opening, into)` lays out a doorway's view once a house (a door leaf stops its rays where it stands at that first ask); `AgentDoorViews.avoided(here)` is
  the set of views of the doorways into rooms not clear for passing (`AgentPerception.views._is_pass_clear`, from the `cleared_room`
  memory's age against `tuning.entry_guard.pass_clear_time`), less the room the NPC stands in; `walk_route(from, to, entering)` weighs the plain route
  against the one `NavBuilder.avoid_route` gives (planning bake plus the views as holes, async, cached by the set) with
  `door_avoid_ratio` and `door_avoid_slack`, its length the whole walk (onto the avoid route and from its end on to the goal). For an
  entry's approach (`entering`, `Locomotion`'s `doors.avoid_entering`) the set keeps that doorway's own view, and when the way round goes into the room being
  entered that room is carved too (`_with_room`; test `ai/entry/entry_ordered_approach_keeps_out_of_entered_room`); with no way round all of it, round those two (`_entering_set`), uncapped on an ordered approach
  (`AgentDoorViews.ordered_approach`). `Locomotion`'s `doors.update` puts a guarded walk on that map (`Behavior.entries.keeps_out_of_views`:
  the walk under way of a move, engage, interaction, defence, ambush or throw that is not a retreat, and an entry's approach), and walks the stretch past the avoid route's end (a slot at a
  view's edge) on the plain map (`last_stretch`); `Behavior.entries._passing_gate` (E15) secures what the plain
  walk still goes into. `SnapshotOptions._route_len` measures the same route for the bands Von reads.
- **The team.** Roles, readiness and progress travel on the callout radio: each step is a `callout` with
  `opening`, `into` (the room it leads into), `slot`, `side` (the side of the door the member stacks on: on a split stack, E19,
  not the same for all) and `entry_step` (`claim`, `ready`, `going_in`, `in`, `clear` with
  `cleared_room`, `cover` with `covering` (the doorway on it watches), `rear`, `done`, `abort`), repeated whole every
  `StackClaim.HEARTBEAT` (2 s) so a claim stays live; every entry field is encoded and decoded by `StackClaim`
  (`scenes/ai/perception/stack/stack_claim.gd`), and each listener keeps the latest claim per speaker in its own `ClaimLedger`. A doorway on is claimed like a slot: the nearest one no teammate covers, and of two who
  claim one, the one spawned first (`WorldRng`) keeps it. `done` ends a hold; a teammate still holding takes it as the team moving on. A slot is the lowest the radio
  leaves free; every claim carries `claim_frame` and `claim_pos` (the frame its slot was claimed on and where the member stood), and two
  members who claim the same slot on the same frame and side settle it by distance to it, the nearer keeping it (within 0.5 px, or on
  different frames, by spawn order, the flank side claim pattern; `StackLayout.free_slot`), the other taking the next. A claim that moved up
  (E2) carries `move_up` and holds its slot against the latecomer's, which takes the one it freed; `pie` says the speaker has begun the pie.
  A single invader is a team of one: nobody else claims the doorway, so there is no
  barrier and the pie is sliced from both sides (E7).

Interpretations and the game's own rules, where the sources leave a choice:

- "Ordered by arrival" (E2) is the order of claims on the radio, then of bodies at the wall: a member claims the lowest slot the
  claims it has heard leave free; two that claim on the same frame settle it by distance (on different frames before either hears the
  other, by spawn order); and a member in its slot moves up into a lower slot whose holder is still on the way.
- The point is the lowest slot still waiting; a member that claimed a slot and never reached it is dropped
  once the member behind it has waited `tuning.entry.ready_timeout`. The wait restarts when someone new claims a
  slot (E6, E7).
- The point buttonhooks to the door-wall corner on its own side; the second crosses to the hard corner on
  the other side; a lone entrant goes to the door-wall corner on the side away from where it stands, so it
  crosses the room's front (E5, E7). On a split stack the point crosses to the far side's corner and the other
  side's front man to the point's side (E19). Later members take a spot inside, off the axis.
- The room is radioed clear once the member that covered it sees the rest of the stack through; a member
  still taking its corner holds it before it accepts the call. The doorways on come before the rear: a pair in a
  room with two of them covers both and leaves the way it came unwatched (E8). A hold lasts until a teammate who was
  holding moves on, or at most `tuning.entry.cover_time` (8 s) on a doorway and `rear_security_time` (10 s) on the rear; a
  lone entrant looks through each doorway on for `tuning.entry.watch_dwell` (0.8 s) and has nobody to leave behind.
- E14 applies whatever tactic the fight takes: a rush, an advance or a flank into a room whose hostile is in view with a line of
  fire first clears the gun on the door from outside (kills it, or loses sight of it), and goes in after. The rush tests (`entry_guard_advance`,
  `entry_guard_fires_from_outside`) give the target normal health and assert it was shot dead from outside before the invader
  went in, and `flank_walks_to_chosen_side` has a glass-panel door shut in the hall doorway (sight looks through its panes, no
  line of fire passes it), so the flank is the only way to a shot.
- A room crossed in a retreat or under fire (not the shots' own room) is visited, not cleared: ENTER offers it again once the NPC is outside, and an
  entry the guard began there and gave up is not started again for `tuning.entry_guard.rearm` s. Search ranking still goes by
  `visited_room` (stood in it lately); the guard and ENTER go by `cleared_room`.

- **The human (E16).** `PlayerStack` (`scenes/ai/team/player_stack.gd`) is a child of the human's character, attached by `Squads.build`.
  It hears the same callouts the NPCs do, and when an allied claim on a doorway is live and the
  human is within range it radios the human's own claim as a `callout` with the human as speaker, a full claim encoded by
  `StackClaim.encode` (its `claim_frame` and `claim_pos`, `bang` true, no `stuns` or `frags`), repeated every 2 s. It hears through a
  `ClaimLedger` of its own and asks the doorway's `DoorStack` with the human's own claim through the stack's claim chain
  (`DoorStack.claim`: the slot, whether the doorway has it, the side asked for, where it stands), as an NPC's entry does. The AI's entry code (the
  claims, `slot_for`, the barrier, the follow rule) reads it like any teammate's, so `entry.gd` has no case for a human but one: its
  claims say `human`, and no member moves up into that slot (E2), nor does the human move up, nor throw the stack's grenade; while the
  human leads its side's squad they say `leader` too (`docs/leadership.md` LD17). Its side comes from the same
  `StackLayout.stack_side_from` (E19) and `DoorStack.settle` (E21), its slot's point too (E20). `view()` gives the markers the doorway,
  the slots (`DoorStack.layout`, each where it stands, on either side) and which is the human's.

## Sources

How far each is to be trusted. Mixed quality; none is current doctrine, and no source found describes a solo
procedure.

- US Army CALL 97-20, [battle drill](https://www.globalsecurity.org/military/library/report/call/call_97-20_btldrill.htm):
  room-clearing roles for a four-man team, two men only in extreme circumstances (the stack, E2, E5). Primary,
  but read here through a search summary, not the page (the fetch failed), so check the wording.
- Police1, [Slicing the pie vs. button hook for room entry](https://www.police1.com/swat/slicing-the-pie-vs-button-hook-for-room-entry):
  the exposure and speed tradeoffs, 75% of the room seen from outside, the three-officer cell (E3, E5). Trade
  press by instructors.
- Police Magazine, [Down the corridors](https://www.policemag.com/articles/down-the-corridors): hallway
  bounding, 5 to 10 ft spacing, 8 to 12 in off walls, securing every doorway passed (E8, Not modelled). Trade
  press.
- Search results quoting a SWAT training deck and a milsim podcast, e.g.
  [Tactical Tuesday, dynamic room entry](https://tacticaltuesdaywithmodernmilsim.buzzsprout.com/1674331/13696651-tactical-tuesday-episode-twenty-six-dynamic-room-entry-surprise-speed-and-violence-of-action-part-one)
  and [SOFREP, room anatomy](https://sofrep.com/news/become-close-quarters-combat-master-room-anatomy-part-3/):
  the fatal funnel, buttonhook and cross, hard and soft corners, the 5 to 6 s benchmark, short rooms (E4,
  E5). Third-party; the benchmark is a training target, not a standard.
- Texas CTE, [Building Search exam](https://www.txcte.org/sites/default/files/resources/documents/Building%20Search%20Exam.docx):
  show only the weapon, one eye and a small part of the side, and do not enter a room that can be cleared
  without entering (E3). Course material, seen only as a search summary. The advice that a building search
  take at least two officers comes from a
  [PA police study guide](https://open-exam-prep.com/study-guides/pa-police-civil-service/patrol-operations-and-incident-response/crimes-in-progress-and-building-searches)
  (E7), a study aid and the weakest source here.
- [ALERRT Solo Officer Rapid Deployment](https://oklahoma.gov/cleet/training/cleet-training/2024-ne-region-classroom-courses/pryor/alerrt-solo-officer-rapid-deployment.html):
  confirms single-officer movement, threshold evaluation and room entry are taught; the public listing has
  titles only, no technique (E7).
- [Wikipedia, Tactical reload](https://en.wikipedia.org/wiki/Tactical_reload): a partly spent magazine is swapped
  for a full one and kept; doctrine starts an entry into a building with a full magazine (E11). Tertiary; the
  [NRA Women piece on when to reload](https://nrawomen.com/content/when-to-reload) names room clearing as a
  situation for a tactical reload. A game-tactics wiki adds that reloading in the fatal funnel is dangerous; not
  relied on.
- The frag at entry (E17): the stack's second man preps the room with a frag or a stun, the frag kept for heavy resistance, and
  its fragments reach past the room, so the stack keeps a wall between it and the burst. As summarised in the plan of issue #65
  (UNITAF split and single-stack guides, USMC room-clearing notes, CALL 97-20 above, a 2026 Military.com piece on the M111); not
  re-read for this document.
- E4's "finish the crossing when hit", E6's ready timeout, E7's ally joining and E13's size rule for a short room are
  this game's own rules, not sourced; so are the ambush's post and its end at first contact (*The other side of the door*).

## Not modelled

Closed or locked doors and breaching (blocked on doors, issue #21); a stun grenade thrown in is modelled (E17), and a frag on
a leader's order (E17, `docs/leadership.md` LD14), but not a frag a stack chooses on its own. The dynamic-entry "shock" of breaching. Stairs (bottom-up clearing, no leapfrogging). Mirrors and cameras under a door. Hallway bounding overwatch
and corner clearing outside a room (a doorway passed in a corridor is E15). Verbal commands to non-combatants. A
defender reacting to a stack at its door of its own accord (an ordered ambush is the one piece modelled: *The other side of the door*). Entry speed against the 5 to 6 second benchmark is E10.
