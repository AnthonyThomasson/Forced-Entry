# Civilians

The district's bystanders and how they walk. The tests named under each behaviour assert this document. The pieces:
`scenes/ai/civilian/` (see `domain-ai` (`civilian.md`)), the walkway graph (`DistrictWalkways`, interface 1) and
`MatchBuilder.bind_civilians` (interface 23). Tunables: `CivilianTuning`.

## Calm walking

**CV1. Walking the walkways.** A civilian walks the district's walkway graph edge by edge: along the sidewalks, and over
an inner road only inside a crossing's strip (round a seal that shuts it in, CV5, apart). At a node it takes another
edge at random, never the one it came by while another is open. Walking, its centre stays on a sidewalk or a crossing
(others' shoves can carry it a few px past for a moment), and it enters no tower, the house included. Each way along an
edge keeps to the walker's own right (`apart` between the two ways): of the line along a sidewalk, of the strip's middle
over a road.

Tests: `ai/civilian/civilian_keeps_to_walkways`, `ai/civilian/civilian_crosses_by_a_crossing`,
`ai/civilian/civilian_picks_its_next_edge`, `ai/civilian/civilian_keeps_to_its_right`.

**CV2. Pace and pauses.** Each civilian has a pace of its own, 0.4 to 0.7 (`pace_min`, `pace_max`) of walk speed, drawn
from the match seed, goes that fast over the ground and never runs while calm. At a node it stops with a chance of 0.25
(`pause_chance`) for 1.5 to 4 s.

Tests: `ai/civilian/civilian_keeps_to_walkways`.

**CV3. Round what is solid.** Lamps, benches, vending machines, bins, podiums and tower walls stand on or by the line. A
civilian walks round them within `stray` px of the line, the body free to overhang the road, and never brushes one: it
holds its pace beside a tower. Where two together leave no way by (a lamp and a bench, vending machine or bin, mostly by
a podium) the side is sealed: it does not choose it at a node or on its way back, and turns back from it if it is
already on it. One standing just in the margin round what seals it walks out of that. It reads the footprints once, at
the start of the match: a bin shoved since is walked into, and turned back from.

Tests: `ai/civilian/civilian_walks_round_clutter`, `ai/civilian/civilian_keeps_to_walkways`,
`ai/civilian/civilian_picks_its_next_edge`, `ai/civilian/civilian_picks_its_way_back`.

**CV4. Round people.** NPCs shove past civilians and do not mind them, so a civilian minds everyone. It bends round a
living character just ahead, head on to its own right. With no room there it waits short of one that is walking, and
goes round one that stands by its other side. It does not walk on into one it is touching: it steps straight aside, or
stands. Two meeting on a crossing pass, each on its own way. One that makes no headway over the ground for `stall_time`
(to twice as long, drawn for each leg: longer than any pause) turns back. Only time spent waiting behind one that has
paused at a node does not count.

Nothing holds a civilian for ever: one still within 30 px of a spot after `hold_cap` (20 s), whatever held it, turns
back and for 4 s walks on regardless of who is in the way, pushing if it must. A crowd in a gap one body wide can still
take two such turns, about 40 s, to come apart.

Tests: `ai/civilian/civilian_steers_round_others`, `ai/civilian/civilian_passes_head_on_on_a_crossing`,
`ai/civilian/civilian_turns_back_when_blocked`, `ai/civilian/civilian_pushes_no_one`,
`ai/civilian/civilian_waits_behind_a_pause`, `ai/civilian/civilian_queues_only_behind_a_pause`,
`ai/civilian/civilian_presses_on_when_held`.

**CV5. Back to the walkway.** A civilian off the graph (where it was placed, or shoved or thrown well off its edge) gets
back along the sidewalk. By a sidewalk edge (within `stray` + 24 px of it) it walks on along one, toward an end nothing
seals it off from; from further off it first goes straight to the nearest point of a sidewalk edge, through no tower;
from inside a tower, out by a NavBuilder route. It never gets back by a way over a road, nor sets out over one from a
sidewalk. So a civilian placed on a sidewalk stays on sidewalks and crossings from the start; on a block whose sides are
all sealed it leaves by a crossing, and at a corner with none it walks what is open to it.

**Shut in.** No civilian is placed between two seals with no node to be reached either way. One that ends up there
(shoved or thrown, or walled in as it walks) gets out round the nearer seal: for that leg alone it may step over the
curb, up to `escape_out` from the line, to get past, and comes straight back to the sidewalk. Nothing else takes a calm
civilian over the curb on purpose. With no way by even so it stays where it is and looks again every 2 s.

Tests: `ai/civilian/civilian_rejoins_the_walkway`, `ai/civilian/civilian_picks_its_way_back`,
`ai/civilian/civilian_leaves_a_sealed_block`, `ai/civilian/civilian_gets_out_from_between_seals`,
`ai/civilian/civilian_match_start_seed_42`, `ai/civilian/civilian_match_start_seed_77`,
`ai/civilian/civilian_match_start_seed_98`, `ai/civilian/civilian_match_start_seed_100`,
`ai/civilian/civilian_match_start_seed_109`.

**CV6. No walkways, no walk.** In a world that is no district (a lone house, a test layout) a civilian stands where it
is.

Tests: `ai/civilian/civilian_stands_without_walkways`.

**CV7. Not carved.** A civilian is no hole in the steering map, walking or standing.

Tests: `navigation/civilian_not_carved`, `navigation/civilian_walking_not_carved`.
