class_name Animal
extends Node3D
## Farm animal. The host walks it around its pen (it turns first, then walks where it faces and
## eases in and out); clients glide between the host's updates at a steady pace. Legs step by the
## distance really covered, so feet do not skate. Standing animals graze / peck, look around or
## visit the trough. Everything about a species comes from its row in Defs.ANIMALS (through
## Defs.animal), so a new row needs no code here: <type>_body/_head/_leg.glb + <type>_sockets.json
## (+ optional <type>_coat.glb) are picked up by name.

const DIR := "res://assets/models/animals/"
const ArtAnimals := preload("res://scripts/ext/art/art_animals.gd")   # --- art seat ---
static var _sock_cache: Dictionary = {}

var animal_id: int = 0
var type: String = "chicken"
var def: Dictionary = {}
var pen: Rect2
var visual: Node3D
var head: Node3D
var legs: Array[Node3D] = []
var toon: HumanBody = null
var target := Vector3.ZERO
var idle_t := 0.0
var phase := 0.0
var speed := 1.2            # top speed from the species row (strolling is slower, fleeing faster)
var moving := false
var net_target := Vector3.ZERO: set = _set_net_target
var net_yaw := 0.0
var ready_icon: Node3D
var interact_radius := 2.2
var _scale := 1.0
var _size := Vector3(0.5, 0.6, 0.6)
var _two_legged := false
var _pecks := false
var _stride := 0.3          # ground covered per step at full size
var _swing := 0.6           # how far the legs swing (radians)
var _leg_len := 0.14        # hip height over the ground at full size
var _stroll := 0.6          # relaxed walking speed (m/s)
var _turn_k := 0.0          # 0..1 turning on the spot (legs shuffle)
var _baby := false
var _expecting := false
var _label := ""            # "Pepper the baby goat" / "the goat"
var _stem := ""             # which part files the body is built from: the species, or "<type>_baby"
var _baby_ratio := 0.6      # how tall the young model is next to its parent
var _head_base := Vector3.ZERO
var _icon_y := 1.0

# host walking
var _v := 0.0               # current forward speed
var _flee_t := 0.0
var _scan_t := 0.0
var _at_trough := false
# client following
var _nt_have := false
var _nt_from := Vector3.ZERO
var _nt_to := Vector3.ZERO
var _nt_t := 0.0
var _nt_dur := 0.2
var _nt_since := 0.0
var _snap_yaw := false
# what it looks like right now
var _last_pos := Vector3.ZERO
var _last_yaw := 0.0
var _spd := 0.0             # smoothed real speed
var _walk := 0.0            # 0 standing .. 1 walking (eased)
var _still_t := 0.0
var _act := ""              # idle action: "eat", "look", "stand"
var _act_t := 0.0
var _eat_cd := 0.0
var _clock := 0.0
var _ready_now := false
var _happy := false
var _happy_t := 0.0
var _fed_now := true
var _grow_k := 1.0
var _grow_cur := 1.0
var _grow_snap := true
var _pets_seen := -1


static func sockets(t: String) -> Dictionary:
	if _sock_cache.has(t):
		return _sock_cache[t]
	var d: Dictionary = {}
	var p := DIR + t + "_sockets.json"
	if FileAccess.file_exists(p):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if j is Dictionary:
			d = j
	_sock_cache[t] = d
	return d


func setup(id: int, t: String, pen_rect: Rect2, pos: Vector3) -> void:
	animal_id = id
	type = t
	def = Defs.animal(t)
	pen = pen_rect
	# --- farm seat --- until set_place() says otherwise: at home in the pen of its kind, trough at the pen's north end
	place_key = Game.pen_of(t)
	_eat_at = Vector3(pen_rect.position.x + 2.0, 0.0, pen_rect.position.y + 1.4)
	_eat_side = Vector3(0, 0, 1)
	name = "A%d" % id
	speed = maxf(0.2, float(def.speed))
	position = pos
	target = pos
	net_target = pos
	_nt_have = false
	_nt_from = pos
	_nt_to = pos
	_last_pos = pos
	rotation.y = randf() * TAU
	net_yaw = rotation.y
	_last_yaw = rotation.y
	idle_t = randf_range(0.5, 4.0)
	_clock = randf() * 20.0
	visual = Node3D.new()
	visual.rotation.y = PI
	add_child(visual)
	_scale = clampf(float(def.get("scale", def.get("size", 1.0))), 0.3, 3.0)
	_build_visual(t)
	ready_icon = Node3D.new()
	var lbl := Label3D.new()
	lbl.text = "!"
	lbl.font_size = 96
	lbl.outline_size = 18
	lbl.modulate = Color("#f1c40f")
	lbl.outline_modulate = Color("#5a3a10")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.pixel_size = 0.006
	ready_icon.add_child(lbl)
	_icon_y = _size.y + 0.4
	ready_icon.position = Vector3(0, _icon_y, 0)
	ready_icon.visible = false
	add_child(ready_icon)
	add_to_group("interactable")
	interact_radius = maxf(1.8, _size.z * 0.9 + 1.0)
	LodHub.add(self, FAR)


