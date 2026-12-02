# Navigation: a world's nav state and its one teardown

Side file of `domain-navigation` (`SKILL.md`). Interface 9. Tests: `nav_state_ends_with_its_world`, `released_maps_forget_caches`, `on_map_gone_fires_once`.

Everything a world's maps carry is the `NavWorld`'s, as `NavWorld.state` (a `NavState`, `nav_state.gd`; null with nothing baked):

| Field | Holds |
|---|---|
| `planning` | The world's planning map: the `World3D`'s, never made or freed here. |
| `steering` | The steering map, made with the first steering region (`steering_map_for`). |
| `ring`, `ring_covered` | A district's planning ring map and the rect a query is answered from it in (`NavRing`). |
| `avoid` | The avoid maps, key to `{ map, region, version, baking, asked_frame }`, in the order made (the idle sweep walks it). |
| `awaiting` | A `NavReady`: the regions each map has yet to take in. |
| `snaps`, `routes` | A `NavSnaps` and a `NavRoutes`: what was learned of the maps. |

No static dictionary of the domain is keyed by a nav map. `NavState._owners` is the one static left: a weak index from a map's RID to the instance ids of the `NavWorld`s that own it (planning, steering, ring, each avoid map), no state. `NavState.of(map)` and `owner_of(map)` find a map's world through it: the newest **standing** one (its planning region in the tree), null for a map no world owns, which is answered uncached (`NavReady.plain`, `NavRoutes.plain`, a bare `NavPlan.closest`). `NavWorld.on(map)` answers for the planning map only; `NavWorld.state_holding(region)` reaches the state from the planning region. `NavRoutes.server_queries` stays a process-wide counter.

**One teardown**, `NavWorld._teardown()`, idempotent: the planning region leaving the tree or the `NavWorld` leaving it, whichever comes first, runs `NavState.teardown`:

1. frees the avoid, ring and steering maps (`NavMaps.release`, which is `free_rid`): the steering map lives until here, not until its last region leaves;
2. clears `awaiting`, `snaps` and `routes`, the planning map's memo included;
3. leaves the index;
4. calls what `NavBuilder.on_map_gone` registered, once (the same callable given twice fires once; none after the teardown).

The one release outside it is the avoid idle sweep: `avoid_map` frees an idle region and its exit has `NavState.release_avoid` free that one map, forget its memos and awaiting and leave the index (`district-tiles-and-avoid.md`).

**Two `NavWorld`s on one planning map** keep separate steering, ring, avoid maps, memos and awaiting. A query on the shared planning map goes to the newest standing nav, `ready(planning)` gates on that nav only, and when the newer leaves the older answers again. The older leaving first frees its own maps and memos and leaves the newer answering.
