class_name DecisionKnowledge extends RefCounted
## AI PERCEPTION sub-domain — what the NPC knows as a snapshot build starts, by topic: the house
## (`world`) and the fight (`combat`). The perception fills one for each build
## (`AgentPerception._gather_knowledge`); it is a field of the decision's context
## (`decision_context.gd`).

## What it knows of the house.
var world := WorldKnowledge.new()
## What it knows of the fight: who is about, what it carries and what it was told.
var combat := CombatKnowledge.new()