## LodHub: further than FAR from the camera (a few pixels tall; the animated cow's own body already
## stopped moving its legs past 110 m) the animal skips its whole look: no legs, head, breathing or
## animation player, only the position keeps following the host.
const FAR := 150.0
var _far := false

# --- farm seat --- where it lives: the yard of its house or the market yard (FarmExt.place_of)
var place_key := ""
var _eat_at := Vector3.ZERO      # the feed trough
var _eat_side := Vector3(0, 0, 1)   # from the trough to where the animal stands to eat
var _row: Dictionary = {}        # the newest state row (for the status card)


## The animal moves house (or comes home from the market): it appears somewhere in the new yard.
func set_place(key: String, rect: Rect2, eat: Array, jump: bool) -> void:
	var was_lead := place_key.begins_with("lead:") or place_key.begins_with("veh:")
	place_key = key
	_ride_car = null
	# --- farm seat --- off the rope or out of a vehicle into a yard: it walks in through the gateway
	_walk_in = was_lead and not jump and not key.begins_with("lead:") and not key.begins_with("veh:") 			and not rect.grow(-0.3).has_point(Vector2(position.x, position.z))
	if _walk_in:
		target = Vector3(clampf(position.x, rect.position.x + 1.0, rect.end.x - 1.0), 0.0, clampf(position.z, rect.position.y + 1.0, rect.end.y - 1.0))
		idle_t = 0.0
		_at_trough = false
	pen = rect
	if eat.size() >= 2:
		_eat_at = eat[0]
		_eat_side = eat[1]
	if jump:
		var x0 := pen.position.x + 1.0
		var z0 := pen.position.y + 1.0
		position = Vector3(randf_range(x0, maxf(x0, pen.end.x - 1.0)), 0.0, randf_range(z0, maxf(z0, pen.end.y - 1.0)))
		target = position
		idle_t = randf_range(0.5, 3.0)
		_at_trough = false
		_v = 0.0
		_last_pos = position
		_nt_have = false      # friends: appear at the host's next word instead of gliding across the valley
		_nt_from = position
		_nt_to = position
	if (key.begins_with("loose") or key == "market") and is_inside_tree() and multiplayer.is_server():
		position.y = MapBuilder.height(position.x, position.z)   # --- farm seat --- off the flat ranch land: on the ground
		_last_pos = position


func _lod_far(far: bool) -> void:
	_far = far
	if toon != null and is_instance_valid(toon):
		toon.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT


