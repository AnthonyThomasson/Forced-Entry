extends GameTest
## Harness self-test: a switch row whose `world` path names nothing on a staged world logs an error,
## so a typo in a row does not leave its switch doing nothing. The `nav.rebake` row is given a
## mistyped path for this test only. The error is logged as the world is built and delivered on a
## later frame, so `run` expects it before its first await.

const TestSwitches := preload("res://scenes/testing/test_switches.gd")


func describe() -> Dictionary:
	return {
		"name": "A switch row's mistyped world path is an error",
		"tags": ["harness", "log"],
		"internal": true,
		"timeout": 4.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	var rows := TestSwitches.ROWS.duplicate(true)
	rows[&"nav.rebake"]["world"]["path"] = "match_handle:nvaa:updater"
	s.set_static(TestSwitches, &"ROWS", rows)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	t.verdict.expect_log("switch 'nav.rebake'.*match_handle:nvaa:updater")
	await t.seconds(0.5)
	t.check(true, "reached the end with the error expected")
