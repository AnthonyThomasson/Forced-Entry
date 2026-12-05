class_name DecisionCaches extends RefCounted
## AI PERCEPTION sub-domain — what one decision keeps of its own work, a part of its context
## (`DecisionContext.caches`): each worked out when first asked for, read only by the decision that
## made it, and freed with it.

## Hostile id -> whether this NPC is hidden or covered from it where it stands
## (`AgentTactics._covered_from`).
var covered_from := {}
## The tactics geometry's cache (`AgentTactics.recall` / `remember`): a bucket by name (routes, self
## rings, fire lines, cover by point and hostile, snaps, lobs) and `hits`, the asks answered from
## them by name. Null: nothing is kept and every geometry is computed plain.
var tactics_cache: Variant = {}
## What the decision's throws worked out (`snapshot_throws.gd`): `spots` (the throw spot by key),
## `points` (the candidate points for a key: what the existence search and the full one share),
## `exists` (whether a throw spot exists, for the throws asked only whether one is possible), and,
## once the throw search ends (`Snapshot` keeps its answer), `source` (the hostile, or the shots'
## origin, it found a throw at: the throws built ahead of the walk; `ThrowSearch.NO_SOURCE` with
## none found, or one found in a group already built) and `passed` (the sources it went through
## before that throw; [] with none found).
var throw_memo := { "spots": {}, "points": {}, "exists": {} }
