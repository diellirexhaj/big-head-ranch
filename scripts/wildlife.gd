class_name Wildlife
extends Node3D
## Cosmetic animals that make the world feel alive (local-only, fixed seeds so everyone sees the
## same ones): deer, a stag, foxes and wolves in the woods, horses, an alpaca and a donkey in the
## paddock by the ranch gate, and two ranch dogs. They stroll, graze and look around.
## Quaternius "Ultimate Animated Animals" (CC0) through HumanBody.

const GROUPS := [
	# [models, count, area (x, z, w, d)]
	[["deer", "deer", "stag"], 4, Rect2(-200, -250, 70, 60)],
	[["fox"], 2, Rect2(-10, 92, 40, 26)],
	[["wolf"], 2, Rect2(-320, 150, 60, 50)],
	[["deer"], 2, Rect2(60, 180, 50, 40)],
	[["horse", "whitehorse", "donkey", "alpaca", "horse"], 5, Rect2(-158, 26, 26, 18)],
	[["shiba", "husky"], 2, Rect2(-232, -14, 22, 26)],
]
## --- map seat --- the same groups on the new map: deer and a stag in Whitetail Meadows, foxes and deer in Bear Woods,
## wolves on Wolf Ridge (inside MapPlan.wild_areas(), clear of every road corridor by 8 m); the paddock and the
## ranch dogs stay (the ranch has the same numbers on both maps).
const GROUPS_NEWMAP := [
	[["deer", "deer", "stag"], 4, Rect2(-383, -468, 70, 60)],
	[["fox"], 2, Rect2(982, -1023, 40, 26)],
	[["wolf"], 2, Rect2(1759, -764, 60, 50)],
	[["deer"], 2, Rect2(897, -1030, 50, 40)],
	[["horse", "whitehorse", "donkey", "alpaca", "horse"], 5, Rect2(-158, 26, 26, 18)],
	[["shiba", "husky"], 2, Rect2(-232, -14, 22, 26)],
]


static var lod_enabled := true:  # --shot perfprof switches this off to measure the difference
	set(v):
		lod_enabled = v
		LodHub.recheck()


func _ready() -> void:
	name = "Wildlife"
	if not HumanBody.available():
		return
	# animation LOD for the skinned people nobody animates every frame (NPCs, Santa, clerks,
	# mannequins): it lives next to us in the World
	var lod := AnimLod.new()
	get_parent().add_child.call_deferred(lod)
	var seed_n := 9100
	for g in (GROUPS_NEWMAP if MapPlan.on() else GROUPS):   # --- map seat ---
		var models: Array = g[0]
		if HuntExt.ON and not HuntExt.scenery_ok(String(models[0]), (g[2] as Rect2).get_center()):
			continue   # --- hunt seat --- the huntable herd or pack of the hunt seat lives there: no scenery double
		for i in int(g[1]):
			var c := Critter.new()
			c.model = String(models[i % models.size()])
			c.area = g[2]
			c.rng.seed = seed_n
			seed_n += 7919
			add_child(c)
			c.setup()


