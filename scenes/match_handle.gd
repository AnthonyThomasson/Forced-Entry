class_name MatchHandle
extends RefCounted
## One match's handle (interface 23), part of the composition root beside the match builder:
## `MatchBuilder.stage` makes it for the world it builds, and `populate` and `squads_over` fill it.
## Main and the Testing world each hold one and read its fields; nothing copies them out.

## The node everything the match builds lives under.
var world: Node2D = null
## The building the match is fought over (a district's centre tower).
var house: Node2D = null
## The district root, or null when the world is no district.
var district: Node2D = null
## The house's rooms (`WorldGen.get_rooms`), world space.
var rooms: Array = []
## Every room the nav map and the lights cover: a district's towers' too.
var site_rooms: Array = []
## The house's doorways (`doorways.gd`: its openings and rooms), the object every NPC, squad and
## human stack in the match holds.
var doorways: Doorways = Doorways.new()
## The world's nav (`NavWorld`, interface 9): its maps, holes overlay and re-baker.
var nav: NavWorld = null
## The world's twin space (interface 29).
var twins: TwinSpace = null
## Every character in the match in spawn order, the human last; the civilians are never among them.
var combatants: Array = []
## The match's civilians: the list of them in spawn order (`crowd.civilians`) and the way they
## come in (`MatchCivilians`).
var crowd := MatchCivilians.new(self)
## Each side's squad, by faction (`squad_of`).
var squads: Dictionary = {}
## The human's stack radio (interface 17), or null with no human.
var player_stack: Node = null
## The squad-leaders debug overlay, or null in a world with no squads.
var leader_overlay: Node2D = null
## The view of what the human sees (interface 25), or null.
var view: PlayerView = null
## The match's human, as `populate` read it from the spec; null with none.
var human: MatchHuman = null


## What stands under the world and holds the house: the district, or the lone house.
func site() -> Node2D:
	return district if district != null else house


## The vehicles standing in the match's world (those `MatchVehicles` parked, and any added since).
func vehicles() -> Array:
	return world.get_children().filter(
		func(node: Node) -> bool: return node.is_in_group(&"vehicles"),
	)


## The squad of `faction`, or null when it has none.
func squad_of(faction: StringName) -> Node:
	var squad: Variant = squads.get(faction)
	return squad if is_instance_valid(squad) else null
