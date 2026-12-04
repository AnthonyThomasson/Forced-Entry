# A typed item user: the base in Items, the adapter in Character

**Context.** Guns, grenades, fists, their ammo and art took their user as a `Node2D` (or `Object`) and called 22 members
on five of the character's components through it (`user.weapon.muzzle_origin`, `user.anatomy.hands.punch`,
`user.posture.pose`, ...). Nothing typed said what an item needs of its holder: the list was prose in `item.gd` and
interface 6, a rename in Character broke Items only when that line ran, and `GrenadeArc` probed with
`has_method(&"world_root")`. In the other direction, Character told item kinds apart by probing for a gun id or a
capacity. ADR 0005 hands an item part its user on each call, so the user is what needed a type.

**Decision.** Items owns the contract as a class: `ItemUser` (`scenes/items/item_user.gd`, a `class_name` `RefCounted`
with one inert virtual per call) is the only thing an item calls on its user. The reload's three calls are a typed part,
`ItemUser.magazines` (`ItemUserMagazines`), which keeps `ItemUser` within gdstyle's 20 public methods. Character
implements it as an adapter in its own domain: `CharacterItemUser` and `CharacterItemMagazines` forward to the
components, and the character holds one as `character.item_user` and passes it to `primary`, `secondary`, `drop`,
`ammo.can_reload`, `ammo.finish_reload`, `art.held_aim` and `art.held_lift`. `body()` answers the user's node, for what
must be a node: a shot's shooter, the `attacker` of an event, `ThrownGrenade.thrower` (the AI reads it as before) and the
twin a throw passes. `GrenadeThrow.thrower` is the `ItemUser`. The body's `facing` and the drawn weapon's stay two
calls, `body_facing()` and `weapon_facing()`. The names say what the item asks, not which component answers
(`weapon.kick` → `recoil`, `weapon.raise` → `raise_amount`). `Item` gains `is_gun()`, `takes_ammo()` and
`is_depleted()`, which Character asks instead of probing. Behaviour is unchanged.

**Consequences.** What an item needs of a holder is one file, and an item's calls on it are checked by the engine; the
static edge stays Character → Items. The adapter's own forwards (`character_item_user.gd`,
`character_item_magazines.gd`) go through an untyped `character` node, so a rename in Character still fails only when that
forward runs. A new need is a virtual on `ItemUser` and a forward in the adapter; the base is at gdstyle's cap, so a new
group of calls is another part. Each character holds two more small objects, and each call is one more hop. A winding-up
grenade holds its `ItemUser`, which holds the character's node and no item, so nothing cycles; `body()` answers null
once the node is freed. Another holder of items (a turret, a new character type) subclasses `ItemUser` and overrides
what it can answer.

**Considered options.**

- **The user stays a node, typed by a `class_name` on the character:** rejected. Items would name a Character class,
  closing a cycle with the Character → Items edge, and any other holder would have to be a character.
- **`character.gd` itself extends the contract:** rejected. GDScript has one base class and the character is a `Node2D`;
  22 forwarders on the body is what ADR 0004 rejected.
- **The components handed to the item** (`primary(weapon, hands)`): rejected. Items would name five Character classes,
  and each call site would pick its own subset.
- **The base in General:** rejected. Only Items calls it, and its types (`Item`, `Magazine`) are Items'.
- **One flat class with the magazine calls on it:** rejected. It would pass 20 public methods.
