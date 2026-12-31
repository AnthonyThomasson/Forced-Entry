5. **"Pushable" contract** — anything shoveable exposes `apply_impulse(v, at = Vector2.ZERO)` + `get_mass()`; `at` is the contact offset from
   the piece's origin (world orientation; omitted = a central shove).
   - Furniture is a plain `Node2D` plan handle (no 2D body): it has `apply_impulse(v, at)` / `get_mass()`, and its `apply_impulse` is a
     no-op. The character's `apply_impulse` ignores `at` and integrates knockback into locomotion. Once the twin space has taken a free
     piece over (interface 29), the piece is led by a free 3D body (`PieceBody`), which an off-centre shove turns (an anchored or hung
     piece, decor and a world with no twin space have none: nothing moves them), so **a
     pusher goes through `Knockback.push(body, impulse, at = Vector2.ZERO, height = -1.0)`**: `height` is px above the floor (-1: the
     body's centre), the real point of the blow (a bullet's `HitInfo.height`, a blast's burst height, a fist's, a foot's, the hip of a
     walking push: `BodyHeights.contact(part, posture)`), so a tall thin piece struck high tips and a low heavy one slides. A pusher that is carrying a piece along (a walking
     push, a leg press: `CharacterPush.shove(piece, dir, impulse, contact: Vector3, speed)`, `contact.z` the height) is clamped to the
     piece's centre height, so it slides it and never flips it; a blow is not. `Knockback.push` falls back to `apply_impulse(v, at)`
     for a pushable with no leader.
   - A character is a 3D leader too (interface 29, `CharacterTwin`): its walk pushes what the 3D body slid into at hip height, and its
     punch, kick, shoves and leg press are cast and struck in the twin space at their real heights (`BodyHeights.contact`: hip, fist,
     knee, leg, ankle; a kick lands at the shin, its column the height give or take its radius; a punch reaches from the ankle up to the fist), so a blow at a free piece reaches
     its `PieceBody` through `Knockback.push` at the point and height struck: a fist high on a tall thin piece tips it, a foot low on it slides it.
   - Pushers: furniture→character contact transfers, bullet impacts, a grenade's burst (`take_blast`, 3: central, at the burst's height, capped by `get_mass()`), the character's punch, kick, leg press
     and walking push (each at its contact point).
   - A vehicle (`vehicle.gd`, the 2D footprint of a free 3D body on its suspension, `VehicleBody`: `TwinSpace.leader_of`) is pushable through `Knockback.push` like a led
     piece (a bullet shoves it at the hit, at its height; a blow turns it about up, slides it and at most rocks it within its tilt cap, `docs/vehicles.md` V10); its
     `apply_impulse(v, at)` is a no-op, `get_mass()` is its kind row's mass, and `linear_velocity`, `angular_velocity` and `sleeping`
     on the 2D vehicle answer through its 3D body. It shoves free furniture as two free 3D bodies (the
     engine solves them) plus the bumper's blow through `Knockback.push` at the bumper's height (`VehicleContacts`), so a tall thin piece goes over and a low heavy one slides; a character it strikes
     through the character's `apply_impulse` (interface 19), judged by shape queries (never the engine's contact events).
   - To carry a piece at walking pace instead of launching it, a capping pusher (`CharacterPush`) caps its shove by the pushable's
     `get_mass()` and four reads off its leader (`TwinSpace.leader_of`, a General `LedBody`, 29), typed:
     `plan_velocity() -> Vector2` (px/s), `plan_spin() -> float` (rad/s about up, clockwise on the plan positive),
     `inverse_yaw_inertia() -> float` (the inverse of its moment of inertia about up; 0 before the body is in the world) and
     `centre_height() -> float` (the centre of mass, px above the floor: the highest a carried push lands). A pushable `leader_of` returns null for
     (a character, an anchored piece, a standing door) is shoved uncapped.
   - A world `Door` (interface 24) is a driven body: a shut door is never moved by a shove; an ajar or open one is turned about its hinge
     away from the shover (`docs/doors.md` DR10), so no pusher caps it. A walking push and a punch never count against a latch.
