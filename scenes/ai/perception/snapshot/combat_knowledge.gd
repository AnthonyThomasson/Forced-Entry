class_name CombatKnowledge extends RefCounted
## AI PERCEPTION sub-domain — what a decision knows of the fight, as its build started
## (`decision_knowledge.gd`); the radio's `callouts` alone are read again later
## (`AgentSnapshot.reread_claims`).

## The kinds of grenade it holds, the bodies a throw's line goes through and where the civilians a
## throw is kept off stand (the last two empty with no grenade).
var carried_grenades: Array = []
var character_rids: Array = []
var civilians: Array = []
## The characters it knows of (`PerceptionContacts.known`) and the allies' calls on the radio.
var contacts: Array = []
var callouts: Array = []
## Its leader's order ({} with none) and the room its held stack is to enter ("" with none).
var order := {}
var keep_out := ""
## Whether it follows its squad's leader.
var follows := false
## The behaviour's engaged contact, whose full combat analysis always gets a slot (0: none).
var engaged_id := 0
