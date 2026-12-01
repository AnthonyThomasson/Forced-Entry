class_name DentLimits extends RefCounted
## How deep one body caves under a hit (`Deformation.new_impact`): the deepest one dent goes and
## whether a hard hit carves a missing piece, and the stream its seed is drawn from. The defaults
## are a wall's; a vehicle caves less and loses no pieces (`VehicleCollisionConfig`).

## The deepest a single dent caves, px.
var max_depth: float = PhysicsDeformConfig.max_depth
## Whether a hit of `PhysicsDeformConfig.chunk_damage` or more carves a jagged missing piece.
var allow_chunks: bool = true
## The stream a dent's seed is drawn from: the body's world's (`WorldRng.of`), as a wall's dent
## becomes its collider.
var rng: RandomNumberGenerator
