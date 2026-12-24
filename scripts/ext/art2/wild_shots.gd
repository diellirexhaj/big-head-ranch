extends RefCounted
## Art2 seat (game, predators, fish, butchering pieces): picture tour in the real game.
## `--shot ext_art2_wild` (add `-- --yard-land` for the quick world). Stands the new animals in a row next to
## the pack animals and a person, photographs the row, then each animal in its own clips (held still at a
## chosen moment), and the hand-held pieces on the snow. Pictures: shots/full/art2_game_*.png.
## Prints "[art2] ..." lines (clip lists, heights) so the log proves what the game loaded.

const OUT := "res://shots/full/art2_game_%s.png"
## the row: model id (HumanBody.MODELS), place along the row (metres)
const ROW := [["farmer", -6.6], ["deer", -5.0], ["doe", -3.5], ["buck", -1.6], ["stag", 0.6], ["wolf", 2.9], ["wild_dog", 4.5], ["husky", 5.9], ["bear", 8.3], ["boar", 10.4], ["hare", 11.7], ["fox", 12.6]]
## poses: [picture name, model, clip, time 0..1, camera offset from the animal, look height]
const POSES := [
	["doe_alert", "doe", "Alert", 0.45, Vector3(3.2, 1.0, 2.0), 0.9],
	["doe_gallop", "doe", "Gallop", 0.40, Vector3(0.0, 0.9, 4.2), 0.8],
	["buck_walk", "buck", "Walk", 0.25, Vector3(0.0, 1.1, 4.8), 1.0],
	["buck_rest", "buck", "Rest", 0.0, Vector3(2.8, 1.4, 2.6), 0.5],
	["wolf_stalk", "wolf", "Stalk", 0.30, Vector3(0.0, 0.8, 3.6), 0.5],
	["wolf_attack", "wolf", "Attack", 0.40, Vector3(0.4, 0.8, 3.6), 0.6],
	["dog_stalk", "wild_dog", "Stalk", 0.30, Vector3(0.0, 0.7, 3.0), 0.4],
	["dog_attack", "wild_dog", "Attack", 0.40, Vector3(0.3, 0.7, 3.0), 0.5],
	["doe_carcass", "doe", "Carcass", 1.0, Vector3(1.6, 1.8, 2.4), 0.2],
	["buck_carcass", "buck", "Carcass", 1.0, Vector3(1.8, 2.0, 2.6), 0.2],
	["wolf_carcass", "wolf", "Carcass", 1.0, Vector3(1.4, 1.6, 2.2), 0.2],
	["dog_carcass", "wild_dog", "Carcass", 1.0, Vector3(1.2, 1.4, 1.8), 0.2],
	["bear_rear", "bear", "Rear", 0.5, Vector3(0.5, 1.4, 5.5), 1.2],
	["bear_swat", "bear", "Attack", 0.5, Vector3(0.5, 1.3, 5.5), 1.0],
	["bear_rest", "bear", "Rest", 0.0, Vector3(2.4, 1.8, 3.6), 0.4],
	["boar_gallop", "boar", "Gallop", 0.4, Vector3(0.0, 0.8, 3.8), 0.5],
	["boar_carcass", "boar", "Carcass", 1.0, Vector3(1.4, 1.6, 2.2), 0.2],
	["hare_gallop", "hare", "Gallop", 0.4, Vector3(0.0, 0.4, 1.8), 0.2],
	["fox_stalk", "fox", "Stalk", 0.3, Vector3(0.0, 0.6, 3.0), 0.35],
]


static func _save(main: Node, n: String) -> void:
	main.get_viewport().get_texture().get_image().save_png(OUT % n)
	print("[art2] saved ", n)


static func _ground(world: Node3D, x: float, z: float, fallback: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, fallback + 40.0, z), Vector3(x, fallback - 40.0, z))
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return float((hit.position as Vector3).y) if not hit.is_empty() else fallback


static func _hold(b: HumanBody, clip: String, t: float) -> bool:
	if b.anim == null or not b._names.has(clip):
		return false
	var full := String(b._names[clip])
	b.anim.play(full, 0.0)
	b.anim.seek(clampf(t, 0.0, 1.0) * maxf(0.0, b.anim.get_animation(full).length - 0.02), true)
	b.anim.pause()
	return true


