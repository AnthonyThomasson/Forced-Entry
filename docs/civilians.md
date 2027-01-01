# Civilians

The district's bystanders: who they are (CV13 to CV18), how they walk, and how they flee shooting. The tests named under
each behaviour assert this document. The pieces: `scenes/ai/civilian/` (see `domain-ai` (`civilian.md`)), the walking ground
(`CivilianGround.of`, interface 1: the walkway graph of `DistrictWalkways`, the parking lots' rects of `DistrictReads.get_lots`) and `MatchCivilians` (interface 23). Tunables: `CivilianTuning`
(the walk), `CivilianFlightTuning` (the flight).

## Calm walking

CV1 to CV6 and CV19 are a calm civilian's; one fleeing shooting is under "Flight".

**CV1. Walking the walkways.** A civilian walks the district's walkway graph edge by edge: along the sidewalks, and over
an inner road only inside a crossing's strip (round a seal that shuts it in, CV5, apart). At a node it takes another
edge at random, never the one it came by while another is open. Walking, its centre stays on a sidewalk or a crossing
(others' shoves, or its way back after bending round one, can carry it up to 8 px past for a moment; round a parked
vehicle, CV19, apart), and it enters no
tower, the house included. It walks round a parking lot, never across its floor (`docs/parking.md` P10: a lot is no
sidewalk), and crosses one only with a lot on every straight way back, or when the edges the lots leave it are all sealed (CV5); one put on a lot (placed there by a test,
shoved or thrown) walks out of it to the nearest sidewalk edge (CV5). Each way along an edge keeps to the walker's own right (`apart` between the two ways): of the
line along a sidewalk, of the strip's middle over a road.

Tests: `ai/civilian/civilian_keeps_to_walkways`, `ai/civilian/civilian_crosses_by_a_crossing`,
`ai/civilian/civilian_picks_its_next_edge`, `ai/civilian/civilian_keeps_to_its_right`,
`ai/civilian/civilian_leaves_a_lot`.

**CV2. Pace and pauses.** Each civilian has a pace of its own, 0.4 to 0.7 (`pace_min`, `pace_max`) of walk speed, drawn
from the match seed, goes that fast over the ground and never runs while calm. At a node it stops with a chance of 0.25
(`pause_chance`) for 1.5 to 4 s.

Tests: `ai/civilian/civilian_keeps_to_walkways`.

**CV3. Round what is solid.** Lamps, benches, vending machines, bins, podiums and tower walls stand on or by the line. A
civilian walks round them within `stray` px of the line, the body free to overhang the road, and never brushes one: it
holds its pace beside a tower. On its way back to the walkway (CV5) it goes straight unless something stands on the
way: a stopped vehicle, which it goes round as CV19 says, or something solid. It takes the shortest way round that enters
nothing solid, no vehicle, no tower and no parking lot it keeps off, if that is no more than 200 px longer than the way
without the solid things (the straight one, or the one round the vehicles alone); with no such way, or once the ways it
tried have met more than 12 things (a piece or a lot is one, a tower up to two: its wall and its rooms), it takes that
way all the same. It heads for the nearest point of the
sidewalk edge, or with something on that, the nearest one along it that nothing stands on and that the straight walk
reaches through no tower and across no lot it keeps off (with no such point along the edge, the nearest one no vehicle
stands on). A bend round another (CV4) on that way goes into no piece or vehicle by it and onto no such lot, a tower's
wall apart, and a piece or lot that holds the start of the stretch being walked: with no room it waits, as along an edge.
Where two together leave no way by (a lamp and a bench, vending machine or bin, mostly by a podium) the side is sealed:
it does not choose it at a node or on its way back, and turns back from it if it is already on it. One standing just in
the margin round what seals it walks out of that. It reads the footprints once, at the start of the match: a bin shoved
since is walked into, and turned back from. Vehicles it reads as they stand (CV19).

Tests: `ai/civilian/civilian_walks_round_clutter`, `ai/civilian/civilian_keeps_to_walkways`,
`ai/civilian/civilian_picks_its_next_edge`, `ai/civilian/civilian_picks_its_way_back`,
`ai/civilian/civilian_walks_back_round_a_bin`, `ai/civilian/civilian_walks_back_between_two_bins`,
`ai/civilian/civilian_walks_back_round_a_bin_off_lots`, `ai/civilian/civilian_passes_one_standing_by_a_bin`,
`ai/civilian/civilian_walks_back_round_cars_and_a_bin`, `ai/civilian/civilian_bends_round_another_off_a_lot`,
`ai/civilian/civilian_bends_round_another_across_a_lot`, `ai/civilian/civilian_detour_suite`,
`ai/civilian/civilian_lane_suite`, `ai/civilian/civilian_lanes_suite` (a lane weighs only the vehicles near its edge),
`ai/civilian/civilian_walks_round_a_car_left_on_a_kerb` (a car and a van resting across a district's kerb).

**CV4. Round people.** NPCs shove past civilians and do not mind them, so a civilian minds everyone. It bends round a
living character just ahead, head on to its own right. With no room there it waits short of one that is walking, and
goes round one that stands by its other side. It does not walk on into one it is touching: it steps straight aside, or
stands. Two meeting on a crossing pass, each on its own way. One that makes no headway over the ground for `stall_time`
(to twice as long, drawn for each leg: longer than any pause) turns back. Only time spent waiting behind one that has
paused at a node does not count.

Two civilians that wait for each other with neither room to get by (a gap one body wide) do not stand it out: after
about a second (60 frames) one turns back, and for 4 s it holds to that way, so that whoever stands it off in turn turns
back too and those queued behind the first back out. Of two with the same claim, the later spawned turns.

Nothing holds a civilian for ever: one still within 30 px of a spot after `hold_cap` (20 s), whatever held it, turns
back and for 4 s walks on regardless of who is in the way, pushing if it must. A crowd in a gap one body wide, not all
of it standing each other off, can still take such turns, up to about a minute, to come apart.

Tests: `ai/civilian/civilian_steers_round_others`, `ai/civilian/civilian_passes_head_on_on_a_crossing`,
`ai/civilian/civilian_turns_back_when_blocked`, `ai/civilian/civilian_pushes_no_one`,
`ai/civilian/civilian_waits_behind_a_pause`, `ai/civilian/civilian_queues_only_behind_a_pause`,
`ai/civilian/civilian_presses_on_when_held`, `ai/civilian/civilian_backs_out_of_a_gap`,
`ai/civilian/civilian_match_start_seed_100`.

**CV5. Back to the walkway.** A civilian off the graph (where it was placed, or shoved or thrown well off its edge) gets
back along the sidewalk. By a sidewalk edge (within `stray` + 24 px of it) it walks on along one, toward an end nothing
seals it off from (one with a lot's rim between it and the edge only when every other such edge is sealed); from further
off it first goes to the nearest point of a sidewalk edge, round what stands on the way (CV3, CV19),
through no tower and across no parking lot (a lot's floor is no sidewalk: it takes the nearest edge the straight way
reaches, so a civilian placed deep in a block, which angled lots grow, walks round the lot, and a bend round another
never takes it onto the floor; one put on a lot's floor takes the nearest edge out of it; with a lot on every straight
way it takes the nearest edge across a lot rather than stand for ever); from inside a tower, out as in CV12 (waiting 2 s
when there is no way). It never gets back by a way over a road, nor sets out over one from a sidewalk. So a civilian
placed on a sidewalk stays on sidewalks and crossings from the start; on a block whose sides are all sealed it leaves by
a crossing, and at a corner with none it walks what is open to it.

**Shut in.** No civilian is placed between two seals with no node to be reached either way. One that ends up there
(shoved or thrown, or walled in as it walks) gets out round the nearer seal: for that leg alone it may step over the
curb, up to `escape_out` from the line, to get past, and comes straight back to the sidewalk. Nothing else takes a calm
civilian over the curb on purpose, a parked vehicle apart (CV19). With no way by even so it stays where it is and looks again every 2 s.

Tests: `ai/civilian/civilian_rejoins_the_walkway`, `ai/civilian/civilian_picks_its_way_back`,
`ai/civilian/civilian_leaves_a_sealed_block`, `ai/civilian/civilian_gets_out_from_between_seals`,
`ai/civilian/civilian_match_start_seed_42`, `ai/civilian/civilian_match_start_seed_77`,
`ai/civilian/civilian_match_start_seed_9`, `ai/civilian/civilian_leaves_a_lot`, `ai/civilian/civilian_leaves_a_lot_past_a_second_lot`,
`ai/civilian/civilian_crosses_a_lot_when_shut_in_by_lots`, `ai/civilian/civilian_beside_a_sealed_edge_crosses_a_lot`,
`ai/civilian/civilian_gives_up_a_fallback_leg`, `ai/civilian/civilian_bends_round_another_off_a_lot`, `ai/civilian/civilian_match_start_seed_98`, `ai/civilian/civilian_match_start_seed_100`,
`ai/civilian/civilian_match_start_seed_109`.

**CV6. No walkways, no walk.** In a world that is no district (a lone house, a test layout) a calm civilian stands
where it is.

Tests: `ai/civilian/civilian_stands_without_walkways`.

**CV7. Not carved.** A civilian is no hole in the steering map, walking, standing or fleeing.

Tests: `navigation/civilian_not_carved`, `navigation/civilian_walking_not_carved`.

**CV19. Round a parked vehicle.** A stopped car or van (`docs/vehicles.md` V10) is solid to a calm civilian, read as it
stands now; a moving one is not. Where one only narrows a sidewalk or a crossing, the civilian walks by it as by any
solid, its middle 16 px or more off it: a van in a curb bay leaves the sidewalk open, and a walker stepping round clutter
beside it shifts a few px at most. Where vehicles alone seal the way (without them it would be open), it leaves the line
toward the road, passes the end of the vehicle and comes back, as far as 270 px out (`vehicle_out`: a van nose to the
tower across the sidewalk); on a crossing it goes round either end. Going round it keeps further off than walking by,
20 px or more (its feet reach past its body), and it stays on the side it is walking however far that takes it. One that
starts a leg beside a vehicle steps straight out to the side first, or back past its end where a slanted one is in the
way: whether it is beside one is read off the vehicle's outline, the lane round it off the box about it. A vehicle on a
corner is walked round on to the next side, without stopping out in the road. A side sealed without any vehicle (a lamp
and a bin) keeps CV3's rule. With no way round, or with lamps sealing the side as well, it turns back where it is and does
not walk up to the vehicle.

A vehicle that stops across a walker's way, or leaves it, makes that walker plan its way again; others walk on
undisturbed, and one that has got nowhere still turns back when its patience runs out. The next side it takes at a node,
being shut in (CV5) and the way back to the walkway all take the vehicles as they stand: the straight way back goes round
one by its corners, however far (CV3's 200 px bounds only what solid things add), makes for a point of the sidewalk no
vehicle stands on, tries the next edge where the vehicles leave no way to one, and with no way to any waits and looks
again every 2 s.

Fleeing, its route is over the nav map, which carves stopped vehicles; running straight away (CV9) it takes one as it
takes the house: it bends round it or stops short, and does not shove it.

Tests: `ai/civilian/civilian_steps_round_a_car`, `ai/civilian/civilian_walks_on_when_the_car_leaves`,
`ai/civilian/civilian_turns_back_before_a_sealed_car`, `ai/civilian/civilian_walks_round_a_slanted_van`,
`ai/civilian/civilian_keeps_its_way_past_a_slanted_van`, `ai/civilian/civilian_stops_short_of_a_car_fleeing`,
`ai/civilian/civilian_walks_back_round_cars_and_a_bin`, `ai/civilian/civilian_lane_suite`, `ai/civilian/civilian_lanes_suite` (a lane weighs only the vehicles near its edge).

## Flight

**CV8. Hearing.** A civilian hears a shot (at the muzzle) and a burst (at its centre) within 900 px (`hearing_range`),
walls or no walls, and a hit on itself (a blast's hit apart: it hears the burst). A hit is taken to have come from
`hit_back` px back along its way, short of whatever stands between. Beyond range it does nothing. A civilian that hears
any of these while calm flees from that place.

Tests: `ai/civilian/civilian_flees_away_from_a_shot`, `ai/civilian/civilian_hit_starts_a_flight`,
`ai/civilian/civilian_blast_starts_a_flight`, `ai/civilian/civilian_ignores_far_shooting`.

**CV9. Where it runs.** It stands while it looks, then runs at run speed to a spot where the place it flees cannot see a
body crouched: along a sidewalk (round a corner) or in a room of a tower other than the house, within `search_radius`.
The house (a lone house too) is never one, and no way goes into it. The way is a NavBuilder route (it may cross a road
anywhere and go into towers), at most `route_cap` long and never nearer that place than where it set off. Of the spots
that qualify it takes the one least seen on the way, the length counting for a little. All civilians share a budget of
work a physics frame (`units_per_frame`), first begun first served, so with 50 fleeing at once one may stand about 1.5 s
before it runs. It takes no spot another has taken: a spot is taken the moment it is chosen. With no spot it runs
straight away, bending up to a right angle round what holds it up, never into the house or off the district, up to
`straight_run` px, and crouches there, seen or not.

Tests: `ai/civilian/civilian_flees_away_from_a_shot`, `ai/civilian/civilian_hides_in_a_tower`,
`ai/civilian/civilian_hides_round_a_corner`, `ai/civilian/civilian_never_hides_in_the_house`,
`ai/civilian/civilian_keeps_out_of_a_lone_house`, `ai/civilian/civilian_of_a_lone_house_match_keeps_out`,
`ai/civilian/civilian_never_runs_past_the_shooter`, `ai/civilian/civilian_with_no_cover_runs_away`,
`ai/civilian/civilian_takes_the_covered_way`, `ai/civilian/civilian_route_keeps_out_of_the_house`,
`ai/civilian/civilian_straight_run_keeps_out_of_the_house`, `ai/civilian/civilians_share_the_search_budget`,
`ai/civilian/civilians_take_different_spots`, `ai/civilian/civilians_bound_together_take_different_spots`.

**CV10. Doors and people on the way.** A shut or ajar door across its way is opened from beside its latch and gone
through, and is left open. Running, it bends past whoever is just ahead rather than minding them (CV4). A door that
will not open, or a way on which it keeps getting nowhere, is given up: it hides where it is if out of sight, else runs
straight away. A way it routes afresh when stuck keeps CV9's rule (never nearer, never into the house), or is given up
the same.

Tests: `ai/civilian/civilian_hides_in_a_tower`, `ai/civilian/civilian_walks_again_after_quiet`,
`ai/civilian/civilian_gives_up_a_stuck_door`, `ai/civilian/civilian_stuck_keeps_out_of_the_house`.

**CV11. At the spot.** It crouches, watching where the shooting came from, and stays. A new shot or burst from a place
that can see it (a standing eye), or a new hit, starts a flight from there; one from a place that cannot does not move
it. While still looking or running, only such a place well round to another side (`new_side`, as the civilian sees it)
turns it, and no sooner than `settle_time` after the flight began. Two do not wait for that: a hit from such a side,
and a shot or burst from close ahead that can see it, within `ahead_range` (250 px) and either more than `ahead_turn`
(2 rad) round from the place it flees or within the rest of a half turn of the way it is running. The place it was just
turned from is not one of them, so two close by never turn it to and fro where it stands.
What does not turn it then is not forgotten: it is
judged again once `settle_time` has passed, and where the civilian stops, where any of those places that can see it
crouched there starts a flight.

Tests: `ai/civilian/civilian_hides_in_a_tower`, `ai/civilian/civilian_flees_again_when_seen`,
`ai/civilian/civilian_unseen_shot_resets_the_quiet`, `ai/civilian/civilian_turns_from_a_shot_ahead`,
`ai/civilian/civilian_judges_again_on_arrival`, `ai/civilian/civilian_hit_while_hidden_flees`,
`ai/civilian/civilian_turns_from_a_gunman_close_ahead`, `ai/civilian/civilian_turns_from_a_gunman_on_its_way`,
`ai/civilian/civilian_turns_from_a_close_gunman_across_its_way`, `ai/civilian/civilian_turns_from_an_early_hit`,
`ai/civilian/civilian_sets_off_between_two_close_gunmen`.

**CV12. Quiet again.** Every noise it hears (CV8) starts the quiet spell afresh. After 30 s of quiet (`quiet_time`) a
hidden one stands and walks calmly again: from inside a tower it first walks out, opening doors, at its own pace; from
there, or from where it hid outdoors, CV5 takes it back to the walkway (one left in a road walks off it to the nearest
sidewalk). While walking out, anything heard starts a new flight.

The way out of a tower is toward the nearest sidewalk: a NavBuilder route that gets there. The map can seal a place it
walked into (the open leaf of a door it came through is carved where it stands): then it goes back the way it came,
which starts where it was last more than 32 px clear of every building. With neither it stays crouched where it is until
there is a way. One still inside at the end of its way crouches again there and holds that spot, as any hidden one's, so
no other is sent to it. Either way it tries again 2 s later, taking the other of the two first. A civilian with no way
out takes none of the others' turns to ask for one (one route a physics frame among them all).

Tests: `ai/civilian/civilian_walks_again_after_quiet`, `ai/civilian/civilian_unseen_shot_resets_the_quiet`,
`ai/civilian/civilian_flees_a_shot_walking_out`, `ai/civilian/civilian_leaves_a_sealed_pocket`,
`ai/civilian/civilian_with_no_way_out_leaves_routes_to_others`,
`ai/civilian/civilian_walks_out_to_the_nearest_sidewalk`, `ai/civilian/civilian_stays_crouched_with_no_way_out`,
`ai/civilian/civilian_holds_its_spot_after_a_failed_walk_out`, `ai/civilian/civilian_way_out_suite`.

## Who they are

**CV13. Count and spawn.** A district match has 100 civilians, a lone house or a test world none, unless the match spec's
`civilians` names a count. Each starts on a sidewalk, its whole body on it (the square 14 px to each side of its
centre, corners too, so none starts partly over a kerb), out of the front door's strip and clear of every combatant, the
human, solid furniture and each other, never where it would be shut in (CV5). They are no combatants: they are not
armed, ranked or in a squad.

Tests: `general/match_civilians_count`, `general/match_civilians_spawn`, `general/match_civilians_lone_house`,
`general/match_civilians_same_start`.

**CV14. Look.** Each wears the defenders' crew look (the `merc` / `borg` wardrobe styles, with a look seed of its own;
one who joins mid-match wears a starting civilian's, CV17) in plain clothes with no armour, and holds nothing. Its limbs are worked out less finely than a fighter's: it poses every
second physics frame, civilians taking turns, and its hands and legs do not rest against what is near (crouched facing a
wall, its knees go into it). Its walk, and what hits it, run every frame.

Tests: `general/match_civilians_spawn`, `character/coarse_body_cadence`.

**CV15. Never hostile, never watched.** Civilians have a faction of their own. No defender or invader takes note of one
by sight: it is never a contact. None takes one for a hostile, whether by trespass or a stray hit, and their steps are
no lead. One standing in an NPC's line of fire still holds its shot, as any body does (the line is a ray against
bodies). That is all Von hears of one: the line is blocked by "a bystander", never by name. One standing in an NPC's way
does not hold it up.

**Grenades** (`docs/grenades.md` G17). A target with only civilians in the line of fire is not hidden, so it draws no
grenade for that. No GRENADE throw, frag or stun, is offered whose danger zone holds a living civilian, whether or not
the NPC has seen it.

Tests: `ai/civilian/civilian_defender_never_hostile`, `ai/civilian/civilian_invader_never_targets`,
`ai/civilian/civilian_footsteps_no_lead`, `ai/civilian/civilian_not_in_snapshot`,
`ai/perception/fire_line_held_by_any_body`, `ai/civilian/civilian_walked_past`,
`ai/civilian/civilian_on_line_no_grenade`, `ai/civilian/civilian_in_blast_no_grenade`.

**CV16. Hurt and killed.** A civilian is hurt and killed like anyone: by rounds (the human's among them), by a blast and
by a vehicle. Its death is logged, and nothing else follows from it for the match.

Tests: `ai/civilian/civilian_killed_by_round`, `ai/civilian/civilian_killed_by_the_players_round`,
`ai/civilian/civilian_hurt_by_frag`, `ai/civilian/civilian_killed_by_a_car`.

**CV17. Joining.** One civilian can be added to a match in progress, by the steps the starting crowd comes in by: it is
dressed, empty-handed, listed with the others and no combatant, and it walks, flees and hides as they do, taking no spot
another holds (CV9). With a point named it stands exactly there, with no clear-spot check (off the walkway it gets back
as CV5 says). With none it starts on a spot drawn as CV13 says, clear of where the combatants and civilians stand then
and of every stopped vehicle, wherever it was left; with no such spot, none joins. It keeps off **stopped** vehicles
only (`docs/vehicles.md` V10): one that is moving, or has stood still under 1 s, is not avoided. A vehicle moves only
the joiner it displaces at that moment, whose new spot is drawn from a stream of its own (V9), so those who join after
are usually, not always, as they would have been. A civilian joins a lone house, and a match that started with none, too
(with no walkways it stands, CV6). It wears the look (style and look seed) of one of the starting civilians, so nothing
new is painted; with no starting crowd, a look is drawn for the first to join and kept for the later ones. Its name
carries on the starting crowd's numbering, and no number is used twice. It is drawn from a stream of the crowd's own, so
a match in which nobody joins or leaves is the match it was.

No frame a join touches (its own and the two after) is over two 60 fps frames (33.4 ms), drawn or not.

Tests: `general/match_civilian_joins`, `general/match_civilian_joins_among_parked_vehicles`,
`ai/civilian/civilian_joiner_steps_round_a_car`, `ai/civilian/civilian_joined_flees`, `perf/match_civilians_come_and_go`,
`perf/civilian_join_drawn`.

**CV18. Leaving.** One civilian can be taken out of a match at once, whatever it is doing: walking, searching, running,
hiding, walking out or dead. Its hiding spot and any search under way are let go, it is off the crowd's list, and
nothing of it is left but the blood it shed. A dead one stays, listed, until it is taken out. Taking out one that has
left, or a character that is none of the crowd's, does nothing. No frame a leave touches is over 33.4 ms, as CV17's. A
civilian taken out is gone by the end of the frame it leaves in: a blow already under way (the rest of a burst, the
punch being told) may still land on it, post its hit and death, log it and shed blood; nothing counts them, and the
blood stays.

Tests: `ai/civilian/civilian_leaves_the_match`, `ai/civilian/civilian_leaves_in_earshot`,
`ai/civilian/civilian_leaves_on_the_shot`, `general/match_civilians_come_and_go`,
`vision/civilian_gone_before_the_view_looks`, `ai/civilian/civilian_leaves_at_the_worst_moments`,
`perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`.
