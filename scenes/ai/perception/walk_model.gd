extends RefCounted
## AI PERCEPTION sub-domain — WALK MODEL: the rules a walk round bodies at rest is held to, held
## once for the walk itself (behaviour's Locomotion and its crowd) and for the doorway geometry's
## prediction of it (`AgentEntry.slot_reach`), so the two never differ: the last leg walked plain
## and how close a body may be passed. A leaf: static, preloaded (no `class_name`), loading nothing.

## The walk's last-leg rule: a route round bodies at rest that ends short of its goal still reaches
## it by a last leg walked plain, at most this long (px), passing no body closer than `pass_limit`
## says. A goal inside the margins the steering map carves round bodies (a stack slot between two
## taken ones) is reached so.
const LAST_LEG := 64.0
## A walk that passes a body's centre closer than this (px) walks into it. Two bodies touch at 28
## px; the steering map's hole round a body at rest keeps a route about 33 to 35 px off it (body
## radius + `NavBuilder.OBSTACLE_MARGIN` + agent radius).
const PASS_CLEARANCE := 32.0


## How close (px) a walk may pass a body it now stands `stands_off` px from: `PASS_CLEARANCE`, or
## less for a body it already stands closer to than that and walks away from (no bar).
static func pass_limit(stands_off: float) -> float:
	return minf(PASS_CLEARANCE, stands_off - 1.0)
