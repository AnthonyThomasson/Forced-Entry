class_name Deformable extends Node
## Physics System: the damage a body has taken (a piece of furniture or a character). Add it as a
## child of the body; each `record(hit)` adds the hit's dealt damage to `damage_total` and emits
## `changed`, so the owner can show it (`Deformation.darken`). It keeps no shape: the bodies that
## show dents, walls and vehicles, keep their own impact lists (`Deformation.new_impact` /
## `push_impact`).

## Emitted after a hit's damage is counted.
signal changed

## Accumulated dealt damage (drives fill darkening).
var damage_total := 0.0


## Count the damage of `hit`.
func record(hit: HitInfo) -> void:
	damage_total += hit.damage
	changed.emit()