class Critter extends Node3D:
	var model := "deer"
	var area: Rect2
	var rng := RandomNumberGenerator.new()
	var body: HumanBody
	var target := Vector3.ZERO
	var idle_t := 0.0
	var speed := 1.0
	var _from := Vector3.ZERO
	var _len := 1.0
	var _vel := Vector3.ZERO
	var _spd := 0.0   # walking speed right now (eases in and out)
	var _check := 0.0
	var _near := true
	var _shadows := true
	var _far_acc := 0.0
	var _anim_acc := 0.0
	const VIS := 110.0
	const SHADOW_RANGE := 45.0
	const STEP := 0.083   # mid distance: animate() as often as HumanBody steps the animation

	func setup() -> void:
		body = HumanBody.new()
		add_child(body)
		body.build({"char": model})
		Props.set_vis_range(body, VIS)
		if body.anim:
			body.anim.advance(rng.randf() * 2.0)   # stand in the idle pose (not the bind pose) from the start
		# asleep until a camera comes near: a little more than the draw distance (which has an 8 %
		# fade-out margin), so an animal that is still drawn is never asleep
		body.process_mode = Node.PROCESS_MODE_DISABLED
		_near = false
		set_process(false)
		_check = rng.randf() * 1.0
		LodHub.add(self, VIS * 1.12, true)
		position = _point()
		_pick()
		speed = rng.randf_range(0.8, 1.4) * (1.3 if model in ["horse", "whitehorse", "wolf"] else 1.0)
		idle_t = rng.randf_range(0.0, 4.0)

	func _point() -> Vector3:
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		return Vector3(x, maxf(MapBuilder.height(x, z), 0.06), z)

	func _pick() -> void:
		_from = position
		target = _point()
		_len = maxf(0.1, Vector2(target.x - position.x, target.z - position.z).length())

	## LodHub: out of sight = asleep (no _process, no AnimationPlayer/skeleton work, no shadow).
	func _lod_far(far: bool) -> void:
		if not Wildlife.lod_enabled:
			far = false
		_near = not far
		body.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
		if far:
			_set_shadows(false)
		_check = 0.0
		_anim_acc = STEP
		set_process(not far)

	func _process(delta: float) -> void:
		_check -= delta
		if _check <= 0.0:
			_check = 0.5
			# small shadows only up close
			var cam := get_viewport().get_camera_3d()
			var d := 0.0 if cam == null else cam.global_position.distance_to(global_position)
			_set_shadows(d < SHADOW_RANGE or not Wildlife.lod_enabled)
		var turning := false
		if idle_t > 0.0:
			idle_t -= delta
			_spd = move_toward(_spd, 0.0, speed / 0.3 * delta)   # the last half step eases out
			_vel = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * _spd
			position += _vel * delta
			if idle_t <= 0.0:
				_pick()
		else:
			var to := target - position
			to.y = 0.0
			if to.length() < 0.4:
				idle_t = rng.randf_range(3.0, 9.0)
				position += _vel * delta   # no one-frame halt on arrival: the pause eases the step out
				if rng.randf() < 0.5:
					body.play_emote("eat")
			else:
				# turn first, then walk where the nose points (no sideways gliding, no jump from
				# standing to full speed); long animals turn more slowly
				var want := atan2(to.x, to.z)
				var rate := 2.2 if body.length > 1.4 else 3.2
				rotation.y += clampf(angle_difference(rotation.y, want), -rate * delta, rate * delta)
				var off := absf(angle_difference(rotation.y, want))
				turning = off > 0.3
				_spd = Townsfolk.stroll_speed(_spd, speed, off, to.length() - 0.4, delta)
				_vel = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * _spd
				position += _vel * delta
				var left := Vector2(target.x - position.x, target.z - position.z).length()
				position.y = lerpf(target.y, _from.y, clampf(left / _len, 0.0, 1.0))
		# small steps on the spot while turning round; mid distance: only as often as HumanBody steps
		_anim_acc += delta
		if body._lod > 0 and _anim_acc < STEP and Wildlife.lod_enabled:
			return
		body.animate(_anim_acc, Vector3(0, 0, maxf(_vel.length(), 0.4 if turning else 0.0)), true, "walk", "")
		delta = _anim_acc
		_anim_acc = 0.0
		# HumanBody stops animating past 110 m, but on High view distance we are drawn further than
		# that: keep the legs moving (a few steps a second is plenty at that size)
		if body._lod == 2 and body.anim:
			_far_acc += delta
			if _far_acc >= 0.15:
				body.step(_far_acc)
				_far_acc = 0.0

	func _set_shadows(on: bool) -> void:
		if on == _shadows:
			return
		_shadows = on
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi in body.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).cast_shadow = mode
