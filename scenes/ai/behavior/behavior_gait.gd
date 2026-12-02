extends RefCounted
## AI BEHAVIOUR sub-domain — the behaviour's gait, its part `gait`: whether the NPC runs
## (`should_run`, a follower's catch-up included) and the posture it takes (`apply_posture`), both a
## manner of carrying out the leaf, judged after the primitive has steered; and how it ran and stood
## last tick, for the read-outs. Built once with its `Behavior`, it holds it (a node, so no
## reference cycle) for the running leaf, the body and the tuning.

## The running leaf's data (the behaviour's `task`).
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
## The entry's state (what it is doing, `EntryState.Doing`).
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
## What its parts reach: the body, perception, locomotion, combat, watch.
const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
## Distance (px) from its doorway under which an entry approach runs every frame.
const ENTRY_FAR := 200.0

## The behaviour it belongs to.
var behavior: Node
## What it reaches of the behaviour's body and modules; see behavior_host.gd.
var host: BehaviorHost
## A follower running to catch up (LD21): set when its follow run starts, it holds through a tick
## with no step (a give-way, a `keep_off` stop, a held walk) and is cleared once the follower is
## within `SquadFollowConfig.caught_up` of its live spot or its walk is over short of it, when a
## gate drops the run (a shot to take, a reload due, its stamina dry) or when the primitive changes.
var catching_up := false
## The character was running last tick (for the status line).
var running := false
## The character's posture last tick (for the status line and overlays).
var posture: StringName = &"stand"
## Seconds before a crouch may be swapped for standing (no flicker).
var _posture_hold := 0.0


func _init(npc_behavior: Node) -> void:
	behavior = npc_behavior
	host = npc_behavior.host


## Take the posture `_wanted_posture` asks for. Standing back up is never delayed (a run, the end of
## a fight); a crouch is held for `tuning.pace.posture_dwell` before it is dropped, so a
## peek-and-duck does not flicker. A change the character refuses (its own pacing, an interaction)
## is simply asked again next tick.
func apply_posture(delta: float) -> void:
	var body: CharacterPosture = host.character.posture
	_posture_hold = maxf(_posture_hold - delta, 0.0)
	var want := _wanted_posture()
	if want == body.stance() or (want != &"stand" and _posture_hold > 0.0):
		return
	if body.set_stance(want):
		_posture_hold = host.tuning.pace.posture_dwell


## The posture to take this tick: a manner of carrying out the leaf, not something Von chooses, so
## it works with the server down. Only a standing body runs, so anything on the move to a
## destination stands, and so does everything outside a fight. Fighting in place (an engaged NPC in
## position, or one holding / reloading while a hostile is known or shots are landing) it crouches:
## a smaller target, and it hides behind cover as high as a crouch. A member of a frag entry holding
## its slot for the burst crouches too (`Entry.holds_crouched`, LD14).
func _wanted_posture() -> StringName:
	var task: RunningLeaf = behavior.task
	if not behavior.grenades.evade.is_empty():
		return &"crouch" if behavior.grenades.evade_crouches() else &"stand"
	if not host.tuning.pace.posture_enabled or host.character.movement.run_input:
		return &"stand"
	if task.primitive == &"entry" and behavior.entry_run.entry.holds_crouched():
		return &"crouch"  # Its slot held for the frag the stack threw into the room (LD14).
	if task.primitive == &"ambush" and task.arrived:
		return &"crouch"  # Waiting at its post, low (LD15).
	var perception: Node = host.perception
	var under_fire: bool = perception != null and perception.under_fire()
	if behavior.fight.hostiles.is_empty() and not under_fire:
		return &"stand"
	return &"crouch" if behavior.fight.fights_in_place() else &"stand"


## Whether to sprint this tick, judged after the primitive has steered and the watch stage has
## picked its threat: only while travelling to a destination (a move or engage approach that hasn't
## arrived, a melee closing in; never an ambush, peek, room search, interaction, hold or tactical
## entry — a running character cannot shoot, so an entrant walks with its gun up from the moment it
## heads for the door), when the leaf asks for it (`params.run`) or the NPC is under fire, the
## destination is farther than `tuning.pace.run_min_distance`, and a run can be started (stamina
## `tuning.pace.run_start_fraction`, or already running). It never sprints with a shot to take or an
## empty gun to reload (a running character can do neither), except a retreat
## (`params.run_through_fire`), which is about leaving the line, not trading shots. The Character
## spends the stamina and runs
## dry on its own. A follower runs to catch up once it has fallen `SquadFollowConfig.step` behind
## its spot, whatever the leaf, and keeps on (`catching_up`) until it is back within `caught_up` of
## it, through a tick with no step; the gates still drop that run.
func should_run() -> bool:
	var movement: CharacterMovement = host.character.movement
	if catching_up and movement.stamina_fraction() <= 0.0:
		catching_up = false  # Its stamina ran dry on the last frame's run.
	if not host.tuning.pace.run_enabled or movement.move_input == Vector2.ZERO:
		return false
	var go := _run_now()
	if behavior.task.primitive == &"follow":
		catching_up = go
	return go


## `should_run`'s judgement on a tick the NPC steps: the primitive's destination, the leaf's ask
## or fire, the distance, a shot or reload due and the stamina.
func _run_now() -> bool:
	if not _travelling():
		return false
	var task: RunningLeaf = behavior.task
	var character: Node = host.character
	var squad: Node = behavior.orders.squad
	var dest: Vector2 = behavior.fight.engage_pos if task.primitive == &"melee" else task.point
	var near: float = host.tuning.pace.run_min_distance
	var run: bool = task.params.get("run", false)
	var sprinting: bool = character.movement.is_running()
	if task.primitive == &"follow":
		# A follower runs to catch up once it has fallen a place behind its spot, and keeps on
		# until it has caught up: a stop on the way keeps the catch-up, and its next step runs on
		# whatever stamina is left.
		dest = squad.follow_spot(character)
		near = SquadFollowConfig.caught_up if catching_up else SquadFollowConfig.step
		sprinting = catching_up
		run = true
	var perception: Node = host.perception
	if not run and not (perception != null and perception.under_fire()):
		return false
	if character.global_position.distance_to(dest) <= near:
		return false
	var threat: Dictionary = host.watch.threat
	var combat: RefCounted = host.combat
	if not threat.is_empty() and not bool(task.params.get("run_through_fire", false)) \
			and (combat.can_fire_at(threat) or combat.reload_due()):
		# A shot (or the reload an empty gun needs) is on: a running character can do neither, so
		# walk and take it.
		return false
	return (sprinting
			or character.movement.stamina_fraction() >= host.tuning.pace.run_start_fraction)


## Whether the running primitive is still travelling to a destination it may run to: a move (not a
## room search) or an engage, defend, ambush or follow not yet arrived, or a melee closing in.
func _travelling() -> bool:
	var task: RunningLeaf = behavior.task
	match task.primitive:
		&"move":
			return not (task.arrived or task.look_around)
		&"engage", &"defend", &"ambush", &"follow":
			return not task.arrived
		&"melee":
			return true
	return false


## Whether this frame must run the beat's whole tick whatever the NPC's turn (`npc_pace.gd`, the
## rule in `beat.md`): a shot, a door or a grenade a frame late would look wrong. A tactical entry
## (the primitive: its approach with the guard's and the secure's reads against the walk they
## cover, the stack, the pie, the crossing), a throw (every stage), a door being worked or
## detoured, a grenade run, a primed ambusher (its trigger is read the frame it is due), a
## flash-blinded NPC.
func needs_every_frame() -> bool:
	return (behavior.committed()
			or _entry_close()
			or behavior.task.primitive == &"throw"
			or host.loco.leaves.working()
			or host.loco.leaves.detouring()
			or behavior.grenades.evading()
			or behavior.orders.primed()
			or host.character.stun.is_blind())


## Whether the NPC is at a tactical entry that a frame late would show: not its approach while it
## is still far from the doorway (`ENTRY_FAR`), whose walk a beat carries as well as any, and whose
## guard reads a beat apart move a covering by a few pixels only.
func _entry_close() -> bool:
	if behavior.task.primitive != &"entry":
		return false
	var state: RefCounted = behavior.entry_run.entry.state
	if (behavior.entry_run.doing() != EntryState.Doing.APPROACHING
			or behavior.entry_run.order()["paused"]
			or state.geo.is_empty()):
		return true
	var here: Vector2 = host.character.global_position
	return here.distance_to(state.geo["pos"]) < ENTRY_FAR


## A frame between the NPC's beats: the shot already decided is fired (an automatic gun's burst
## owes a round whenever the gun allows one); nothing else runs.
func coast() -> void:
	host.combat.continue_burst()
