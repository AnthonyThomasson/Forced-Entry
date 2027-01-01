extends UnitSuite
## Native unit suite (pure logic) for General's `PhysicsLayers`, architecture interface 11: each
## twin layer is a bit of its own, so that no two kinds of body answer to one another's masks, and
## the masks of several hold the layers the interface says they do.

## The masks that are made of several layers; every other `TWIN_*` is one layer.
const COMPOSITES: Array[String] = ["TWIN_ALL", "TWIN_BLOCKS", "TWIN_SURFACES"]


func test_every_layer_is_one_bit_no_other_has() -> void:
	var taken := {}
	var layers := _layers()
	assert_int(layers.size()).is_greater(1)
	for layer_name: String in layers:
		var bits: int = layers[layer_name]
		assert_bool(bits > 0 and bits & (bits - 1) == 0).override_failure_message(
				"%s (%d) is not one bit" % [layer_name, bits]).is_true()
		assert_str(taken.get(bits, "")).override_failure_message(
				"%s and %s are both %d" % [layer_name, taken.get(bits, ""), bits]).is_empty()
		taken[bits] = layer_name


## What lines and what lands meet the skirt under a vehicle; neither the unseen line nor the
## barrier that holds vehicles is met by either, and no walker or vehicle is stopped by the three.
func test_the_masks_hold_the_skirt_and_not_what_holds_only_vehicles() -> void:
	for mask: int in [PhysicsLayers.TWIN_ALL, PhysicsLayers.TWIN_SURFACES]:
		assert_int(mask & PhysicsLayers.TWIN_SKIRT).is_not_zero()
		assert_int(mask & PhysicsLayers.TWIN_UNSEEN).is_zero()
		assert_int(mask & PhysicsLayers.TWIN_BARRIER).is_zero()
	for layer: int in [
		PhysicsLayers.TWIN_SKIRT, PhysicsLayers.TWIN_UNSEEN, PhysicsLayers.TWIN_BARRIER,
	]:
		assert_int(PhysicsLayers.TWIN_BLOCKS & layer).is_zero()


## The single layers by name.
func _layers() -> Dictionary:
	var out := {}
	var constants: Dictionary = (PhysicsLayers as Script).get_script_constant_map()
	for layer_name: String in constants:
		if layer_name.begins_with("TWIN_") and layer_name not in COMPOSITES:
			out[layer_name] = constants[layer_name]
	return out