## Builds (or rebuilds) the body from one set of part files: the species itself, or
## "<type>_baby" for a young one when those files are there. Same joints file, same leg swing.
func _build_visual(stem: String) -> void:
	for c in visual.get_children():
		visual.remove_child(c)
		c.free()
	legs.clear()
	head = null
	toon = null
	coat = null
	_fleece = null   # --- art seat ---
	_coat_snap = true
	_stem = stem
	var young := stem != type
	var s := sockets(stem)
	var body: Node3D = null
	var ch := String(def.get("char", "cow" if type == "cow" else ""))
	# --- art seat --- the remade farm animals (and their young) are animated bodies too; a colour set per animal
	ch = ArtAnimals.model_for(type, ch, young)
	if ch != "" and HumanBody.available() and HumanBody.MODELS.has(ch):
		# an animated body (the Quaternius cow walks and grazes by itself)
		toon = HumanBody.new()
		visual.add_child(toon)
		toon.build({"char": ch, "coat": ArtAnimals.coat_for(ch, animal_id)})
		if toon.meshes.has("Fleece"):   # a sheep's fleece: its own mesh with the shape key "Shorn"
			_fleece = toon.meshes["Fleece"]
			_fleece_key = _fleece.find_blend_shape_by_name(&"Shorn")
		if _far:
			toon.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		var bp := DIR + stem + "_body.glb"
		if not young:
			bp = String(def.get("model", bp))
		body = Props.load_model(bp, _scale, 0.0)
	if toon:
		pass
	elif body:
		visual.add_child(body)
		_head_base = _vec(s.get("head", [0, 0.5, 0.3]))
		head = Node3D.new()
		head.position = _head_base
		visual.add_child(head)
		var hm := Props.load_model(DIR + stem + "_head.glb", _scale, 0.0)
		if hm:
			head.add_child(hm)
		for lp in s.get("legs", []):
			var leg := Node3D.new()
			leg.position = _vec(lp)
			visual.add_child(leg)
			var lm := Props.load_model(DIR + stem + "_leg.glb", _scale, 0.0)
			if lm:
				leg.add_child(lm)
			legs.append(leg)
		_add_coat(s)
	else:
		_fallback()
	_two_legged = legs.size() == 2
	_pecks = bool(def.get("peck", _two_legged))
	_swing = clampf(float(def.get("swing", 0.8 if _two_legged else 0.65)), 0.1, 1.2)   # row "swing" = how far the legs swing
	_leg_len = float(s.get("leg_length", 0.14)) * _scale
	if legs.size() > 0 and legs[0].position.y > 0.01:
		_leg_len = legs[0].position.y
	# a planted foot stays where it is: the body travels one stride while a leg sweeps from front to back
	_stride = maxf(0.04, 2.0 * _leg_len * sin(_swing))
	if def.has("gait") and not young:
		_stride = PI / clampf(float(def.gait), 2.0, 60.0)   # row "gait" = leg swing (radians) per metre walked
	# strolling pace: half the top speed, but never so fast that short legs turn into a blur
	_stroll = speed * 0.8 if toon else minf(speed * 0.5, _stride * 3.6)
	if def.has("stroll") and not young:
		_stroll = clampf(float(def.stroll), 0.1, 4.0)
	elif toon and ArtAnimals.STROLL.has(ch):   # --- art seat ---
		_stroll = float(ArtAnimals.STROLL[ch])
	_size = _vec(s.get("size", [0.5, 0.6, 0.6]))
	if _size.y <= 0.01:
		_size = Vector3(0.5, 0.6, 0.6)
	if young:
		var bh := float(s.get("baby_height", 0.0))
		var ah := float(s.get("adult_height", 0.0))
		_baby_ratio = clampf(bh / ah, 0.3, 1.0) if bh > 0.0 and ah > 0.0 else 0.6
		if toon:   # --- art seat --- an animated young model: its height against its parent's
			_baby_ratio = ArtAnimals.young_ratio(ch)
	_icon_y = _size.y + 0.4
	interact_radius = maxf(1.8, _size.z * 0.9 + 1.0)


func _vec(a: Variant) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2])) * _scale
	return Vector3.ZERO


## Stand-in for a species whose model files are not there yet: a soft blob in the row's
## "color" and "size" (so a new row is visible and usable before its art arrives).
func _fallback() -> void:
	var col := Color.WHITE
	var cs := String(def.get("color", {"cow": "#f4f4f4", "pig": "#f5b5c8"}.get(type, "#ffffff")))
	if Color.html_is_valid(cs):
		col = Color.html(cs)
	var sz := clampf(float(def.get("size", {"chicken": 0.35, "cow": 1.1, "pig": 0.7}.get(type, 0.5))), 0.2, 2.0)
	var b := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = sz * 0.5
	sm.height = sz
	b.mesh = sm
	b.material_override = Toon.mat(col, 0.0)
	b.position.y = sz * 0.7
	b.scale = Vector3(1, 0.9, 1.4)
	visual.add_child(b)


func _fed() -> bool:
	# --- farm seat --- fed AND watered at home; an animal waiting at the market is looked after by the dealer
	if place_key == "market" or place_key.begins_with("loose") or place_key.begins_with("lead:"):
		return true
	return FarmHouses.content_house(place_key, Game.abs_hours())


func _trough_pos() -> Vector3:
	return _eat_at


