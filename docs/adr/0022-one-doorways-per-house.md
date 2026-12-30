# One Doorways per house, handed out, typed and read-only

**Context.** A doorway's geometry was `AgentEntry`, built by every NPC, every squad and the human's stack over the
house's openings and rooms, answering a dictionary of some thirty keys that callers read by name. It and the stack code
preloaded each other. What was costly to work out was shared through static stores keyed by navigation map and tunables,
with a store of its own for ambush rankings and another for the sets of bodies walks are carved round, each dropped by a
hook on the map's end; every NPC laid each doorway's view again. A corner was tagged hard from the eye of whichever NPC
asked first.

**Decision** (#319). `MatchBuilder.stage` builds one `Doorways` per staged house, on its openings and rooms, fixed for
its life. The match handle holds it and every NPC, squad and human stack is handed it; a world with no house gets an
empty one and nothing looks one up. Everything worked out of the house is kept on it, only on a baked map, and dies with
the match: the ways in, each doorway's view area, the ambush rankings and the body sets. `geometry(id, into)` returns a
typed `DoorwayGeometry` holding a `StackGround`, both read-only, or null. The stack code reads the doorway code and
never the other way, and so does an NPC's walk round the views (`AgentDoorViews`, which keeps only what is that NPC's).
Corners, defend spots and ambush posts are judged from a standing eye with no viewer. The tunables a way in is laid from
are a static holder, `DoorwayConfig` (ADR 0003), the same for everyone.

This amends ADR 0006 (the per-NPC topic `entry_geometry` is gone) and ADR 0007 (`AgentEntry` is `Doorways`, built once
a house; `EntryLayouts` is gone).

**Consequences.** A way in, a view and a ranking are paid for once a match, and no state outlives it, so a test world
starts clean. What one NPC is answered every NPC is: no per-NPC geometry, and a house whose doorways or rooms changed
would need a new object. A view area is fixed by how the doors stand when the house first asks for it (a door's leaf
stops a view's rays), where each NPC laid its own at its own first ask. The one static left is a count that keeps
avoid-map keys apart between two `Doorways` on one map.

**Considered options.**

- **A node looked up by world**, as `NavWorld` is: rejected. Whoever needs the doorways is built by the composition root,
  which can hand them in; a lookup hides the dependency and lets a test reach a house it did not build.
- **Per-NPC tunables with a keyed cache**, as before: rejected. No preset, test or switch gave one NPC a different
  value, and the key is what forced the cache to be static.
- **The first asker's eye**: rejected. A corner's tag and an ambush post then depend on who asked first and whether it
  was crouched or blind, so one house gives different answers in two runs.
