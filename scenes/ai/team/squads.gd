class_name Squads
## AI domain · TEAM: the one build of a match's squads (interfaces 17, 21;
## `docs/leadership.md` LD3): the human's stack radio and one `Squad` per side, each member joined
## to its side's. A match and a test world build theirs here (`MatchBuilder.squads_over`), after the
## members are armed and ranked.

const SQUAD := preload("res://scenes/ai/team/squad.gd")
const PLAYER_STACK := preload("res://scenes/ai/team/player_stack.gd")
## The `claim_ttl` that reads as "as long as the side's NPCs keep a callout": any negative value.
const CLAIM_TTL_OF_NPCS := -1.0


## Build the squads of `members` (characters in spawn order, ranked) over `site`, under `world`: the
## `human` (null: none) first given its stack radio (a `PlayerStack` child of its character), then
## one squad per side of `SquadSides` that has members, in its order (the household's, then the
## invaders'), named `Squad_<faction>`, set up and only then joined by each member. The human's side
## is led by the human when `human.leads` says so, and its stack is joined with it. Each squad keeps
## its members' claims `claim_ttl` s, or, at `CLAIM_TTL_OF_NPCS`, as long as the side's first NPC
## keeps a callout (`tuning.radio.callout_ttl`; 0 with no NPC). A member of no listed side is left
## out. The human's character must be one of `members`, with its faction already set: a character
## left out of them has the stack radio but joins no squad and never leads.
static func build(
	world: Node,
	members: Array,
	site: SiteInfo,
	human: SquadHuman,
	claim_ttl := CLAIM_TTL_OF_NPCS,
) -> Built:
	var built := Built.new()
	var person: Node2D = null
	if human != null and is_instance_valid(human.character):
		person = human.character
		built.player_stack = PLAYER_STACK.attach(person, site.rooms, site.openings)
	for faction: StringName in SquadSides.SIDES:
		var side: Array = members.filter(
			func(c): return is_instance_valid(c) and c.get("faction") == faction,
		)
		if side.is_empty():
			continue
		var roster := SquadRoster.new()
		roster.faction = faction
		roster.members = side
		roster.human = person if person != null and human.leads and side.has(person) else null
		roster.claim_ttl = claim_ttl if claim_ttl >= 0.0 else _callout_ttl_of(side)
		roster.ambush_attacks = SquadSides.ambushes_attacks(faction)
		var squad: Node = SQUAD.new()
		squad.name = "Squad_%s" % faction
		world.add_child(squad)
		squad.setup(roster, site.openings, site.rooms)
		for member: Node in side:
			if built.player_stack != null and member == person:
				built.player_stack.join(squad, SquadSides.own_claims_rally(faction))
			var brain := _controller_of(member)
			if brain != null:
				brain.join(squad)
		built.squads[faction] = squad
	return built


## How long the NPCs among `members` keep a callout they heard: the `tuning.radio.callout_ttl` of
## the first one's controller (0 with no NPC among them).
static func _callout_ttl_of(members: Array) -> float:
	for member: Node in members:
		var brain := _controller_of(member)
		if brain != null:
			return float(brain.tuning.radio.callout_ttl)
	return 0.0


## The AI controller of `npc` (interface 7): its child in the group `npc_controllers`, else null.
static func _controller_of(npc: Node) -> Node:
	for child in npc.get_children():
		if child.is_in_group(&"npc_controllers"):
			return child
	return null


## What `build` made.
class Built:
	## Each side's squad, by faction.
	var squads := {}
	## The human's stack radio, or null with no human.
	var player_stack: Node = null