static func run(_mode: String, main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world: Node3D = main.world
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/full"))
	Game.minutes = 11.0 * 60.0
	await tree.create_timer(1.0).timeout
	# a clear patch of snow beside the player
	var base := p.global_position + Vector3(0, 0, 9.0)
	var bodies := {}
	for r: Array in ROW:
		var id := String(r[0])
		if not HumanBody.MODELS.has(id):
			print("[art2] FAIL no model row: ", id)
			continue
		var b := HumanBody.new()
		world.add_child(b)
		b.build({"char": id})
		var x := base.x + float(r[1])
		b.global_position = Vector3(x, _ground(world, x, base.z, base.y), base.z)
		b.rotation.y = -PI * 0.5            # all face the same way (-X) for the side picture
		b.process_mode = Node.PROCESS_MODE_DISABLED
		_hold(b, "Idle", 0.0)
		bodies[id] = b
		print("[art2] %s: height %.2f m, length %.2f m, clips %s" % [id, b.height * b.world_scale(), b.length, str(b._names.keys())])
	p.global_position = base + Vector3(0, 0, -30.0)
	if main.get("ui") != null:
		main.ui.visible = false
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	main._attach_fx(cam)
	cam.current = true
	cam.global_position = base + Vector3(3.0, 1.5, -24.5)   # from the open side (lamps and cars stand on the other)
	cam.look_at(base + Vector3(3.0, 0.8, 0))
	await tree.create_timer(1.5).timeout
	_save(main, "0_row_side")
	cam.global_position = base + Vector3(-7.5, 3.0, 11.0)
	cam.look_at(base + Vector3(-0.4, 0.6, 0))
	await tree.create_timer(0.6).timeout
	_save(main, "1_row_quarter")
	# each animal alone in a clip: the others step out of the picture
	for ps: Array in POSES:
		var id := String(ps[1])
		if not bodies.has(id):
			continue
		var b: HumanBody = bodies[id]
		var home := b.global_position
		b.global_position = base + Vector3(0, 0, 40.0)
		b.global_position.y = _ground(world, b.global_position.x, b.global_position.z, base.y)
		if not _hold(b, String(ps[2]), float(ps[3])):
			print("[art2] FAIL %s has no clip %s" % [id, ps[2]])
		cam.fov = 30
		cam.global_position = b.global_position + (ps[4] as Vector3)
		cam.look_at(b.global_position + Vector3(0, float(ps[5]), 0))
		await tree.create_timer(0.5).timeout
		_save(main, "2_" + String(ps[0]))
		b.global_position = home
		_hold(b, "Idle", 0.0)
	await _castle_bear(main, world, cam, base)
	print("[art2] DONE")
	tree.quit()


## The castle bear's own code (scripts/ext/combat/combat_bear.gd) with the remade model, driven by hand: its
## states one after the other, a picture of each.
static func _castle_bear(main: Node, world: Node3D, cam: Camera3D, base: Vector3) -> void:
	var tree := main.get_tree()
	var scr := load("res://scripts/ext/combat/combat_bear.gd") as GDScript
	if scr == null:
		print("[art2] FAIL no combat_bear.gd")
		return
	var cb: Node3D = scr.new()
	cb.name = "CombatBearArt2"
	world.add_child(cb)
	cb.process_mode = Node.PROCESS_MODE_DISABLED     # no host brain: the tour sets its states
	var hb: Node = cb.get("_hb")
	if hb:
		hb.process_mode = Node.PROCESS_MODE_ALWAYS   # ... but its clips play
	var at := base + Vector3(0, 0, 60.0)
	at.y = _ground(world, at.x, at.z, base.y)
	cb.global_position = at
	cb.set("_last", at)
	cb.rotation.y = -PI * 0.5
	print("[art2] castle bear: skinned model %s" % str(cb.get("_hb") != null))
	cam.fov = 34
	cam.global_position = at + Vector3(0.6, 1.6, 7.0)
	cam.look_at(at + Vector3(0, 0.9, 0))
	var states := [["idle", 0.0, 0.0, 0.0], ["charge", 0.0, 0.0, 0.0], ["swipe", 0.42, 0.0, 0.0], ["swipe", 0.6, 0.0, 0.0],
			["scared", 0.0, 0.0, 0.9], ["idle", 0.0, 0.9, 0.0], ["away", 0.0, 0.0, 0.0]]
	for i in states.size():
		var e: Array = states[i]
		cb.set("st", e[0])
		cb.set("_swipe_k", float(e[1]))
		cb.set("_stagger", float(e[2]))
		cb.set("_sleep_k", 1.0 if e[0] == "away" else 0.0)
		var p := at
		for f in 30:
			if e[0] == "charge":   # back and forth on the spot: the code reads a charging speed from it
				cb.global_position = p + Vector3(-0.12 if f % 2 == 1 else 0.0, 0, 0)
			cb.call("_animate", 1.0 / 60.0)
			if e[0] == "swipe":
				cb.set("_swipe_k", float(e[1]))
			await tree.process_frame
		await tree.create_timer(float(e[3])).timeout
		_save(main, "3_castle_bear_%d_%s" % [i, e[0]])
		cb.global_position = at
		cb.set("_last", at)
