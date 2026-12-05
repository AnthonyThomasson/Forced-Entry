# The character's health component

**Context.** ADR 0004 split the character body into typed components but kept the contracts that name the body on it: the
hit points (`health`, `max_health`, `is_dead`, `died`), the hittable contract (`get_surface`, `get_surface_at`, `take_hit`,
`take_damage`), the hit zone and side, the wound, the armour, death (`_die`), `damage_taken()` and `blood_origin()`. That
was about 45 % of `character.gd`: hit handling, armour and death, one topic held in the body beside its state, and the one
topic of the body that no other component owned. Every striker reached a character by duck-typing the body
(`body.take_hit(hit)`), so the contract looked like a body's.

**Decision.** The topic is a typed component, `character.health` (`CharacterHealth`, a `class_name` `RefCounted`, built once
like `movement` and `inventory`: `scenes/character/character_health.gd`). It holds `current` (was `health`), `maximum` (was
`max_health`; default 50), `is_dead`, the signal `died`, `take_hit(hit)`, `take_damage(amount)`, `get_surface()`,
`get_surface_at(height, direction)`, the private hit zone and side, wound, damage and death, `damage_taken()` and
`blood_origin()`. Behaviour is unchanged: the same damage, armour, wound, blood, ragdoll fall, item drop, `&"death"` event
and `died` emission, in the same order. The body sets `current` to `maximum` when it is ready; a test sets the prop as
`"health:maximum"`. The body has none of the moved members and no forwarders; callers name the component
(`c.health.is_dead`, `c.health.died.connect(...)`).

The hittable contract (interface 3) holds through a General static, `Hittable.of(body: Object) -> Object`: the body's
`health` when that is an object with a `take_hit` (duck-typed: General names no Character class, so there is no
General to Character edge), else the body itself. Every striker
reaches what it strikes through it: the projectile, `Explosion`, a vehicle's contacts, the melee strikes and a door's
`take_damage`. An object, a wall, a door and a vehicle still implement the contract on themselves, and a body with no
`health` is struck as before. A duck-typed check on an arbitrary node reads `"health" in node and node.health.is_dead`.

**Consequences.** `character.gd` is a body again: its state, its step and the contracts that are about the body itself
(`apply_impulse`, `blast_push`, `take_stun`, `get_mass`, `hit_landed`, `report_shot`, `world_root`, `sight`). *(Amended by #311: `take_stun` and `blast_push`
are gone in favour of `health.take_blast` and `stun.take`.)* Both files
stay within gdstyle's caps. A reader of "is it dead" has one place to look, and a test names `health:maximum` the way it
names `movement:aim_point`. One more indirection per read (`c.health.is_dead` for `c.is_dead`) and one `Hittable.of` per
strike. A character's `died` is now a signal of a `RefCounted`, so an observer connects to
`health.died`, and a thing with no `health` (a test double) gives a `health` of its own to be watched. `Hittable` joins
General's shared rules (interface 11).

**Considered options.**

- **Logic only in the component, the contract still on the body** (`take_hit` on the body forwarding to `health`):
  rejected. ADR 0004 already rejects forwarders, and two names for the strike is two places to keep in step; the point was
  the body's surface, not the logic's size.
- **An inline duck-type in each striker** (`body.get("health")` with a fallback to the body, repeated in the projectile,
  `Explosion`, the vehicle and the melee): rejected. Five copies of one rule drift; a static in General is one place, and
  the strikers already depend on General.
- **A contract on the body, forwarded on demand** (the body answers `take_hit` by asking its `health`): rejected for the
  same reason as the forwarders, and it keeps the body's public methods over the cap.
- **`Hittable.of` returning the body's contract through a separate interface class:** rejected. The contract is duck-typed
  everywhere else (objects, walls, doors, vehicles); a class to inherit would make every one of them subclass it.
- **`health` and `max_health` kept as the names, on the component** (`c.health.health`): rejected. `current` and `maximum`
  read as a pair, and `health.health` stutters.
