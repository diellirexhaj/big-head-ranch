extends Node
## Makes groups of festive bulbs breathe in and out, one colour after the other.
## Purely cosmetic and local (no game state), a handful of material updates 20 times a second.

var mats: Array[ShaderMaterial] = []
var low := 1.2
var high := 7.5
var speed := 2.1
var _t := 0.0
var _acc := 0.0


func _process(dt: float) -> void:
	_t += dt
	_acc += dt
	if _acc < 0.05 or mats.is_empty():
		return
	_acc = 0.0
	var n := float(mats.size())
	for i in mats.size():
		var w := 0.5 + 0.5 * sin(_t * speed + float(i) * TAU / n)
		mats[i].set_shader_parameter("emission_strength", lerpf(low, high, w * w))
