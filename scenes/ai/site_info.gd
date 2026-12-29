class_name SiteInfo
extends RefCounted
## AI domain: the site an NPC is brought into and a squad is built over, as its composer knows it
## (the AI controller's `enter_site`, `Squads.build`; interfaces 7, 21). Facts only: what each side
## does with them is the AI's (`SquadSides`).

## The house's rooms (`WorldGen.get_rooms`), world space.
var rooms: Array = []
## The house's doorways (`WorldGen.get_openings`).
var openings: Array = []
## The world point of the front entrance; ZERO in a house with none.
var entrance := Vector2.ZERO
