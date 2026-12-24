extends SceneTree
## Dev tool: where in the Walk / Run clips do the feet touch the ground?
## Run: godot --headless --path . -s tools/dev/step_phase.gd
## Prints clip length and the cycle phases (0..1) where each foot is lowest, per model.


func _initialize() -> void:
	await process_frame
	await process_frame
	var ids: Array = ["farmer", "worker", "king", "suit", "punk"]
	for extra in ["shiba", "husky", "cow", "horse", "donkey", "pig", "deer", "fox", "wolf"]:
		ids.append(extra)
	for id in ids:
		var hb := HumanBody.new()
		root.add_child(hb)
		hb.build({"char": id})
		await process_frame
		if hb.anim == null or hb.skel == null:
			print("[step] ", id, " no anim")
			hb.free()
			continue
		var line := "[step] %-10s animal=%s" % [id, hb.is_animal]
		if hb.is_animal and OS.has_environment("STEP_BONES"):
			var names: Array = []
			for bi in hb.skel.get_bone_count():
				names.append("%s(%.2f)" % [hb.skel.get_bone_name(bi), (hb._rel * hb.skel.get_bone_global_rest(bi).origin).y])
			print("[bones] ", id, " ", " ".join(names))
		for clip in ["Walk", "Run", "Gallop"]:
			var full := String(hb._names.get(clip, ""))
			if full == "":
				continue
			var a := hb.anim.get_animation(full)
			var fl: int = hb.bones.get("foot_l", -1)
			var fr: int = hb.bones.get("foot_r", -1)
			line += "  %s len=%.3f" % [clip, a.length]
			if fl < 0 or fr < 0:
				# four legs: every bone that looks like a foot, lowest point = touches the ground
				hb.anim.play(full, 0.0)
				hb.anim.speed_scale = 0.0
				var feet: Array[int] = []
				for bi in hb.skel.get_bone_count():
					# the animal pack names its four foot bones FF.L / FF.R (front) and FFB.L / FFB.R (back)
					if hb.skel.get_bone_name(bi).begins_with("FF"):
						feet.append(bi)
				var ys: Array = []
				for f in feet:
					ys.append([])
				for i in 48:
					hb.anim.seek(a.length * float(i) / 48, true)
					await process_frame
					hb.skel.force_update_all_bone_transforms()
					for k in feet.size():
						(ys[k] as Array).append((hb._rel * hb.skel.get_bone_global_pose(feet[k]).origin).y)
				for k in feet.size():
					var arr: Array[float] = []
					arr.assign(ys[k])
					line += " %s@%.2f(lift %.2f)" % [hb.skel.get_bone_name(feet[k]), _contact(arr), _range(arr)]
				continue
			hb.anim.playback_default_blend_time = 0.0
			hb.anim.play(full, 0.0)
			hb.anim.speed_scale = 0.0
			var n := 48
			var yl: Array[float] = []
			var yr: Array[float] = []
			for i in n:
				hb.anim.seek(a.length * float(i) / n, true)
				await process_frame
				hb.skel.force_update_all_bone_transforms()
				yl.append((hb._rel * hb.skel.get_bone_global_pose(fl).origin).y)
				yr.append((hb._rel * hb.skel.get_bone_global_pose(fr).origin).y)
			line += " L@%.2f R@%.2f (lift %.2f m)" % [_contact(yl), _contact(yr), _range(yl)]
		print(line)
		hb.free()
	quit()


## Phase where the foot comes down: the first sample of its lowest stretch (within 15 % of the lift).
func _contact(y: Array[float]) -> float:
	var lo := 1e9
	var hi := -1e9
	for v in y:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var thr := lo + (hi - lo) * 0.15
	var n := y.size()
	for i in n:
		if y[i] <= thr and y[(i - 1 + n) % n] > thr:
			return float(i) / n
	return -1.0


func _range(y: Array[float]) -> float:
	var lo := 1e9
	var hi := -1e9
	for v in y:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo
