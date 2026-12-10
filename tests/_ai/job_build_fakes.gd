extends RefCounted
## Test helper: the snapshot build and its pieces the decision job suites (`decision_job_suite`,
## `decision_job_pieces_suite`) drive, as fakes: a confinement stand-in, the held order and the
## radio's calls, a build of START / HOSTILE / FINISH pieces ending in a `FakeSnapshot`
## (`job_fake_snapshot.gd`), and a stepper of scripted steps. `FakePerception` and `FakePlanner`
## (`job_fakes.gd`) hand them out.

const FakeSnapshot := preload("res://tests/_ai/job_fake_snapshot.gd")
const PrepareSteps := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")
const SquadOrder := preload("res://scenes/ai/perception/squad_order.gd")
const Codec := preload("res://scenes/ai/perception/squad_order_codec.gd")


## A held order of id `id`, built by the codec.
static func held(id: String) -> SquadOrder:
	return Codec.decode(Codec.encode({ "id": id }))


## A confinement stand-in: the live one reads `label`, a copy keeps what it was when copied.
class FakeConfinement:
	extends RefCounted
	var label := ""

	func copy() -> FakeConfinement:
		var c := FakeConfinement.new()
		c.label = label
		return c


## The held order, and what was done to it.
class FakeOrders:
	extends RefCounted
	var held: SquadOrder
	var ended: Array = []

	func current() -> SquadOrder:
		return held

	func end(id: String, why: String) -> void:
		ended.append([id, why])


## The radio's calls, as the job reads them again for the walk.
class FakeHearing:
	extends RefCounted

	func callouts() -> Array:
		return []


## A snapshot being built: START, a run of pieces per hostile (`run`: one HOSTILE piece, or the
## kinds a real hostile's analysis runs), `ambush` AMBUSH pieces, RETREAT when a hostile is known
## (a real build runs it before the finish, whenever there is a threat), FINISH (the kinds of
## `SnapshotBuild.Piece`: 0, 1, 4, 8, 2, then DONE = 3; a real hostile's run is 1, 5, 6, 6, 7).
class FakeBuild:
	extends RefCounted
	var perception: RefCounted
	var number := 0
	var hostiles := 0
	## The kinds of the pieces of one hostile's analysis, in order.
	var run: Array = [1]
	## AMBUSH pieces between the hostiles and the finish.
	var ambush := 0
	var piece := 0
	var steps := 0
	var _taken := 0
	var _at := 0
	var _chunks := 0
	var _confinement: FakeConfinement
	var _result: Snapshot

	func next_piece() -> int:
		return run[_at] if piece == 1 else piece

	func done() -> bool:
		return piece == 3

	func step() -> void:
		steps += 1
		match piece:
			0:
				_confinement = perception.confinement.copy()
				piece = 1 if hostiles > 0 else _after_hostiles()
			1:
				_at += 1
				if _at >= run.size():
					_at = 0
					_taken += 1
				piece = 1 if _taken < hostiles else _after_hostiles()
			4:
				_chunks += 1
				piece = 4 if _chunks < ambush else _before_finish()
			8:
				piece = 2
			2:
				var parts := {
					"facts": { "build": number },
					"sections": { "goal": "build %d" % number },
					"sections_per_target": { 7: "x" },
					"options": { "order": { "options": perception.order_options } },
					"confinement": _confinement,
				}
				_result = FakeSnapshot.new(parts, perception)
				piece = 3

	func result() -> Snapshot:
		return _result

	func _after_hostiles() -> int:
		return 4 if ambush > 0 else _before_finish()

	## RETREAT (kind 8) ahead of the finish when there is a hostile to fall back from.
	func _before_finish() -> int:
		return 8 if hostiles > 0 else 2


## A snapshot's stepper of scripted steps: each kind in `kinds` (`PrepareSteps.Kind`) is a step,
## then done.
class FakeSteps:
	extends RefCounted
	var kinds: Array = []
	var steps := 0
	## How often the job asked for the next step's kind (a real stepper does its free work then).
	var kind_calls := 0

	func next_kind() -> int:
		kind_calls += 1
		return kinds[steps] if steps < kinds.size() else PrepareSteps.Kind.DONE

	func step() -> void:
		steps += 1