func update_state(d: Dictionary) -> void:
	_row = d
	_fed_now = _fed()
	var has_product := String(def.product) != ""
	if def.has("grow_days"):
		_ready_now = bool(d.get("grown", false))
		var g := clampf(float(d.get("growth", 0.0)) / maxf(0.01, float(def.grow_days)), 0.0, 1.0)
		_grow_k = 0.65 + 0.45 * (1.0 if _ready_now else g)
	else:
		_ready_now = has_product and bool(d.get("ready", false))
		_grow_k = 1.0
	# a baby born on the ranch: small with a big head, nothing to collect until it has grown up
	var age := clampf(Game._num(d.get("age"), 1.0), 0.0, 1.0)
	_baby = age < 1.0
	_label = Game.animal_label(d) if d.has("type") else ""
	_expecting = Game.is_expecting(d)
	# a young one wears its own baby model when the files are there (else: a small adult with a big head)
	var stem := type
	if _baby and (ResourceLoader.exists(DIR + type + "_baby_body.glb") or ArtAnimals.has_young(type, String(def.get("char", "")))):   # --- art seat --- or an animated young model
		stem = type + "_baby"
	if stem != _stem:
		var grew := _stem != type and stem == type and not _grow_snap
		var from_k := _grow_cur * _baby_ratio
		_build_visual(stem)
		if grew:
			# all grown up: swells from the young one's size to full size, with a little puff
			_grow_cur = from_k
			if is_inside_tree():
				Burst.spawn(get_parent(), global_position + Vector3(0, _size.y * 0.5, 0), Color("#fff3c4"), 14, 2.0, 0.14, 0.8, -2.0, 0.0)
	var young_model := _stem != type
	if _baby:
		_ready_now = false
		if young_model:
			# the baby files are newborn-sized already; it grows to just under its grown-up size
			_grow_k = lerpf(1.0, minf(1.35, (0.65 if def.has("grow_days") else 1.0) / _baby_ratio), age)
		else:
			_grow_k = (0.42 + 0.23 * age) if def.has("grow_days") else (0.45 + 0.55 * age)
	if head:
		head.scale = Vector3.ONE * (1.0 if young_model else lerpf(1.28, 1.0, age))
	if _grow_snap:
		_grow_snap = false
		_grow_cur = _grow_k
		visual.scale = Vector3.ONE * _grow_k
	_happy = int(d.get("pet", -1)) == Game.day
	var lbl := ready_icon.get_child(0) as Label3D
	if not _fed_now:
		ready_icon.visible = true
		lbl.text = "?"
		lbl.modulate = Color("#e67e22")
	else:
		ready_icon.visible = _ready_now
		lbl.text = "!" if has_product else "★"
		lbl.modulate = Color("#f1c40f")
	# someone petted it: a little heart for everyone (not on the first look at a joined world)
	var pets := int(d.get("pets", 0))
	if _pets_seen >= 0 and pets != _pets_seen:
		_show_love()
	_pets_seen = pets
	_coat_state(d, def)


func get_prompt(_p: Node) -> String:
	var nm := Defs.animal_name(type)
	# --- farm seat --- big animals go on a lead rope (FarmLead): at the market or loose E takes the rope,
	# at home E pets as before and holding E takes the rope; an animal on a rope leaves E to the places around
	var big := FarmLead.is_big(type)
	if place_key.begins_with("lead:"):
		return ""
	if place_key == "market":
		if big:
			return "E: Lead %s on the rope" % (_label if _label != "" else "the " + nm.to_lower())
		return "Your %s waits here (take it home from the market yard)" % nm
	if place_key.begins_with("loose"):
		if big:
			return "E: Lead %s on the rope" % (_label if _label != "" else "the " + nm.to_lower())
		return "E: Catch %s" % (_label if _label != "" else "the " + nm)
	return _home_prompt(nm)      # (its status card says "Hold E: lead it on the rope")


func _home_prompt(nm: String) -> String:
	if not _fed():
		var now := Game.abs_hours()
		var missing := "feed and water" if not FarmHouses.fed(place_key, now) and not FarmHouses.watered(place_key, now) else ("feed" if not FarmHouses.fed(place_key, now) else "water")
		return "%s %s! The %s needs %s." % ["Hungry" if missing != "water" else "Thirsty", Game.baby_name(type) if _baby else nm, FarmHouses.label(place_key), missing]
	if _baby:
		return "E: Pet %s (%s)" % [_label, "happy today, growing up" if _happy else "growing up"]
	if _expecting and not _ready_now:
		return "E: Pet %s (%s%s)" % [_label, "happy today, " if _happy else "", "sitting on an egg" if Game.hatches(type) else "a baby is on the way"]
	if def.has("grow_days"):
		if _ready_now:
			return "E: Pet the grown %s (sell it at Bramble Livestock & Feed)" % nm
		return "E: Pet the %s (%s)" % [nm, "happy today, still growing" if _happy else "still growing"]
	if _ready_now:
		return "E: " + Defs.animal_collect_text(type)
	var wait := Defs.animal_wait_text(type)
	if _happy:
		wait = "happy today" if wait == "" else "happy today, " + wait
	return ("E: Pet the %s (%s)" % [nm, wait]) if wait != "" else "E: Pet the %s" % nm


func interact(p: Node) -> void:
	if place_key.begins_with("lead:"):
		return
	if FarmLead.is_big(type) and (place_key == "market" or place_key.begins_with("loose")):   # --- farm seat --- the rope
		Game.request("farm_lead", [animal_id])
		return
	if place_key.begins_with("loose"):   # --- farm seat --- a loose bird is caught and carried home
		Game.request("farm_catch", [animal_id])
		return
	if FarmLead.is_big(type):   # --- farm seat --- still holding E a moment later: it goes on the rope
		var id := animal_id
		get_tree().create_timer(0.55).timeout.connect(func() -> void:
			if Input.is_action_pressed("interact") and is_instance_valid(self):
				Game.request("farm_lead", [id]))
	# the host decides: collect what is ready, otherwise this is a pat
	Game.request("collect", [animal_id])
	var w := get_tree().get_first_node_in_group("world")
	if w:
		w.play_sfx(String(def.get("sound", type)), global_position)
	if p and p.rig:
		p.rig.play_emote("wave")


