class_name Interactable
extends Node3D
## A point in the world the player can use with E. Prompt and action are callables.

var interact_radius := 2.5
var prompt_fn: Callable
var action_fn: Callable


static func make(parent: Node, pos: Vector3, radius: float, p_fn: Callable, a_fn: Callable, n: String = "") -> Interactable:
	var it := Interactable.new()
	if n != "":
		it.name = n
	it.interact_radius = radius
	it.prompt_fn = p_fn
	it.action_fn = a_fn
	it.add_to_group("interactable")
	parent.add_child(it)
	it.global_position = pos
	return it


func get_prompt(p: Node) -> String:
	if prompt_fn.is_valid():
		return prompt_fn.call(p)
	return ""


func interact(p: Node) -> void:
	if action_fn.is_valid():
		action_fn.call(p)
