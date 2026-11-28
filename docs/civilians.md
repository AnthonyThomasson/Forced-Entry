# Civilians

The district's bystanders and how they walk. The tests named under each behaviour assert this document. The pieces:
`scenes/ai/civilian/` (see `domain-ai` (`civilian.md`)), the walkway graph (`DistrictWalkways`, interface 1) and
`MatchBuilder.bind_civilians` (interface 23). Tunables: `CivilianTuning`.

## Calm walking

**CV1. Walking the walkways.** A civilian walks the district's walkway graph edge by edge: along the sidewalks, and over an
inner road only inside a crossing's strip. At a node it takes the next edge at random, not the one it came by. Its centre
stays on a sidewalk or a crossing, and it enters no tower, the house included.

Tests: `ai/civilian/civilian_keeps_to_walkways`, `ai/civilian/civilian_crosses_by_a_crossing`.

**CV2. Pace and pauses.** Each civilian has a pace of its own, 0.4 to 0.7 (`pace_min`, `pace_max`) of walk speed, drawn from
the match seed, and never runs while calm. At a node it stops with a chance of 0.25 (`pause_chance`) for 1.5 to 4 s.

Tests: `ai/civilian/civilian_keeps_to_walkways`.

**CV3. Round what is solid.** Lamps, benches, vending machines and bins stand on or by the line. A civilian walks round
them within `stray` px of the line, the body free to overhang the road (on a tower-flush side the curb is the only way by).
Where a lamp and a piece together leave no way by, it does not choose that side at a node, and turns back from it if it is
already on it. It reads the footprints once, at the start of the match: a bin shoved since is walked into, and turned
back from.

Tests: `ai/civilian/civilian_walks_round_clutter`.

**CV4. Round people.** NPCs shove past civilians and do not mind them, so a civilian minds everyone: it bends round a
living character just ahead, head on to its own right; with no room it waits for one coming the other way, and one that
makes no headway for `stall_time` turns back.

Tests: `ai/civilian/civilian_steers_round_others`, `ai/civilian/civilian_turns_back_when_blocked`.

**CV5. Back to the walkway.** A civilian off the graph (where it was placed, or shoved or thrown well off its edge) walks to
the nearest point of it by a NavBuilder route that goes through no tower.

Tests: `ai/civilian/civilian_rejoins_the_walkway`.

**CV6. No walkways, no walk.** In a world that is no district (a lone house, a test layout) a civilian stands where it is.

Tests: `ai/civilian/civilian_walked_past`.

**CV7. Not carved.** A civilian is no hole in the steering map, walking or standing.

Tests: `navigation/civilian_not_carved`, `navigation/civilian_walking_not_carved`.