# ------------------------------------------------------------------ host: walking around the pen
func _pick_target() -> void:
	_at_trough = false
	var x0 := pen.position.x + 1.0
	var x1 := maxf(x0, pen.end.x - 1.0)
	var z0 := pen.position.y + 1.0
	var z1 := maxf(z0, pen.end.y - 1.0)
	if _fed_now and randf() < 0.22:
		# wander over to the trough for a bite (--- farm seat --- it stands on the trough's yard side)
		var tp := _trough_pos() + _eat_side * randf_range(0.8, 1.2) + Vector3(_eat_side.z, 0.0, _eat_side.x) * randf_range(-0.7, 0.7)
		target = Vector3(clampf(tp.x, x0, x1), 0.0, clampf(tp.z, z0, z1))
		_at_trough = true
		return
	# a few tries; keep the spot farthest from where the others are heading (no piling up)
	var best := Vector3(randf_range(x0, x1), 0.0, randf_range(z0, z1))
	var best_d := -1.0
	var others: Array = get_parent().get_children() if get_parent() else []
	for i in 4:
		var c := Vector3(randf_range(x0, x1), 0.0, randf_range(z0, z1))
		var near := 99.0
		for o in others:
			var oa := o as Animal
			if oa and oa != self:
				near = minf(near, minf(c.distance_to(oa.target), c.distance_to(oa.position)))
		if near > best_d:
			best_d = near
			best = c
		if near > 2.5:
			break
	target = best


func _scan_cars() -> void:
	# scatter away from fast cars (birds panic the most)
	for v in get_tree().get_nodes_in_group("vehicles"):
		var car := v as Vehicle
		if car and car.global_position.distance_to(global_position) < 9.0 and car.net_velocity().length() > 4.0:
			var away := (global_position - car.global_position)
			away.y = 0.0
			if away.length() < 0.01:
				away = Vector3(1, 0, 0)
			var p := global_position + away.normalized() * 6.0
			target = Vector3(clampf(p.x, pen.position.x + 1.0, pen.end.x - 1.0), 0.0, clampf(p.z, pen.position.y + 1.0, pen.end.y - 1.0))
			idle_t = 0.0
			_flee_t = 1.5
			_at_trough = false
			return


func host_step(delta: float) -> void:
	if place_key.begins_with("veh:"):
		return
	if place_key.begins_with("lead:"):   # --- farm seat --- on a rope: it walks behind its player
		_lead_step(delta)
		return
	_scan_t -= delta
	_flee_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_scan_cars()
	var fleeing := _flee_t > 0.0
	var want := 0.0
	if idle_t > 0.0 and not fleeing:
		idle_t -= delta
		if _at_trough:
			var tp := _trough_pos()
			rotation.y = rotate_toward(rotation.y, atan2(-(tp.x - position.x), -(tp.z - position.z)), 2.4 * delta)
	else:
		var to := target - position
		to.y = 0.0
		var dist := to.length()
		if dist < 0.35:
			if fleeing:
				idle_t = 0.0
				_pick_target()
				_at_trough = false
			else:
				idle_t = randf_range(3.5, 7.0) if _at_trough else randf_range(2.5, 9.0)
				if not _at_trough:
					_pick_target()
					# stay put for the pause; the new spot is walked to afterwards
				else:
					target = position
		else:
			# turn first, then walk the way it faces: no sideways sliding
			var want_yaw := atan2(-to.x, -to.z)
			rotation.y = rotate_toward(rotation.y, want_yaw, (7.0 if fleeing else 2.6) * delta)
			var align := clampf(cos(angle_difference(rotation.y, want_yaw)), 0.0, 1.0)
			var top := speed * float(def.get("flee", 3.0 if _two_legged else 2.2)) if fleeing else _stroll
			want = top * align * align * clampf(dist / 0.9, 0.3, 1.0)
	_v = move_toward(_v, want, (7.0 if fleeing else 1.8) * delta)
	if _v > 0.001:
		position += Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * _v * delta
		if _walk_in:   # --- farm seat --- still on its way in: no fence keeps it out yet
			_walk_in = not pen.grow(-0.3).has_point(Vector2(position.x, position.z))
		else:
			position.x = clampf(position.x, pen.position.x + 0.5, maxf(pen.position.x + 0.5, pen.end.x - 0.5))
			position.z = clampf(position.z, pen.position.y + 0.5, maxf(pen.position.y + 0.5, pen.end.y - 0.5))
	if _at_trough and idle_t <= 0.0 and target.distance_to(position) < 0.36 and not fleeing:
		_pick_target()


