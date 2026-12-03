extends "res://tests/ai/entry/entry_warm_lead_follows_the_avoid_count_test.gd"
## `ai/entry/entry_warm_lead_follows_the_avoid_count` on the floors of the districts without
## curbside parking (`worldgen.curbs` off): the bigger of them are over the base count too.


func describe() -> Dictionary:
	var d := super.describe()
	d["name"] = "The entry's warm lead follows the avoid map's count without parking"
	d["description"] = String(d["description"]).replace("with parking", "without parking")
	return d


func _curbs() -> bool:
	return false
