extends "res://tests/projectile/frag_burst_on_a_desk_at_desk_height_test.gd"
## G8: the desk-top rule holds for any fan of fragments, not only the one the test's own stream
## happens to draw. The same burst and the same asserts with the world's stream shifted to a fan
## that sends level fragments over the end of the desk the blast throws up.


func describe() -> Dictionary:
	var out := super()
	out["name"] = "A frag lying on a desk: another fan of fragments clears the top too"
	out["description"] = "The desk-top burst with the world's random stream shifted: still no " \
		+ "fragment strikes the desk, whatever the blast does to it as they leave."
	return out


func stream_shift() -> int:
	return 6
