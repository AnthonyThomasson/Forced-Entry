---
name: domain-character
description: Use when editing scenes/character/ (character.gd, player_controller.gd, Character*Config holders, character scenes) or working on how a character moves, holds a weapon, dies or is drawn.
---

# Character domain

Owns the player character, built so other character types can exist. It reads intent from a pluggable controller child (interface 7) and is the one pushable that is not led by a free 3D body: it integrates knockback into its own walk.

**Side files** (read the one your task touches):
- Posture, running and stamina, walking into furniture, the stun's effect on the walk → `movement.md`.
- Firing, reload and magazines, the raise against a wall, loadout, grenade reads, the stunned look and one-handed fire → `weapon.md`.
- Style, outfit, hit zones, armour in `health.take_hit`, weight → `wardrobe.md`.
- Hit points, the hittable surface and strike, armour, death, the blood origin → `health.md`.
- The body (skeleton, pose, rig, hands, punch, kick, legs, ragdoll fall, all pixel art) → `body.md`.
- Space on a door, a house door in reach, the scroll that turns it, a door in the way → `doors.md`.

**The twin.** `character_twin.gd` (`CharacterTwin`, a General `WalkerBody`, interface 29) is the character's 3D body in General's twin space, **the truth of where it stands (D13)**; the `Node2D` plan handle is its footprint, written from it. `movement.walk` moves it (`TwinSpace.walker_of`), a fighter's also masks checkpoint lines (31); a stand-up or a rise it would grow into a solid is refused (`posture.has_room_for`), read a body's pace with `TwinSpace.real_velocity_of`, never `get_real_velocity()`. Its height is the head top of `posture.pose()` (`BodyHeights`); the whole of it is `movement.md`. `movement.aim_height` / `weapon.aim_height()` say what a shot is aimed at (px up; `AIM_LEVEL`, `AIM_AUTO` = the torso of the body at the aim: interface 7), `character._hit_zone(height)` is `BodyHeights.zone_at` of `posture.pose()`.

## Components

The three verbs (control, animate, draw) live in separate files wired through the scene tree. Scene scripts carry no `class_name` except a typed component's. A draw file sits on its own child `Node2D`.

`character.gd` (control: state and physics, never draws) holds typed `RefCounted` components as public properties and steps them itself. Callers name the component; the body keeps no forwarders.

