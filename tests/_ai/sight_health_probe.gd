extends RefCounted
## Test double (a probe, not a test): the `health` of `sight_body_probe.gd`, as an NPC's sight and
## snapshot read it: alive or `is_dead`, and never wounded.

## Dead characters are skipped by sight.
var is_dead := false


## No wounds.
func damage_taken() -> float:
	return 0.0
