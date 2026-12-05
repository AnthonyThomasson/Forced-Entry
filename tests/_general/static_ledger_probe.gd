extends RefCounted
## Statics of a test's own for the `StaticLedger` tests (not a test itself): something to dirty and
## a reset to register, and how often it ran.

## A name that is no property, for the unknown-property error.
const FIXED := 1

## Whether `dirty_it` has run and `reset` has not since.
static var dirty := false
## How often `reset` ran since `dirty_it` last set it to 0.
static var resets := 0
## A typed container, which `Object.set` leaves alone when given an untyped `Array`.
static var tints: Array[Color] = [Color.RED]
## Statics whose type a set value is converted to.
static var scale := 2.0
static var label := &"as declared"


## Dirty the probe as a domain makes state: its reset is registered, twice over, with the ledger.
static func dirty_it() -> void:
	dirty = true
	resets = 0
	StaticLedger.on_restore(reset)
	StaticLedger.on_restore(reset)


## Put the probe back.
static func reset() -> void:
	dirty = false
	resets += 1
