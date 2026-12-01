class_name GateFacts extends RefCounted
## AI PERCEPTION sub-domain — the facts an entry rule gates on that cost no analysis: one reading
## of them for the perception's `quick_facts()` (between decisions) and the snapshot's facts.


## The gate facts from the event `memory`, the `hostiles` known, the leader's `order` ({} with
## none) and whether the NPC `follows` its squad's leader: `{ under_fire, engaged, hostile_known,
## threat_known, ordered, follows }`.
static func of(
	memory: RefCounted, hostiles: Array, order: Dictionary, follows: bool
) -> Dictionary:
	var under_fire: bool = memory.under_fire()
	var hostile_known := not hostiles.is_empty()
	return {
		"under_fire": under_fire,
		"engaged": memory.engaged(),
		"hostile_known": hostile_known,
		"threat_known": hostile_known or under_fire,
		"ordered": not order.is_empty(),
		"follows": follows,
	}