| Property | File | Owns |
|---|---|---|
| `health` | `character_health.gd` | the hit points (`current`, `maximum`, `is_dead`), the hittable contract (`get_surface`, `get_surface_at`, `take_hit`, `take_damage`, `take_blast`: interface 3, reached through `Hittable.of`), the zone and side a blow lands on, the armour in `take_hit`, the wound, `died`, `damage_taken()`, `blood_origin()` (see "Health and death") |
| `movement` | `character_movement.gd` | the controller's intent, running and stamina, knockback, the push slow |
| `posture` | `character_posture.gd` | how tall the body is: stance, the rise to fire, the headroom check, the drawn ease and fold (`movement.md`) |
| `use` | `character_use.gd` | what occupies the body: an interaction, a vehicle ride, its doors (`use.doors`: `doors.md`), the collision exceptions both leave |
| `inventory` | `character_inventory.gd` | items carried, the held slot |
| `weapon` | `character_weapon.gd` | using the held item: firing (and the pull kept during a rise), melee, the raise, recoil, muzzle and aim, each hand's stance |
| `weapon.ammo` | `character_ammo.gd` | magazines carried, the reload |
| `stun` | `character_stun.gd` | a grenade's flash and bang on the body |
| `anatomy` | `body/character_anatomy.gd` | the animate parts (pose, rig, hands, legs, kick, footsteps, ragdoll, damage count, wound, shadow): `body.md` |
| `wardrobe` | `character_wardrobe.gd` | a `Node` child (`Wardrobe` of `character_base.tscn`, found in `_enter_tree` before any child's `_ready`): style, look seed, rank and the `Outfit` worn; it steps nothing |

**`NavAnchor`** (`ai/npc.tscn`): a `Node3D` child of an NPC, no collider, never mirrored (nothing of the twin space or the render follows it), owned by the AI's `Locomotion` (`loco_agent.gd`), which keeps it at (x, 0, y) of the character's plan position every physics frame it is asked; it is the parent a `NavigationAgent3D` needs for its position (interface 9). The character itself holds no nav.

**`item_user`** (`character_item_user.gd`, `CharacterItemUser`, with its magazines in `character_item_magazines.gd`) is no component: it is the character as its items see it (Items' `ItemUser`, interface 6, ADR 0021), forwarding each call to the component that answers it. Every item call that takes a user gets `character.item_user`, never the body.

Also here: `character_footsteps.gd`, `character_push.gd` (the shared `shove`), `player_controller.gd`.

**Tuning:** one `class_name` static holder per topic (`grep -r "class_name Character.*Config" scenes/character`). In `character/`: `CharacterPostureConfig`, `CharacterPaceConfig`, `CharacterPushConfig`, `CharacterDoorConfig` (the reach for a door), `CharacterStunConfig`, `CharacterHitConfig`, `CharacterShadowConfig`, `CharacterArtConfig`, `CharacterStyleConfig`, `CharacterBodyConfig`, `CharacterStanceConfig`, `CharacterRagdollFallConfig`, `CharacterVisionConfig` (what the character sees by: `fov_degrees` 110, `view_distance` 2520, `awareness_radius` 48, the NPCs' default sight; the body's `sight()` hands them out as a dictionary, with `eye_height`, the px height of its eye in its posture (`BodyHeights`), which the Vision domain reads duck-typed to draw a view of any one character, interface 25). The body's own are in `body/` (`body.md`).

## Ordering

A parent's `_physics_process` runs before its children's, so the hands see the character's fresh `facing`. `_physics_step` pulls the controller's intent after `posture.tick`, `stun.update` and `inventory.tick` (so a due gun fires this frame), then `weapon.tick` (a pull kept from a rise, once risen), then the ride (`use.control`) overrides the intent, then `weapon.ammo.update`; a ride or an interaction holds the body (`use.hold_frame`), else the walk frame runs. `facing` is pointed at `movement.aim_point` each frame; the node is never rotated, so hand math stays in local space.

## Runtime shapes

The character is a plain `Node2D` plan handle with no shape; its 3D twin (`CharacterTwin`) is built in code and runs in `MOTION_MODE_FLOATING` (top-down): in grounded mode a body it walks "down" into would be ridden as a platform and lend the character its launch velocity.

## Health and death

`character.health` (`CharacterHealth`, ADR 0020) holds `current`, `maximum`, `is_dead`, `died`, the hittable surface and strike (`take_hit`, `take_damage`, `take_blast`, `get_surface`, `get_surface_at`: interface 3, reached through `Hittable.of`), the death and `blood_origin()`; the body keeps none of them. The whole of it, `_die` included: `health.md`.

## The body's shadow

A living character has no 2D occluder any more: the 3D render draws its shadow (`body-mesh.md`, `domain-lighting`). `health.is_dead` / `radius` are what the lighting reads (interface 20).

## Events a character posts

- `&"footfall"` from `character_footsteps.gd` (stepped by `anatomy.step` after the pose): `{ position, foot, speed, running, character, crouched }`. A landing is the foot's stride phase rising through cos 0, above `MIN_WALK` walk amount; none while an interaction holds the character or once dead. Audio voices it, the AI hears by it (`docs/hearing.md` H1), and the sole goes to the `BloodFootprints` child (Physics). Tests: `tests/physics/footprints_trail_test.gd`, `tests/audio/footstep_surface_sound_test.gd`, `tests/ai/perception/footsteps_heard_by_gait_test.gd`.
- `&"reload"` twice (`start`, `done`; `CharacterAmmo._post`). A reload cancelled by running, switching items, an interaction or death never posts `done`. Test: `tests/audio/reload_sound_test.gd`.
- `&"hit"` for a landed punch or kick (`_on_punched`, `_on_kicked`, `KICK_HAND`), with `attacker = self`, `outcome = &"punch"` and the victim's `material`, so a punch counts as an attack for AI hostility; also `hit_landed`.
- `&"death"` once as the body falls (`health._die`: `{ character, position }`).
- `&"stun"` from `stun.take` (`weapon.md`).

## Walking into furniture

`movement.walk`'s `_apply_pushes()` shoves each pushable the body slid into through `CharacterPush.shove(piece, dir, impulse, contact, speed)` (`contact`: the world point and, in z, its height), shared with the leg press (`body.md`). The impulse lands at the **contact point**, so a piece pushed near an end turns about a point near the far end. The shove is capped so the contact point is carried at no more than `speed × CharacterPushConfig.carry_factor` along the push, using the piece's effective mass at that point, so a turning end is never flung ahead of the walker. Another character (no `linear_velocity`) takes the shove uncapped. The slow-down (`slow_per_weight`, floor `slow_min`) applies at once and eases back at `slow_release`/s, so a lost-contact frame does not snap speed. Tests: `tests/character/walk_into_furniture_speed_test.gd`, `walk_into_sofa_turns_test.gd`.

## Riding a vehicle (interface 19, `docs/vehicles.md`)

`use` composes the Vehicles domain's `CharacterVehicleUse` (preloaded and added by `use.attach()` in `_ready`) and forwards its vehicle calls; `use.try_interact()` is the one entry for Space (`doors.md`; it acts on the chair, door or vehicle door nearest the mouse, ends an interaction in progress, gets out of a vehicle, and stands a crouched character up), `use.vehicle()`, `use.is_in_vehicle()`. While the ride lasts, `use.is_busy()` is true and `try_interact` / `interact_with` are refused.

The Vehicles domain poses the body with `use.set_ride_pose(at, toward, fold, step)`: the first pose cancels a reload and disables the collision shape (`set_deferred`); each pose sets position, `facing`, aim and the drawn height (`posture.fold`, which drops the cached rig). While riding, `inventory.current_item()` returns null (the item put away: nothing fires or draws in the hands) and `use.hold_frame` replaces the rest of the frame: no movement, knockback or push, stamina refilling, `anatomy.pose.update` with the ride's step as the motion and no stun look. `use.end_ride()` re-enables the shape.

**Clearing a body just left** (interfaces 8, 19). `use.keep_clear_of(body)` keeps the collision exception with an object an interaction's `move_to` put the character on, or a vehicle it rode, until the character's circle (+`CLEAR_MARGIN`, a 3D query) no longer overlaps it, checked once a physics frame (`use.restore_cleared()`); a freed body is forgotten. Going straight back calls `use.stop_clearing(body)`, so the exception stays.

## Scenes and groups

`character_base.tscn` is the bare character (body, shape, Hands, Wardrobe) with **no controller** and the one place that composition is declared. `ai/npc.tscn` inherits it (`domain-ai`; `npc_defender.tscn` and `npc_invader.tscn` override data only) and `main.tscn`'s `Player` instances it with `player_controller.gd`. A composer adds a `control()` child before the character enters the tree (`_find_controller()` runs at `_ready`); the Testing domain adds its puppet `ScriptedController`.

Every character joins the group `characters` in `_ready` (interface 7): how the AI's perception, `Explosion` and a vehicle find characters in the world. `faction` is exported (`&"player"` by default; the NPC presets set `&"household"` / `&"invader"`) and read by AI perception to tell allies from potential hostiles; a write emits `faction_changed`: the twin re-masks its walk (31).

**Interfaces:** 3 (hittable: `health`), 4 (Physics), 5 (pushable), 6 (Items ↔ Character), 7 (Character ↔ Controller), 8 (Interaction), 10 (EventBus), 11 (`PhysicsLayers`, `ViewLayers`, `SeenArea`), 12 (Art; the 3D body mesh, `body-mesh.md`, and the 2D art it wears, `body-textures.md`), 27 (the 3D mirror), 15 (`GameLog`), 18 (`stun.view()`, read off `Sound.focus`), 19 (Vehicle), 24 (the door contract, `use.doors`), 20 (`health.is_dead` / `radius` read by the lighting), 25 (`sight()`, `facing`, `health.died` read by the Vision domain).