# --- farm seat --- riding in a vehicle (FarmLead): stand in its bed, facing forward, side by side
var _ride_car: Node3D = null
var _walk_in := false
var _ride_slot := 0


func _ride() -> void:
	var vname := place_key.substr(4)
	if _ride_car == null or not is_instance_valid(_ride_car) or String(_ride_car.name) != vname:
		var w := get_tree().get_first_node_in_group("world")
		_ride_car = w.call("get_vehicle", vname) as Node3D if w != null else null
		_ride_slot = 0
		for a: Dictionary in FarmLead.riding(vname):
			if int(a.id) < animal_id:
				_ride_slot += 1
	var car := _ride_car as Vehicle
	if car == null or car.cargo_root == null:
		return
	var bed: Dictionary = car.cargo_bed()
	var holder := car.cargo_root.get_parent() as Node3D
	if holder == null:
		return
	var size: Vector2 = bed.get("size", Vector2(1.0, 1.0))
	var cols := 2
	var local := Vector3((float(_ride_slot % cols) - 0.5) * size.x * 0.5, 0.0, (floorf(float(_ride_slot) / float(cols)) - 0.5) * minf(size.y * 0.5, 1.4))
	var bp: Vector3 = bed.get("pos", Vector3.ZERO)
	var xf: Transform3D = holder.global_transform * car.cargo_root.transform * Transform3D(Basis(), bp + local)
	global_position = xf.origin
	rotation.y = atan2(-car.global_transform.basis.z.x, -car.global_transform.basis.z.z) + PI


# --- farm seat --- on a lead rope (FarmLead): keep about two metres behind the player, at his pace
func _lead_step(delta: float) -> void:
	var pn := Game._player_node(place_key.substr(5).to_int()) as Node3D
	if pn == null:
		return
	var pp := pn.global_position
	var to := Vector3(pp.x - position.x, 0.0, pp.z - position.z)
	var dist := to.length()
	var want := 0.0
	if dist > FarmLead.BEHIND + 0.25:
		var want_yaw := atan2(-to.x, -to.z)
		rotation.y = rotate_toward(rotation.y, want_yaw, 8.0 * delta)
		var align := clampf(cos(angle_difference(rotation.y, want_yaw)), 0.2, 1.0)
		want = clampf((dist - FarmLead.BEHIND) * 3.5, 0.0, 9.0) * align
	_v = move_toward(_v, want, 14.0 * delta)
	if _v > 0.001:
		position += Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * _v * delta
		position.y = MapBuilder.height(position.x, position.z)
	target = position
	idle_t = 1.0
	_at_trough = false


# ------------------------------------------------------------------ clients: follow the host
func _set_net_target(v: Vector3) -> void:
	net_target = v
	if not _nt_have:
		# the first word from the host: appear there instead of zipping across the pen
		_nt_have = true
		_nt_since = 0.0
		_nt_from = v
		_nt_to = v
		_nt_t = 0.0
		if is_inside_tree() and not multiplayer.is_server():
			position = v
			_last_pos = v
			_snap_yaw = true
		return
	# glide from where we are to the new spot over (a little more than) one update interval
	_nt_dur = clampf(_nt_since * 1.15, 0.14, 0.6)
	_nt_since = 0.0
	_nt_from = position
	_nt_to = v
	_nt_t = 0.0


func _follow_net(delta: float) -> void:
	_nt_t += delta
	_nt_since += delta
	position = _nt_from.lerp(_nt_to, minf(_nt_t / _nt_dur, 1.0))
	if _snap_yaw:
		_snap_yaw = false
		rotation.y = net_yaw
		_last_yaw = net_yaw
	else:
		rotation.y = lerp_angle(rotation.y, net_yaw, 1.0 - exp(-8.0 * delta))


