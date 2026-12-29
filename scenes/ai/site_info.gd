class_name SiteInfo
extends RefCounted
## AI domain: the site an NPC is brought into and a squad is built over, as its composer knows it
## (the AI controller's `enter_site`, `Squads.build`; interfaces 7, 21). Facts only: what each side
## does with them is the AI's (`SquadSides`).

## The house's doorways (`Doorways`: its openings and rooms), the one object everyone in the house
## shares; empty for no house.
var doorways := Doorways.new()
## The world point of the front entrance; ZERO in a house with none.
var entrance := Vector2.ZERO
