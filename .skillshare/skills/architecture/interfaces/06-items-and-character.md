6. **Items ↔ Character**
   `Item` (`items/item.gd`): `display_name`, `reach`, `hand_stance(hand) -> StringName` (a `CharacterStanceConfig.stances` name; the
   character overrides it running (`run`) and blind (`eyes`, a gun's `one_hand`, G13)), `primary(user)` (F), `secondary(user) -> bool` (LMB; true = a round left; a `user` is an `ItemUser`, below), `tick(delta)` (every carried item, each frame), `can_fire()` / `fire_interval()` (a gun's ready state, time between rounds), `is_automatic()`, `weapon_hand()`, `muzzle_ahead()` (negative = `CharacterStanceConfig.muzzle_ahead`), `raises_at_contact()` / `raised_stance(hand)` (a long gun's barrel at a wall: held), `gun_id()` (`GunConfig` id, `&""` for a non-gun), `round_power()` (1 for a non-gun; the `reload` event reads both), `is_gun()`, `takes_ammo()` (a gun, loaded or not), `is_depleted()` (counted, none left; a holder asks these, never probes), `drop(user, velocity) -> Node2D` (on the user's death: a gun leaves a skidding `DroppedItem` whose
   `DroppedItem.item` is that item, the default nothing). A `DroppedItem` and a `ThrownGrenade` give the 3D mirror (`ItemMeshes`) their `item`, `altitude()`, `heading()`, `flipped()` (a `DroppedItem`) and the signal `shifted`.

   Typed parts (ADR 0005), each built once with the item, a base the kind subclasses:
   - **`strike`** (`ItemStrike`): the melee geometry the hands read (`ahead`, `turn`, `short`, `support_gap`, `tempo`, `hand`).
   - **`art`** (`ItemArt`; `GunArt`, `GrenadeArt`, `SpoonArt`): `style` (below), `prepaint()`, the 3D render's `held_mesh() -> Mesh` (`GunMesh` / `GrenadeMesh`; null: none) `held_texture()` / `held_rect()`, `dropped_mesh(flipped)`, `dropped_texture(flipped)`, `dropped_rect()`, `held_aim(user)`, `held_lift(user)`.
   - **`ammo`** (`ItemAmmo`; `GunAmmo`): `rounds_loaded()` / `capacity()` (-1 = no ammo), `reload_time()`, `can_reload(user)`,
     `finish_reload(user)`; the `reloading` flag the character sets; a gun's loaded `magazine`.

   **Registry.** `ItemRegistry.create(id, rounds, magazine)` makes the item of a slot id (a grenade: `rounds` of them). Slot ids `UNARMED_SLOT`, `FISTS_SLOT`, `KEY_SLOT`, `STUN_SLOT` 7, `FRAG_SLOT` 8 (plus the gun slots). Readers: the AI (`FISTS_SLOT`,
   the grenade slots), an interaction's `requires_item`, the command menu (a teammate's `inventory.item_count(...)`), the detail card
   (`LoadoutConfig.grenade_options()`). Also `default_inventory()`, `inventory_for(slots, rounds, magazine, grenades, style := &"police")`
   (`grenades` = slot -> count, `style` stamped on every item made), `create_magazines(type_ids)` (full `Magazine`s: the character's spare
   store), `random_gun_slot(rng)`, `loadout_for(gun_slot, stuns, frags)`, `spares_for(gun_slot)`.

   **Grenades** (`docs/grenades.md`) are `Item`s: a *count* carried (`Item.uses_left()`, -1 = unlimited; `Item.is_throwable()`). `Item.throw_stats() -> Dictionary` is `{ kind, max_range, danger_radius, fuse, flash_cover_reach, max_blind }`
   for a grenade (`GrenadeConfig.stats_of(kind, source := {})`: the kind's own row without `source`), `{}` otherwise;
   `ThrownGrenade.throw_stats()` answers so for a live one, and the AI's perception calls `GrenadeConfig.stats_of` for a
   grenade nobody holds (an entry's throw, `docs/leadership.md` LD15). `secondary` throws after a
   `windup` in the `throw` stance (`GrenadeItem` posts `&"throw"`) a `ThrownGrenade` (group `live_grenades`: `kind`, `fuse_left()`, `throw_stats()`, `thrower`, `item`); it flies in the twin space (29) and posts `&"grenade"`.
   `GrenadeThrow.thrower` is an `ItemUser` (null: nobody), the live node's `thrower` its `body()`.
   `GrenadeArc.plan(course: GrenadeCourse) -> GrenadeLaunch` is the one arc planner of the human's and the AI's throw; `GrenadeArc.clear(course) -> bool` its question.

   **`LoadoutConfig`** (static) is what `MatchBuilder.arm` (interface 23) hands a character: `options()` (setup-window rows: `RANDOM`, then every gun with its magazines), `grenade_options()` (`{ id, label, slot, max }`; a loadout names counts `stuns` /
   `frags`, 0..3), `grenade_counts(loadout)`, `outfit_options()` (`[{ slot, label, choices: [{ id, label }] }]`; a "None" choice `id` `&""`
   first where a slot may be empty; the vest choice holding plates is marked `plates: true`, each plate row `plate: true`),
   `normalize(loadout)` (a `{ weapon, magazine, spares, stuns, frags, outfit }` dict made valid: a missing or unfitting outfit id takes
   `default_outfit`'s, plates clear unless the vest holds them), `apply(character, loadout, rng, style := {}) -> gun id` (arms through
   `Character.inventory.set_loadout`, dresses through `Character.wardrobe.outfit.set_ids`; `style`, looks only: `look` / `seed` / `rank`
   go to `Character.wardrobe.set_style` (absent = style left as is) and `weapon` to `set_loadout` (absent = `police`)), `random(rng)`, `random_outfit(rng)`.

   **Weapon style.** Every item's `art.style` (`&"police"` invaders, `&"scrap"` / `&"pipe"` defenders; default `police`): how it is drawn,
   never what it does. A gun or grenade draws its row's `looks` entry for the style (`GunConfig.look(gun, style)` /
   `GrenadeConfig.look(kind, style)`; none: `default_style`'s), held, dropped and thrown (a thrown
   grenade: its thrower's item's style).

   **Outfits** (`docs/outfits.md`). `OutfitConfig` (static): garment and plate rows, a garment's `looks` per character style
   (`zenitex`, `trauma`, `merc`, `borg`; `default_style` for a style it has no row for), `GARMENT_SLOTS` / `PLATE_SLOTS` (String keys
   `head body vest pants feet front_plate back_plate`), `choices(slot)`, `fits(slot, id)`, `name_of(slot, id)`. `Outfit` (`RefCounted`, one character's worn set): `set_ids(ids)`, `ids()`, `worn(slot)`, `condition(slot)`, `layer(zone, side)` (the armour a round
   meets: `{}` or `{ stop_power, penetration, material, color, blunt, reduction, blast, plate }`), `wear(zone, side, damage)`, `weight()`,
   `look(style)`, `view()` (for the UI) and `revision` (bumped by every change).

   **`ItemUser`** (`items/item_user.gd`, ADR 0021) is all an item, its parts and `GrenadeArc` call on their user; inert in the base; a
   character passes `character.item_user` (`CharacterItemUser`). `body() -> Node2D` (its node, credited with rounds and throws; null once
   freed), `world_root()`, `body_facing()`, `pose()`, `is_dead()`, `held_item()`, `report_shot(target, damage)`, `punch(hand)`,
   `punch_amount(hand)` (0..1), `hand_world(hand)`, `weapon_facing()` (drawn, trailing the aim), `raise_amount()` (0..1),
   `recoil(hand, strength := 1.0)`, `one_handed()`, `muzzle_origin(hand)`, `muzzle_height()`, `shot_direction(hand)` (zeroed, swayed),
   `aim_target()`, `aim_height()`, `aim_sway_lift()` (rad, stun); `magazines` (`ItemUserMagazines`, a reload's): `best_magazine(gun)`,
   `take_magazine(gun)`, `stow_magazine(m)`.

   **Guns.** Every firearm is a `GunItem` (`items/gun.gd`) built by gun id and tuned by its `GunConfig` row; `PistolItem` / `SmgItem` /
   `RifleItem` only name their row. A `Magazine` (an `Item`, types in `MagazineConfig`, each tied to one `gun`) is carried,
   never held; a gun loads one. Items reach the Projectile System in two places: a gun fires
   `ProjectileSpawner.spawn(position, direction, parent, shot: Shot = null) -> Node` (`Shot`, `projectile/shot.gd`: `shooter`,
   `item_damage`, `damage` (-1 = base + `item_damage`), `muzzle_speed`, `penetration`, `max_range`, `strikes_shooter`; null = defaults;
   the round's `hit(body, damage)` goes to its user's `report_shot`) and ejects a case through
   `CasingSpawner.spawn(position, direction, parent, height := -1.0) -> Node` (`height` px up; < 0 standing); a `ThrownGrenade`, its fuse out, calls `Explosion.frag` / `Explosion.stun` `(at, world, source, spec, altitude)`, `spec` the `BlastSpec` (`projectile/blast_spec.gd`) `GrenadeConfig.blast_spec(kind)` made at the throw: `blast` (`radius, kill_radius, damage, impulse, max_speed`), `fragments` (`count, damage, speed, max_range, penetration, flatness`), `flash` (`radius, full, max_blind, cover_reach`), `bang` (`radius, max_deaf, wall_factor, point_blank, point_blank_damage`).
