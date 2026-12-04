class_name BlastSpec
extends RefCounted
## What one grenade's burst does (Projectile System), in four parts: a frag fills `blast` and
## `fragments`, a stun `flash` and `bang` (docs/grenades.md G7, G8, G11, G12). The typed packet
## `Explosion.frag` / `Explosion.stun` take, as a bullet takes a `Shot`; Items fills it
## (`GrenadeConfig.blast_spec`). A new one does nothing: a part left alone reaches nobody and throws
## no fragment.

## The frag's blast.
var blast := Blast.new()
## The frag's fragments.
var fragments := Fragments.new()
## The stun's flash, by sight.
var flash := Flash.new()
## The stun's bang, by range.
var bang := Bang.new()


## The blast: damage and shove with distance.
class Blast:
	extends RefCounted

	## How far (px) it reaches, to a body's centre.
	var radius := 0.0
	## Inside this (px) the damage is full; beyond it falls linearly to 0 at `radius`.
	var kill_radius := 0.0
	## The full damage.
	var damage := 0.0
	## The shove at the burst point (`apply_impulse` units), falling off like the damage.
	var impulse := 0.0
	## The speed (px/s) the shove gives a light body at most: it is capped at mass x this.
	var max_speed := INF


## The fragments: real bullets from the burst point over the upper hemisphere.
class Fragments:
	extends RefCounted

	## How many.
	var count := 0
	## What each deals (`Shot.damage`).
	var damage := 10.0
	## Their muzzle speed; < 0 the pistol round's (`Shot.muzzle_speed`).
	var speed := -1.0
	## How far (3D px) each flies at most; <= 0 the pistol round's (`Shot.max_range`).
	var max_range := -1.0
	## Their penetration power (`Shot.penetration`).
	var penetration := 1.0
	## How near level they fly: each one's elevation has `sin = q^flatness`, `q` over [0, 1).
	var flatness := 1.0


## The flash: blinds by sight.
class Flash:
	extends RefCounted

	## How far (px) it blinds.
	var radius := 0.0
	## Inside this (px) it blinds in full; beyond it linearly less out to `radius`.
	var full := 0.0
	## The longest (s) it blinds anyone.
	var max_blind := 0.0
	## A piece of furniture stops it only for a body within this (px) of it; a wall always does.
	var cover_reach := INF


## The bang: deafens by range, through walls.
class Bang:
	extends RefCounted

	## How far (px) it deafens.
	var radius := 0.0
	## The seconds it deafens at the burst point, falling linearly to 0 at `radius`.
	var max_deaf := 0.0
	## The share of it that gets through a wall.
	var wall_factor := 1.0
	## Within this (px) the burst also hurts.
	var point_blank := 0.0
	## What it then hurts: the only damage a stun does.
	var point_blank_damage := 0.0
