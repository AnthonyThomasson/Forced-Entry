extends RefCounted
## AI PERCEPTION sub-domain — what a `Snapshot` builds and rereads with once it exists: the authors
## of the option groups, the state text and the grenade throws, the claims heard and the combat
## geometry. `AgentSnapshot.setup()` fills one, which every snapshot it builds is handed; none of
## them holds anything of a decision.

const SnapshotOptions = preload("res://scenes/ai/perception/snapshot/snapshot_options.gd")
const SnapshotSections = preload("res://scenes/ai/perception/snapshot/snapshot_sections.gd")
const SnapshotThrows = preload("res://scenes/ai/perception/snapshot/snapshot_throws.gd")

## The option groups' author (`snapshot_options.gd`).
var options: SnapshotOptions
## The state text's author (`snapshot_sections.gd`).
var texts: SnapshotSections
## The grenade groups' author (`snapshot_throws.gd`).
var throws: SnapshotThrows
## The allies' entry claims heard on the radio; see stack/claim_ledger.gd.
var ledger: RefCounted
## The combat geometry; see agent_tactics.gd.
var tactics: RefCounted
