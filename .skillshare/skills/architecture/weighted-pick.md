# Interface 11, `WeightedPick`

Part of interface 11 (`interfaces/11-general-shared-ids-and-rules.md`).

`WeightedPick` (`general/weighted_pick.gd`, static holder): the one weighted roll, one `rng.randf()` over the total of the weights,
each entry in order taking the next stretch. `WeightedPick.pick(rng, rows, key_index := 0, weight_index := 1, strict := false)` (the
drawn row's `key_index` value), `key(rng, weights: Dictionary, strict := false)` (a key by its weight), `index(rng, rows,
weight_index := 1, strict := false) -> int`. `strict` is the caller's edge rule (false: a roll on a stretch's end takes that entry,
one past them all the last; true: the next entry, one past them all the first). World-Gen, Objects, Lighting and the Character's
style draw through it (`domain-general`).
