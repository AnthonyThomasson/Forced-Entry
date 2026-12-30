3. **Objects/Character/Vehicles ↔ strikers: the "hittable" contract**
   Every world object (furniture **and** walls), a character's **`health` component** (`CharacterHealth`, `character.health`) and
   `vehicle.gd` implement it, as do a checkpoint's arm and gate (`CheckpointPart`: metal no round punches through, seen through;
   a hit throws debris and nothing else, and it takes no blast, blow or shove); the character body itself does not (ADR 0020). A striker reaches what it strikes through General's
   `Hittable.of(body: Object) -> Object` (11): the body's `health` when that is an object with a `take_hit` (a character's
   `CharacterHealth`; duck-typed, so General names no Character class), else the body itself, and calls the contract on what it answers (`Hittable.of(c).take_hit(hit)`). The projectile,
   `Explosion`, a vehicle's contacts, the melee strikes and a house door's `take_damage` all go through it; an object, wall, door or vehicle
   answers itself. Below, "the body" is whatever `Hittable.of` answers.
   - `get_surface() -> Dictionary` → `{ penetration, material, color }`. A bullet reads `penetration`, `material`
     and `color`: what it strikes is decided by where its 3D line meets the body's twin (`TwinSpace.owner_of` maps the twin it hits
     to the body that answers here: `docs/cover-and-stance.md`). What a body covers is its real shape in the twin
     space (`PieceHeights`, interface 28; a character's posture heights, `BodyHeights`, interface 11): there is no coverage number.
   - `take_hit(hit: HitInfo) -> void`.
   - `take_blast(hit: BlastHit) -> void` (all but a wall): what one grenade burst does to the body, which decides it and answers
     on the packet. `BlastHit` (`physics/blast_hit.gd`): `strike` (a `HitInfo` with `speed_factor` 0 and `height` −1; null without
     damage), `impulse` (the shove before the body's cap: the grenade's `blast.impulse` with distance fall-off; 0 from a stun),
     `max_speed` (the cap: the body's mass × it), `blind` (s, before facing), `deaf` (s), `damage` (point blank), `from` (burst plan
     point), `height` (the burst's, px up), `away` (unit), `source` (thrower or null), and the out fields the body sets: `struck` (it
     took the strike) and `shoved` (a thing the shove set moving, which the fragments outrun). A piece, a door and a vehicle answer
     with `hit.strike_and_shove(self)`: `take_hit`, then `Knockback.push` capped by `get_mass()` at `height` (5). A character's
     `health`, dead: no strike, stun or damage, and the shove throws its ragdoll; alive, in order: strike, shove (a knockback, or
     its ragdoll if the strike killed it), `stun.take` (`blind` × `stun.flash_share(from)`: ×1 facing, ×0.6 side-on, ×0.25 back
     to it), `damage`.
   - optionally `get_surface_at(height, direction) -> Dictionary` (the character's `health`, where its armour lies, `docs/outfits.md`): the surface
     a round at that height along that direction meets: `get_surface()`, or over armour that surface with the armour's `penetration`,
     `material`, `color` plus `stop_power` (a round whose power × speed factor is below it is stopped) and `inner_material` (what a
     round that beats it strikes: flesh). The projectile asks it before `get_surface()` when it exists.
   - optionally `get_surface_at_point(height, point) -> Dictionary` (a piece's `EnvironmentObject`, only a hollow shop piece: a fridge or
     a snack machine's glass front, `docs/stacked-items.md` SI16): the surface a round at `height` over the plan `point` meets, the glass's
     `{ penetration, material, color }`, else `get_surface()` (`{}` of its own where it has no part to tell). The glass still blocks sight
     as the solid piece did (`get_surface()` is opaque).
   - an object also carries `object_name` (display name), which the AI's wording reads.

   `HitInfo` (`physics/hit_info.gd`): `position, normal, direction, damage, speed_factor, penetrated, source`, `has_exit` /
   `exit_position` / `exit_normal` (where a penetrating bullet left the body), `blood` (0..1, blood a bullet carries onto the next
   surface), `height` (px above the floor the striker met the body at, real: it picks a character's hit zone by the posture's `BodyHeights` bands; −1 = none: a blast strikes the whole body) and `spray_direction()`.

   The projectile decides the ballistic outcome, then hands the struck body a `HitInfo`; the body decides what a hit *does to it*: an
   object spawns debris (interface 4), a wall is dented and a piece counts the damage and darkens (`Deformable`); a character counts the
   damage, throws debris (blood, or its armour's chips when armour stops the round) and bleeds (`BloodWound`); a vehicle is dented
   (`Deformation`), throws debris, is shoved at the hit (`Physics.impact_impulse`) and is never destroyed. A round that meets a `stop_power` and does not beat it is blocked; one that beats it always penetrates, so on an
   armoured body `penetrated == false` reads "stopped by the armour" (only the armour's blunt share lands, no wound).

   The projectile strikes with `take_hit`; a grenade's `Explosion` (Projectile System) with one `take_blast` per body it reaches.
   A melee punch or kick shoves through the pushable contract, deals damage through `take_damage(amount)` (the
   character's plain damage entry, `character.health.take_damage`, no `HitInfo`; tests wound with it too), or through the optional `take_blow(kind, amount, impulse, height := -1.0)`
   (`kind` `&"punch"` or `&"kick"`, `MeleeBlow.kind`; `height` the strike's real height in px, -1 unknown) on a body that has it (a `Door`), does **not** deform, and reads `get_surface()` only for the
   struck `material` it posts.

   A world `Door` (interface 24) implements it too: `get_surface()` is its material's `penetration` (the door is a full-height wall in the twin space) and, for the
   glass-panel door only, `transparent: true` (sight looks through a `transparent` surface: `SightRay`, which the AI's
   `AgentVision` and Vision's cone both use). A door's `transparent` is fixed at spawn: Vision
   caches it for the piece's life (a piece's sight height is its twin's top, 28, 29). It takes `take_hit` for a round or a blast's strike (`speed_factor` 0, no height) and `take_blow` for
   a punch or a kick (`take_damage`: a punch).

   A frag's `Explosion` reaches what its shape query finds that answers `take_blast` (never a wall) and the fallen of the group
   `characters` (7; `Hittable.is_down`, 11); a stun hands one `BlastHit` to every standing (not `is_down`) character of that group in range. Of a body it
   calls only `take_blast` and, for the `&"hit"` it posts when `struck`, `get_surface()` (both on `Hittable.of`): the sanctioned
   surface.
   Its cover rule (G7, `docs/grenades.md`) is two read-only line queries the AI's perception asks of a grenade (a live one, its own
   throw, or the frag or stun an entry may throw in, `docs/leadership.md` LD15), so the AI keeps no copy:
   `Explosion.shields(space, burst: Vector3, p, cover: CoverRule) -> bool` (`CoverRule`, `projectile/cover_rule.gd`: `posture` := `BodyHeights.STAND`,
   `cover_reach` := INF; whether the real 3D line from `burst` (`PlanSpace.lift(landing, altitude + Explosion.BURST_CENTRE)`) to every sight point of a body of that posture at `p`
   meets a wall, a door, a vehicle or a piece of furniture; a finite `cover_reach` = a stun's flash, the line to the eye only, counts a piece only when `p` is within that many px of the face of it
   nearest `p`) and `Explosion.first_stop(space, burst: Vector3, to: Vector2, posture) -> Dictionary` (the first thing on the line to that posture's chest that stops it, as its ray hit with
   a plan `position`, or `{}`). `space` is the twin space (`PhysicsDirectSpaceState3D`, `TwinSpace.space_of(node)`); null (no twin space) shields nothing and stops nothing.
