# Hearing

What an NPC hears and what it makes of it. The tests named under each behaviour assert this document.

Gunfire heard, a grenade coming down and the team radio are older senses with their own homes (`docs/grenades.md` G15, G16 and the
`domain-ai` (`perception.md`)); this document holds footsteps. The pieces: `character_footsteps.gd` (the `footfall` event),
`goal_controller.gd` (the intake), the NPC's `tuning.senses` (the hearing ranges), `agent_perception.gd` and its `hearing` part (`perception_hearing.gd`: `process_footfall`, the `heard_footsteps` memory) and
`snapshot_options.gd` / `snapshot_sections.gd` (how it is worded for Von). See `domain-character` and `domain-ai` (`perception.md`, `snapshot.md`).

## Behaviours

**H1. Footsteps heard.** Every time a character's foot lands it posts a `footfall` event that says whose step it is (`character`) and
its gait (`running`, `crouched`). An NPC hears the steps of a character not of its own faction, through walls, out to a range set by
the gait:

| gait | heard within | tunable (`tuning.senses`) |
|---|---|---|
| walking | 250 px | `hear_walk` |
| running | 450 px | `hear_run` |
| crouched | 100 px | `hear_crouch` |

(Running wins over walking; a crouched body cannot run.) Its own side's steps it never takes for anyone's: the walker's `faction` is how
it knows its own team, as a person knows the sound of the squad around them. A civilian's steps (faction `civilian`) are no
one's to follow either: nothing is remembered of them. A character it can see right now is no news. A deafened
NPC (`docs/grenades.md` G15) hears none.

Tests: `ai/civilian/civilian_footsteps_no_lead`.

A heard step is remembered as `heard_footsteps` (`{ pos }`, one per walker, the latest step standing for it, kept `tuning.memory.lead_ttl`, 20 s;
`debug_memory()["footsteps"]`, `[{ pos, age }]` like `gunfire`). It is used three ways:
- an **INVESTIGATE lead**, like gunfire: "footsteps heard to the west, in the kitchen — just now — short route";
- a line of the awareness section while no hostile is known: "Footsteps heard to the west, in the kitchen, just now.";
- a reason to **suspect the room** it came from (`docs/grenades.md` G18): a doorway into it reads "footsteps heard there", and a stack
  that carries a stun takes STUN ENTRY into it; while a stun is in the stack, footsteps in a room a doorway leads into are not a lead.

A heard lead's route (how far the walk to it is, and the point the lead snaps to) is kept for the belief window, 0.5 s (`belief_redecide_interval`), per
pair of ends, so the decisions made inside one window do not walk it again; a door that turns, falls or comes up and a re-bake that lands drop it, and the
window's end drops it whatever happened. Which lead an investigator picks does not change (`ai/perception/lead_route_memo_matches_plain`).

Tests: `ai/perception/footsteps_heard_by_gait` (scripted: walk, run and crouch in and out of range through a wall, an ally unheard),
`ai/investigate/footsteps_lead` (recorded Von: a defender hears an invader in the next room and investigates),
`ai/grenade/stun_entry_footsteps_heard` (recorded Von: the stack bangs the room the steps came from),
`ai/civilian/civilian_footsteps_no_lead` (scripted: a civilian's steps are not remembered).

## Numbers

The ranges are this game's own, set for scale: a walk is heard about a room away, a run farther, a crouched step only by someone right
beside the wall. Nothing here is drawn from a published source.

## Not modelled

The floor under the step (carpet as loud as tile), a step heard louder or softer by distance within the range, which way a walker is
going, a defender reacting to a stack at its door beyond investigating the steps (issue #51, out of scope; in part since #128: an
INVESTIGATE callout radios where the steps were heard, `lead_pos`, and on steps outside its AI leader's room a defenders' squad orders its
crew to ambush the doorway an attack from there comes through, `docs/leadership.md` LD29; a defender with no squad still only
investigates them), and the human's own
hearing (the Audio domain plays every step to the player).