# ------------------------------------------------------------------ everyone: how it moves
func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if place_key.begins_with("veh:"):
		_ride()   # --- farm seat --- every PC stands it in the vehicle's bed itself (smooth at any speed)
		_last_pos = position     # it stands still in there (no walking legs)
		_last_yaw = rotation.y
	elif not multiplayer.is_server():
		_follow_net(delta)
	if _far:
		_last_pos = position
		_last_yaw = rotation.y
		return
	_clock += delta
	# what really happened this frame drives the animation (same on host and clients)
	var step := Vector2(position.x - _last_pos.x, position.z - _last_pos.z).length()
	var turn := absf(angle_difference(_last_yaw, rotation.y))
	_last_pos = position
	_last_yaw = rotation.y
	_spd = lerpf(_spd, step / delta, 1.0 - exp(-10.0 * delta))
	var was_moving := moving
	moving = _spd > 0.08
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta * 5.0)
	_still_t = 0.0 if moving else _still_t + delta
	_grow_cur = lerpf(_grow_cur, _grow_k, 1.0 - exp(-3.0 * delta))
	# standing animals breathe (the animated cow has its own idle)
	var breath := 0.0 if toon else sin(_clock * 2.4) * 0.02 * (1.0 - _walk)
	visual.scale = Vector3(_grow_cur, _grow_cur * (1.0 + breath), _grow_cur)
	_happy_t = maxf(0.0, _happy_t - delta)
	var hop := sin((1.0 - _happy_t / 0.5) * PI) * 0.14 if _happy_t > 0.0 else 0.0
	if ready_icon.visible:
		ready_icon.position.y = (_icon_y - 0.4) * visual.scale.y + 0.4 + sin(_clock * 3.0) * 0.04   # stays just above a small young one too
	_pick_idle_action(delta)
	if toon:
		if moving and not was_moving:
			toon.set("_emote_t", 0.0)   # stop grazing the moment it walks off
		_eat_cd -= delta
		if _act == "eat" and _still_t > 0.6 and _eat_cd <= 0.0 and _happy_t <= 0.0:
			toon.play_emote("eat")
			_eat_cd = 1.15
		toon.animate(delta, Vector3(0, 0, _spd if moving else 0.0), true, "walk", "")
		return
	# legs step by the distance covered (plus a little shuffle when turning on the spot);
	# a running animal takes longer, bouncier strides instead of blurring its legs
	_turn_k = lerpf(_turn_k, clampf(turn / delta / 2.0, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	var run := clampf(_spd / maxf(0.05, _stroll), 1.0, 12.0)
	phase += (step + turn * 0.12) / maxf(0.02, _stride * visual.scale.x * pow(run, 0.7)) * PI
	var act := maxf(_walk, _turn_k * 0.45)
	var reach := sin(minf(1.25, _swing * pow(run, 0.15)) * act)
	# shaped so that a planted foot travels back exactly as fast as the body moves forward
	var sw := asin(0.96 * sin(phase)) / asin(0.96)
	var cs := cos(phase)
	for i in legs.size():
		var k := (1.0 if i % 2 == 0 else -1.0) * (1.0 if i < 2 else -1.0)
		legs[i].rotation.x = asin(clampf(reach * sw * k, -1.0, 1.0))
		legs[i].scale.y = 1.0 - 0.16 * maxf(0.0, -k * cs) * act   # the leg swinging forward is picked up
	# hips sink a little as the legs spread, so planted feet stay on the ground
	var dip := _leg_len * visual.scale.y * (1.0 - sqrt(maxf(0.0, 1.0 - reach * reach * sw * sw)))
	visual.position.y = hop - dip + absf(sin(phase)) * 0.03 * clampf(run - 1.0, 0.0, 1.0) * _walk
	visual.rotation.z = sin(phase) * float(def.get("waddle", 0.09 if _two_legged else 0.035)) * _walk
	if head:
		var pitch := sin(phase * 2.0) * 0.05 * _walk
		var yaw := 0.0
		if _walk < 0.3:
			match _act:
				"eat":
					if _pecks:
						pitch = pow(maxf(0.0, sin(_clock * 6.5)), 3.0) * 0.85
					else:
						pitch = 0.62 + sin(_clock * 9.0) * 0.06
				"look":
					yaw = sin(_clock * 1.4) * 0.55
					pitch = -0.06
				"sad":
					pitch = 0.34 + sin(_clock * 1.1) * 0.03
		var k := 1.0 - exp(-9.0 * delta)
		head.rotation.x = lerp_angle(head.rotation.x, pitch, k)
		head.rotation.y = lerp_angle(head.rotation.y, yaw, k)
		# birds push the head forward with every step
		head.position.z = _head_base.z + (sin(phase * 2.0) * 0.022 * _walk if _two_legged else 0.0)
	if coat or _fleece:   # --- art seat --- or the fleece of an animated sheep
		_coat_step(delta)


## Standing animals keep busy: graze / peck, look around, or just stand. Hungry ones hang
## their heads. Next to the trough they eat.
func _pick_idle_action(delta: float) -> void:
	if moving or _still_t < 0.45:
		_act = ""
		_act_t = 0.0
		return
	if not _fed_now:
		_act = "sad"
		return
	if position.distance_to(_trough_pos() + _eat_side) < 1.3:
		_act = "eat"
		return
	_act_t -= delta
	if _act_t <= 0.0 or _act == "" or _act == "sad":
		var r := randf()
		if r < 0.45:
			_act = "eat"
			_act_t = randf_range(2.0, 4.0)
		elif r < 0.7:
			_act = "look"
			_act_t = randf_range(1.6, 2.8)
		else:
			_act = "stand"
			_act_t = randf_range(1.0, 2.5)


# ------------------------------------------------------------------ petting: a heart and a happy hop
func _show_love() -> void:
	if not is_inside_tree():
		return
	_happy_t = 0.5
	var cam := get_viewport().get_camera_3d()
	var face := 0.0
	if cam:
		var to := cam.global_position - global_position
		face = atan2(to.x, to.z) - rotation.y
	for i in 3:
		var h := _make_heart()
		add_child(h)
		var big := i == 0
		var x := 0.0 if big else (0.22 if i == 1 else -0.2)
		h.rotation.y = face
		h.position = Vector3(0, _size.y * visual.scale.y + 0.25, 0) + Vector3(cos(face), 0, -sin(face)) * x
		h.scale = Vector3.ONE * 0.05
		var full := 1.0 if big else 0.5
		var wait := 0.0 if big else 0.12 * i
		var tw := h.create_tween()
		tw.tween_interval(wait)
		tw.tween_property(h, "scale", Vector3.ONE * full * 1.2, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(h, "scale", Vector3.ONE * full, 0.1)
		tw.parallel().tween_property(h, "position:y", h.position.y + (0.7 if big else 0.5), 1.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(h, "scale", Vector3.ONE * 0.01, 0.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(h.queue_free)


static func _make_heart() -> Node3D:
	var root := Node3D.new()
	var m := Toon.mat(Color("#e8425a"), 0.0, 0.6)
	for sx in [-1.0, 1.0]:
		var lobe := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.078
		sm.height = 0.156
		sm.radial_segments = 12
		sm.rings = 6
		lobe.mesh = sm
		lobe.material_override = m
		lobe.position = Vector3(0.062 * sx, 0.045, 0)
		lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lobe)
	var tip := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.132
	cm.bottom_radius = 0.0
	cm.height = 0.2
	cm.radial_segments = 12
	tip.mesh = cm
	tip.material_override = m
	tip.position = Vector3(0, -0.075, 0)
	tip.scale = Vector3(1, 1, 0.6)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tip)
	return root


# ---- optional wool coat: <type>_coat.glb + a "coat" socket. Shorn off when collected, grows back until the next shearing.
var coat: Node3D = null
var _fleece: MeshInstance3D = null   # --- art seat --- the animated sheep's fleece ("Shorn" shape key)
var _fleece_key := -1
var _fleece_k := 1.0
var _coat_ready := false
var _coat_snap := true
var _coat_next := 0.0
var _coat_every := 8.0


func _add_coat(s: Dictionary) -> void:
	var p := DIR + _stem + "_coat.glb"
	if not s.has("coat") or not ResourceLoader.exists(p):
		return
	var cm := Props.load_model(p, _scale, 0.0)
	if cm == null:
		return
	coat = Node3D.new()
	coat.position = _vec(s.coat)
	visual.add_child(coat)
	coat.add_child(cm)


func _coat_state(d: Dictionary, adef: Dictionary) -> void:
	if coat == null and _fleece == null:
		return
	var was_ready := _coat_ready
	_coat_ready = bool(d.get("ready", false))
	_coat_next = float(d.get("next", 0.0))
	_coat_every = maxf(0.5, float(adef.get("every_h", 8.0)))
	var full := (coat.visible and coat.scale.x > 0.9) if coat else _fleece_k > 0.9
	if was_ready and not _coat_ready and is_inside_tree() and full:
		Burst.spawn(get_parent(), global_position + Vector3(0, 0.55, 0), Color("#fffaf0"), 16, 2.2, 0.16, 0.9, -2.5, 0.0)   # tufts fly


func _coat_step(delta: float) -> void:
	# 0 = freshly shorn (coat tucked away), 1 = full fleece
	var g := 1.0 if _coat_ready else clampf(1.0 - (_coat_next - Game.abs_hours()) / _coat_every, 0.0, 0.9)
	if _fleece:   # --- art seat --- the fleece grows back through its shape key and hides when freshly shorn
		_fleece_k = g if _coat_snap else lerpf(_fleece_k, g, 1.0 - exp(-4.0 * delta))
		_coat_snap = false
		if _fleece_key >= 0:
			_fleece.set_blend_shape_value(_fleece_key, 1.0 - _fleece_k)
		_fleece.visible = _fleece_k > 0.08
		return
	var k := lerpf(0.6, 1.0, g)
	coat.scale = Vector3.ONE * k if _coat_snap else coat.scale.lerp(Vector3.ONE * k, 1.0 - exp(-4.0 * delta))
	_coat_snap = false
	coat.visible = coat.scale.x > 0.63
