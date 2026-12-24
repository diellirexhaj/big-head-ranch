class_name Player
extends CharacterBody3D
## Big-head rancher. Owner-authoritative movement; remotes interpolate snapshots.

const WALK := 4.2
const RUN := 7.2
const JUMP := 6.0
const GRAVITY := 18.0
const SEND_RATE := 1.0 / 20.0
const INTERP_DELAY := 0.12
const STATES: Array[String] = ["walk", "drive", "sit", "sleep", "carry", "ragdoll", "fish"]

var peer_id: int = 1
var is_local: bool = false
var is_bot: bool = false
var display_name: String = ""

var rig: CharacterRig
var name_label: Label3D
var cam_root: Node3D
var cam_yaw: Node3D
var cam_pitch: Node3D
var spring: SpringArm3D
var camera: Camera3D
var first_person := false
var _yaw := 0.0
var _pitch := -0.25
var _facing := 0.0

var state := "walk"
var _warned_hunger := false
var _warned_energy := false
var hunger := 100.0
var energy := 100.0
var seat_vehicle: Node = null
var _pfx: PostFX = null   # the painted-look pass on our own camera (speed lines)
var seat_index := -1
var carrying := ""
var carry_visual: Node3D = null
var _carry_box := AABB()      # the carried thing's bounds in its own space (to grip it right)
var fishing: FishingSession = null
var _remote_rod: Node3D = null

# ragdoll
var ragdoll_t := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _throw_charge := 0.0
var _charging := false

# networking
var _send_t := 0.0
var _snaps: Array = []  # [t, pos, yaw, state_idx, vel]
var _net_vel := Vector3.ZERO
var _rx_clock := Net.SteadyClock.new()   # steady time stamps for the snapshots (see Net.SteadyClock)
var _render_t := 0.0                     # which moment of the past is being shown
var _tx_clock := 0.0                     # the time written on the positions we send (see _send_state)
var interact_target: Node = null

# bot
var bot: Node = null
var build: BuildMode = null
var voice: VoiceChat = null
var voice_out: VoiceChat.VoiceOut = null
var talk_icon: Label3D
var _life: LifeMoves = null   # life seat: getting into bed, scooping snow, picking things up (null when off)


func setup(id: int, pname: String, app: Dictionary, local: bool) -> void:
	peer_id = id
	name = str(id)
	display_name = pname
	is_local = local
	set_multiplayer_authority(id)
	# local player = layer 2 (cars collide with it); remote players = layer 8 (snowballs only),
	# so a driver's car never slams into a friend's interpolated capsule like a wall.
	collision_layer = 2 if local else 128
	collision_mask = (1 | 4 | 64) if local else 0
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.5
	cs.shape = cap
	cs.position = Vector3(0, 0.75, 0)
	add_child(cs)
	rig = CharacterRig.new()
	rig.name = "Rig"
	rig.rotation.y = PI
	add_child(rig)
	rig.build(app)
	rig.footfall.connect(_on_footfall)
	if not local:
		Props.set_vis_range(rig, 240.0)
	name_label = preload("res://scripts/ui/ui_kit.gd").label3d(pname, 0.18, 60.0)   # --- art seat --- the kit's world label (friends' names reach further)
	name_label.position = Vector3(0, 1.85, 0)
	add_child(name_label)
	if is_local:
		add_to_group("local_player")
		name_label.visible = false
		_make_camera()
		is_bot = Settings.cl_bot
		build = BuildMode.new()
		build.player = self
		add_child(build)
		voice = VoiceChat.new()
		voice.name = "Voice"
		voice.player = self
		add_child(voice)
		if is_bot:
			bot = preload("res://scripts/bot_brain.gd").new()
			bot.name = "Bot"
			add_child(bot)
	talk_icon = Label3D.new()
	talk_icon.text = "((( talking )))"
	talk_icon.font_size = 40
	talk_icon.outline_size = 10
	talk_icon.pixel_size = 0.004
	talk_icon.modulate = Color("#2ecc71")
	talk_icon.outline_modulate = Color("#123a24")
	talk_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	talk_icon.position = Vector3(0, 2.1, 0)
	talk_icon.visible = false
	add_child(talk_icon)
	add_to_group("players")
	Game.carry_changed_for.connect(_on_carry_changed)
	Game.backpack_changed.connect(_on_backpack_changed)
	Game.seats_changed.connect(_on_seats_changed)
	_on_carry_changed(peer_id, Game.carry.get(peer_id, ""))
	_on_backpack_changed(peer_id)
	if LifeExt.ON:
		_life = LifeMoves.attach(self)


func _on_footfall(running: bool) -> void:
	if not running or seat_vehicle or state != "walk":
		return
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("spawn_puff"):
		w.spawn_puff(global_position + Vector3(0, 0.05, 0), Color(0.96, 0.97, 1.0), 0.45)


func set_appearance(app: Dictionary) -> void:
	rig.build(app)
	if not is_local:
		Props.set_vis_range(rig, 240.0)
	if is_local and first_person:
		rig.set_first_person(true)
	_on_carry_changed(peer_id, carrying)
	_on_backpack_changed(peer_id)


func _make_camera() -> void:
	cam_root = Node3D.new()
	cam_root.name = "CamRoot"
	cam_root.top_level = true
	add_child(cam_root)
	cam_yaw = Node3D.new()
	cam_root.add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)
	spring = SpringArm3D.new()
	spring.spring_length = 4.2
	spring.collision_mask = 1
	spring.margin = 0.2
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	spring.shape = sph
	cam_pitch.add_child(spring)
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.far = [380.0, 750.0, 900.0][clampi(Settings.graphics_preset, 0, 2)]
	camera.near = 0.08
	spring.add_child(camera)
	camera.current = true
	_yaw = rotation.y
	if ResourceLoader.exists("res://scenes/fx/post_fx.tscn"):
		var pfx: Node = load("res://scenes/fx/post_fx.tscn").instantiate()
		camera.add_child(pfx)
		_pfx = pfx as PostFX
		if pfx.has_method("apply_preset"):
			pfx.apply_preset(Settings.graphics_preset)
		if pfx.has_method("set_strength"):
			pfx.set_strength(Settings.fx_strength)
		Events.settings_changed.connect(func() -> void:
			if is_instance_valid(pfx):
				pfx.apply_preset(Settings.graphics_preset)
				if pfx.has_method("set_strength"):
					pfx.set_strength(Settings.fx_strength)
			if is_instance_valid(camera):
				camera.fov = Settings.fov
				camera.far = [380.0, 750.0, 900.0][clampi(Settings.graphics_preset, 0, 2)])


# ======================================================================== input
func _unhandled_input(event: InputEvent) -> void:
	if not is_local or is_bot:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if CockpitCam.look(self, event.relative):   # --- carint seat --- seat view: the head turns inside the car
			return
		_yaw -= event.relative.x * Settings.mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * Settings.mouse_sensitivity * (-1.0 if Settings.invert_y else 1.0), -1.35, 1.2)
	elif event.is_action_pressed("camera_toggle"):
		first_person = not first_person
		rig.set_first_person(first_person)
	elif event.is_action_pressed("interact"):
		if state == "fish" and fishing:
			fishing.press()
		else:
			_do_interact()
	elif event.is_action_pressed("drop_item") and state == "fish":
		stop_fishing()
	elif event.is_action_pressed("throw") and carrying.begins_with("food:") and state == "walk" and not ui_blocked():
		_bite()
	elif event.is_action_pressed("flop") and state == "walk":
		start_ragdoll_local(velocity, Vector3(0, 2, 0) - global_transform.basis.z * 60.0)
	elif event.is_action_pressed("emote_wave") and state == "walk":
		if not ItemsCarry.try_give(self):   # --- items seat --- G with something in the hands: offer it to the friend in front of you
			_emote("wave")
	elif event.is_action_pressed("emote_dance") and state == "walk":
		_emote("dance")
	elif event.is_action_pressed("emote_cheer") and state == "walk" and not seat_vehicle:
		_emote("cheer")
	elif event.is_action_pressed("shove") and state == "walk" and not seat_vehicle and (build == null or not build.active) and not GunNet.in_hand(self) and not ItemsPlace.claims_mouse(self) and not SocialBox.boxing(self):   # --- guns seat ---: right mouse aims a gun   # --- items seat ---: with a load, right mouse shows where it will go   # --- social seat ---: right mouse is the hook in the ring
		_shove()
	elif event.is_action_pressed("drop_item") and carrying != "":
		Game.request("drop_carry")
	elif event.is_action_pressed("drop_item") and not FarmLead.led_by(Net.my_id()).is_empty():   # --- farm seat --- X lets go of the lead rope
		Game.request("farm_letgo")
	elif event.is_action_pressed("backpack") and state == "walk" and not ui_blocked():
		Game.request("stash")
	elif event.is_action_pressed("build_mode") and state == "walk" and not seat_vehicle:
		build.toggle()
	elif event.is_action_pressed("cycle_seed"):
		var w := get_tree().get_first_node_in_group("world")
		if w:
			w.cycle_seed()


func ui_blocked() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not is_bot


# ======================================================================== main loop
func _physics_process(delta: float) -> void:
	if is_local:
		_local_physics(delta)


func _process(delta: float) -> void:
	if not is_local:
		_remote_update(delta)   # once per drawn frame, so other players move evenly at any frame rate
	var vel_local := Vector3.ZERO
	var v := velocity if is_local else _net_vel
	if rig:
		vel_local = rig.global_transform.basis.inverse() * v
	var anim_state := state
	if (state == "walk" and carrying != "" and not carrying.begins_with("food:")) or state == "fish":
		anim_state = "carry"
		if state == "fish" and rig:
			rig.carry_mode = "rod"
		elif rig and rig.carry_mode == "rod":
			rig.carry_mode = "front"
	if not is_local:
		# show a rod in other players' hands while they fish
		if state == "fish" and _remote_rod == null:
			_remote_rod = FishingSession.make_rod()
			add_child(_remote_rod)
		elif state != "fish" and _remote_rod != null:
			_remote_rod.queue_free()
			_remote_rod = null
	if seat_vehicle and is_instance_valid(seat_vehicle):
		anim_state = "drive" if seat_index == 0 else "sit"
		global_transform = seat_vehicle.seat_transform(seat_index)
		if rig:
			rig.seat_type = (seat_vehicle as Vehicle).vtype
			rig.steer = (seat_vehicle as Vehicle).steer / maxf(float((seat_vehicle as Vehicle).def.get("steer", 0.55)), 0.1)
			# --- carint seat --- a modelled cabin: hands on its real wheel, legs fitted to its floor
			var cabin: CarInterior = (seat_vehicle as Vehicle).interior
			rig.car_wheel = cabin if seat_index == 0 else null
			rig.seat_legroom = cabin.legroom(seat_index) if cabin else -1.0
	elif rig and rig.seat_type != "":
		rig.seat_type = ""
		rig.steer = 0.0
		rig.car_wheel = null   # --- carint seat ---
		rig.seat_legroom = -1.0
	if rig:
		if _life:
			anim_state = _life.pre_animate(anim_state, delta)
		rig.animate(delta, vel_local, is_on_floor() if is_local else _remote_on_floor(delta, v.y), anim_state, energy)
		_place_carry()
	if talk_icon:
		if is_local:
			talk_icon.visible = false
		else:
			talk_icon.visible = voice_out != null and Time.get_ticks_msec() / 1000.0 - voice_out.last_t < 0.35
	if is_local:
		_update_camera(delta)
		_update_needs(delta)
		_near_t -= delta
		_update_interact_target(true)
		if seat_vehicle and global_position.x > 95.0:
			Settings.tutorial_event("drive")


## Other players: are their feet on the ground? Read from how fast they move up or down, so
## everyone sees the jump and the landing. Rising then slowing = still in the air (top of a jump).
var _remote_air := 0.0
func _remote_on_floor(delta: float, vy: float) -> bool:
	if vy > 2.5:
		_remote_air = 0.35
	elif vy < -3.2:
		_remote_air = 0.06
	else:
		_remote_air = maxf(0.0, _remote_air - delta)
	return _remote_air <= 0.0


func _local_physics(delta: float) -> void:
	_teleport_guard()
	if _life and state != "ragdoll" and _life.hold_physics(delta):
		_send_state(delta)
		return
	if state == "ragdoll":
		ragdoll_t += delta
		global_position = rig.ragdoll_center() - Vector3(0, 0.5, 0)
		velocity = Vector3.ZERO
		if (ragdoll_t > 2.2 and rig.ragdoll_speed() < 0.6) or ragdoll_t > 7.0:
			_get_up()
		_send_state(delta)
		return
	if SocialBox.hold(self, delta):   # --- social seat --- in the boxing ring the ring moves the boxer (no jump, no snowballs)
		_send_state(delta)
		return
	if seat_vehicle:
		velocity = Vector3.ZERO
		_send_state(delta)
		return
	if state == "fish":
		velocity = Vector3.ZERO
		var fmove := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3
		if (fmove or Input.is_action_just_pressed("jump")) and not ui_blocked():
			stop_fishing()
		_send_state(delta)
		return
	if state == "sit":   # on a sofa, chair or booth (StoreInteriors seats): move or jump to stand up
		velocity = Vector3.ZERO
		var up_move := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3
		if (up_move or Input.is_action_just_pressed("jump")) and not ui_blocked():
			state = "walk"
		_send_state(delta)
		return
	if state == "sleep":
		var any_move := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.2
		if any_move and not ui_blocked():
			state = "walk"
			Game.request("sleep", [false])
		_send_state(delta)
		return
	var input := Vector2.ZERO
	var want_jump := false
	var sprint := false
	if is_bot and bot:
		input = bot.move_input
		want_jump = bot.want_jump
		sprint = bot.want_sprint
		_yaw = bot.want_yaw
	elif not ui_blocked():
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		want_jump = Input.is_action_just_pressed("jump")
		sprint = Input.is_action_pressed("sprint")
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if WheelKeys.is_open:   # --- ui2 seat --- the right stick picks on the wheel instead
			look = Vector2.ZERO
		_yaw -= look.x * delta * 2.6
		_pitch = clampf(_pitch - look.y * delta * 2.0, -1.35, 1.2)
	var basis_y := Basis(Vector3.UP, _yaw)
	var dir := basis_y * Vector3(input.x, 0, input.y)
	var speed := RUN if sprint and energy > 5.0 else WALK
	if carrying != "" and not ItemsCarry.may_run(carrying):   # --- items seat --- a load is walked; a heavy thing is pushed slowly (two carry it at walking speed)
		speed = minf(speed, WALK) * ItemsCarry.pace(self)
	if energy < 15.0:
		speed *= 0.7
	if hunger <= 0.0:
		speed *= 0.8
	var target := dir * speed
	var accel := 14.0 if is_on_floor() else 3.5
	velocity.x = lerpf(velocity.x, target.x, 1.0 - exp(-accel * delta))
	velocity.z = lerpf(velocity.z, target.z, 1.0 - exp(-accel * delta))
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		_fall_speed = minf(_fall_speed, velocity.y)
	elif want_jump:
		velocity.y = JUMP
		rig.jump_stretch()
	# face direction of motion (TP) or camera (FP)
	if first_person or GunNet.faces_aim(self):   # --- guns seat ---: aiming turns the body with the camera
		_facing = _yaw
	elif dir.length() > 0.1:
		_facing = lerp_angle(_facing, atan2(-dir.x, -dir.z), 1.0 - exp(-7.5 * delta))  # smooth turns
	rotation.y = _facing
	move_and_slide()
	# landing
	if is_on_floor() and not _was_on_floor:
		if _fall_speed < -15.0:
			start_ragdoll_local(Vector3(velocity.x, _fall_speed * 0.3, velocity.z), Vector3.ZERO)
		else:
			rig.land(-_fall_speed * 0.4)
			if _fall_speed < -6.0:
				var w := get_tree().get_first_node_in_group("world")
				if w and w.has_method("spawn_puff"):
					w.spawn_puff(global_position + Vector3(0, 0.05, 0), Color(0.96, 0.97, 1.0), 0.8)
		_fall_speed = 0.0
	_was_on_floor = is_on_floor()
	# vehicle hits
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var col := c.get_collider()
		if col is Vehicle or col is TrafficCar:
			var cv: Vector3 = col.net_velocity()
			var rel := cv - velocity
			if rel.length() > 6.0 and cv.length() > 5.0:
				start_ragdoll_local(cv * 0.8 + Vector3(0, 4, 0), cv * 25.0)
				break
	if global_position.y < -30.0:
		global_position = Vector3(-130, 3, 0)
		velocity = Vector3.ZERO
	# snowball throwing
	var throw_held := Input.is_action_pressed("throw") and not ui_blocked() and not WheelKeys.is_open   # --- ui2 seat --- a click on the wheel is not a throw
	if is_bot and bot:
		throw_held = bot.want_throw
	if build and build.active:
		throw_held = false
	if ItemsPlace.quiet():   # --- items seat --- the left mouse button is placing a thing, not throwing
		throw_held = false
	if GunNet.in_hand(self):   # --- guns seat ---: left mouse fires the gun instead of a snowball
		throw_held = false
	if throw_held and carrying == "":
		if not _charging and _life:
			_life.start_scoop()
		_charging = true
		_throw_charge += delta
	elif _charging:
		_charging = false
		_throw_snowball(_throw_charge >= 0.7)
		_throw_charge = 0.0
	_send_state(delta)


func _get_up() -> void:
	var p := rig.ragdoll_center()
	rig.stop_ragdoll()
	state = "walk"
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	global_position = (hit.position if hit else p) + Vector3(0, 0.05, 0)
	velocity = Vector3.ZERO
	for id in Net.targets():
		_rpc_getup.rpc_id(id, global_position)


# ======================================================================== camera
func _update_camera(delta: float) -> void:
	if camera == null:
		return
	# --- planes seat --- an aircraft has its own chase / cockpit camera (scripts/ext/planes/plane_cam.gd)
	if PlanesExt.ON and seat_vehicle is Aircraft and is_instance_valid(seat_vehicle):
		PlaneCam.update(self, seat_vehicle as Aircraft, delta)
		return
	var target_pos: Vector3
	var arm := 4.2
	if seat_vehicle and is_instance_valid(seat_vehicle):
		var car: Vehicle = seat_vehicle
		target_pos = car.global_position + Vector3(0, 1.6, 0)
		arm = 7.5 + car.chase_extra()
		if first_person:
			target_pos = rig.eye_position()
			arm = 0.0
		else:
			# chase: ease yaw behind the car when the player isn't looking around
			var car_yaw := atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z)
			if car.linear_velocity.length() > 2.0 and Input.get_last_mouse_velocity().length() < 5.0:
				_yaw = lerp_angle(_yaw, car_yaw, 1.0 - exp(-2.5 * delta))
	elif state == "ragdoll":
		target_pos = rig.ragdoll_center() + Vector3(0, 0.6, 0)
	elif first_person:
		target_pos = rig.eye_position()
		arm = 0.0
	else:
		target_pos = global_position + Vector3(0, 1.55, 0)
	cam_root.global_position = cam_root.global_position.lerp(target_pos, 1.0 - exp(-18.0 * delta)) if not first_person else target_pos
	if seat_vehicle and is_instance_valid(seat_vehicle):
		# sense of speed: above ~90 km/h the view trembles a little, like a light car on a real road
		var fast := clampf(((seat_vehicle as Vehicle).net_velocity().length() - 25.0) / 45.0, 0.0, 1.0)
		if fast > 0.0:
			var tt := Time.get_ticks_msec() / 1000.0
			var amp := fast * (0.012 if first_person else 0.028)
			cam_root.global_position += Vector3(sin(tt * 23.0) * 0.4 + sin(tt * 37.0 + 1.1) * 0.3, sin(tt * 29.0 + 0.5) * 0.6 + sin(tt * 43.0) * 0.4, 0.0) * amp
	cam_yaw.rotation.y = _yaw
	cam_pitch.rotation.x = _pitch
	spring.spring_length = lerpf(spring.spring_length, arm, 1.0 - exp(-8.0 * delta))
	var speed_fov := 0.0
	var car_speed := 0.0
	if seat_vehicle and is_instance_valid(seat_vehicle):
		car_speed = (seat_vehicle as Vehicle).net_velocity().length()
		speed_fov = clampf(car_speed * 0.35, 0.0, 20.0)  # net_velocity: also for a passenger
	camera.fov = lerpf(camera.fov, Settings.fov + speed_fov, 1.0 - exp(-4.0 * delta))
	if _pfx != null and is_instance_valid(_pfx):
		_pfx.set_speed(car_speed)
	CockpitCam.update(self, delta)   # --- carint seat --- V in a car: the camera rides in the seat and turns with the car


func unstuck() -> void:
	if seat_vehicle:
		Game.request("exit_vehicle", [String(seat_vehicle.name)])
		var waited := 0.0
		while seat_vehicle and waited < 3.0:
			await get_tree().create_timer(0.1).timeout
			waited += 0.1
		if seat_vehicle:
			Events.toast.emit("Couldn't get out of the vehicle - try again in a moment.")
			return
	if state == "ragdoll":
		rig.stop_ragdoll()
		state = "walk"
	if state == "sleep":
		state = "walk"
		Game.request("sleep", [false])
	var a := randf() * TAU
	global_position = RanchSpots.SPAWN + Vector3(cos(a) * 3.0, 1.0, sin(a) * 3.0)
	velocity = Vector3.ZERO
	for id in Net.targets():
		_rpc_getup.rpc_id(id, global_position)
	Events.toast.emit("Back home at the ranch!")


func shake(amount: float) -> void:
	if camera:
		var tw := create_tween()
		for i in 6:
			tw.tween_property(camera, "h_offset", randf_range(-amount, amount), 0.03)
			tw.parallel().tween_property(camera, "v_offset", randf_range(-amount, amount), 0.03)
		tw.tween_property(camera, "h_offset", 0.0, 0.05)
		tw.parallel().tween_property(camera, "v_offset", 0.0, 0.05)


# ======================================================================== needs
func _update_needs(delta: float) -> void:
	if state == "sleep":
		energy = minf(100.0, energy + delta * 2.0)
	else:
		var drain := 0.07
		if Input.is_action_pressed("sprint") and velocity.length() > 5.0:
			drain = 0.16
		if hunger <= 15.0:
			drain *= 2.0
		energy = maxf(0.0, energy - drain * delta)
		hunger = maxf(0.0, hunger - 0.06 * delta)
	if energy <= 0.0 and state == "walk" and not seat_vehicle:
		_faint()
	if hunger < 25.0 and not _warned_hunger:
		_warned_hunger = true
		Events.toast.emit("Your tummy rumbles! Eat at Jingle Diner or the fridge in the ranch house.")
	elif hunger > 40.0:
		_warned_hunger = false
	if energy < 20.0 and not _warned_energy:
		_warned_energy = true
		Events.toast.emit("You're getting sleepy... drink hot cocoa at the diner or sleep in the ranch house.")
	elif energy > 35.0:
		_warned_energy = false
	# the bars only move when there is something to see (a twentieth of a point is far below one pixel):
	# the HUD was re-laid out and redrawn every picture for a change nobody could see
	if absf(hunger - _needs_sent.x) >= 0.05 or absf(energy - _needs_sent.y) >= 0.05:
		_needs_sent = Vector2(hunger, energy)
		Events.needs_changed.emit(hunger, energy)


var _needs_sent := Vector2(-1.0, -1.0)


func eat(food: int, en: int) -> void:
	hunger = minf(100.0, hunger + food)
	energy = minf(100.0, energy + en)
	Events.needs_changed.emit(hunger, energy)


func wake_up() -> void:
	energy = 100.0
	hunger = maxf(hunger - 20.0, 10.0)
	if state == "sleep":
		state = "walk"


func go_to_sleep(bed_pos: Vector3) -> void:
	if _life and _life.go_to_bed():
		return                     # walks over, sits on the edge and lies down (life seat)
	state = "sleep"
	global_position = bed_pos
	Game.request("sleep", [true])
	Events.toast.emit("Zzz... (move to get up). Everyone must be in bed to skip the night.")


func _faint() -> void:
	start_ragdoll_local(velocity, Vector3(0, 0, 0))
	energy = 45.0
	Events.big_message.emit("You fainted!", "Too tired. Eat something or sleep in the ranch house.")


# ======================================================================== ragdoll
func start_ragdoll_local(base_vel: Vector3, impulse: Vector3) -> void:
	if state == "ragdoll" or seat_vehicle:
		return
	state = "ragdoll"
	ragdoll_t = 0.0
	rig.start_ragdoll(base_vel, impulse)
	shake(0.15)
	for id in Net.targets():
		_rpc_ragdoll.rpc_id(id, base_vel, impulse)
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("play_sfx"):
		w.play_sfx("thud", global_position)


@rpc("authority", "call_remote", "reliable")
func _rpc_ragdoll(base_vel: Vector3, impulse: Vector3) -> void:
	if not (base_vel.is_finite() and impulse.is_finite()):
		return
	state = "ragdoll"
	base_vel = base_vel.limit_length(60.0)
	rig.start_ragdoll(base_vel, impulse.limit_length(800.0))
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("play_sfx"):
		w.play_sfx("thud", global_position)


@rpc("authority", "call_remote", "reliable")
func _rpc_getup(pos: Vector3) -> void:
	if not pos.is_finite():
		return
	rig.stop_ragdoll()
	state = "walk"
	global_position = pos
	_snaps.clear()


@rpc("authority", "call_remote", "reliable")
func _rpc_emote(e: String) -> void:
	if e in ["wave", "dance", "cheer", "shove", "eat"] or (_life and e == "scoop"):
		rig.play_emote(e)
		SoundDirector.emote(e, global_position)
		if e == "scoop":
			_life.remote_scoop()


var _shove_cd := 0.0


## Slapstick: push the nearest friend in front of you. Their own game decides the flop.
func _shove() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _shove_cd:
		return
	_shove_cd = now + 0.9
	_emote("shove")
	var fwd := -global_transform.basis.z
	var best: Player = null
	var best_d := 1.9
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or o == self or o.state != "walk" or o.seat_vehicle:
			continue
		var to := o.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and fwd.dot(to.normalized()) > 0.3:
			best = o
			best_d = d
	if best:
		var push := (fwd * 7.5 + Vector3(0, 3.0, 0))
		best._rpc_shoved.rpc_id(best.peer_id, push)
		var w := get_tree().get_first_node_in_group("world")
		if w and w.has_method("play_sfx"):
			w.play_sfx("thud", best.global_position)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoved(push_in: Variant) -> void:
	# (check) any shape may arrive from a friend's PC: anything but a real push is dropped quietly
	# (a typed argument made the engine print "Cannot convert argument 1 from String to Vector3")
	if typeof(push_in) != TYPE_VECTOR3:
		return
	var push: Vector3 = push_in
	if not is_local or not push.is_finite() or state != "walk" or seat_vehicle:
		return
	var from := multiplayer.get_remote_sender_id()
	var w := get_tree().get_first_node_in_group("world")
	var shover: Node3D = w.players_root.get_node_or_null(str(from)) if w else null
	if shover == null or shover.global_position.distance_to(global_position) > 3.5:
		return
	push = push.limit_length(10.0)
	start_ragdoll_local(push, push * 18.0)
	Events.toast.emit("%s shoved you over!" % Net.player_name(from))


func _emote(e: String) -> void:
	rig.play_emote(e)
	SoundDirector.emote(e, global_position)
	for id in Net.targets():
		_rpc_emote.rpc_id(id, e)


# ======================================================================== snowballs
func _throw_snowball(charged: bool) -> void:
	if state != "walk":
		return
	if _life and _life.delay_throw(charged):
		return                     # still scooping up the snow: thrown as soon as the ball is made
	var dir: Vector3
	if camera:
		dir = -camera.global_transform.basis.z
	else:
		dir = Basis(Vector3.UP, _yaw) * Vector3(0, 0.25, -1)
	dir = (dir + Vector3(0, 0.12, 0)).normalized()
	var origin := global_position + Vector3(0, 1.3, 0) + Basis(Vector3.UP, _yaw) * Vector3(0.3, 0, -0.5)
	var spd := 26.0 if charged else 18.0
	_facing = _yaw
	rig.play_emote("throw")
	Settings.tutorial_event("snowball")
	_spawn_snowball(origin, dir * spd + velocity * 0.5, charged)
	for id in Net.targets():
		_rpc_snowball.rpc_id(id, origin, dir * spd + velocity * 0.5, charged)


@rpc("authority", "call_remote", "unreliable")
func _rpc_snowball(origin: Vector3, vel: Vector3, charged: bool) -> void:
	if not (origin.is_finite() and vel.is_finite()) or vel.length() > 60.0:
		return
	if rig:
		rig.play_emote("throw")          # everyone sees the throwing arm
	if _life:
		_life.ball_thrown()
	_spawn_snowball(origin, vel, charged)


func _spawn_snowball(origin: Vector3, vel: Vector3, charged: bool) -> void:
	var sb := preload("res://scenes/player/snowball.gd").new()
	sb.thrower = peer_id
	sb.charged = charged
	get_tree().current_scene.add_child(sb)
	sb.global_position = origin
	sb.linear_velocity = vel
	SoundDirector.at("throw", origin, 2.0 if charged else 0.0, 0.85 if charged else 1.0)


## Called by a snowball on every peer; only the owner of the hit player reacts.
func hit_by_snowball(vel: Vector3, charged: bool, thrower: int) -> void:
	if thrower == peer_id:
		return
	if rig and not charged:
		rig.snow_splat()
	if not is_local:
		return
	Game.request("snowball_hit", [thrower, charged])
	if charged and state == "walk" and not seat_vehicle:
		start_ragdoll_local(vel * 0.3 + Vector3(0, 3, 0), vel * 8.0)
		Events.toast.emit("SPLAT! %s got you with a charged snowball!" % Net.player_name(thrower))
	else:
		rig.set_expression("open", 0.8)
		shake(0.06)


# ======================================================================== interaction
## Interactables close enough to matter, rebuilt four times a second: walking the whole
## "interactable" group (hundreds of townsfolk, plots, doors, cars...) every frame cost up to 1 ms.
## Nothing can come from further than NEAR_REACH into reach (a few metres) within one rebuild.
var _near_interact: Array = []
var _near_t := 0.0
const NEAR_REACH := 40.0
const NEAR_EVERY := 0.25


## quick = this frame's update from _process (uses the short list); everyone else (tests, bots,
## right after a teleport) gets a fresh look at every interactable.
func _update_interact_target(quick: bool = false) -> void:
	var best: Node = null
	var best_d := 999.0
	var prompt := ""
	if seat_vehicle and is_instance_valid(seat_vehicle):
		prompt = "E: Get out"
		if PlanesExt.ON and seat_vehicle is Aircraft and not (seat_vehicle as Aircraft).can_leave():   # --- planes seat --- nobody steps out in the air
			prompt = ""
		if seat_index == 0:
			var extra: String = seat_vehicle.driver_prompt()
			if extra != "":
				prompt += "   " + extra
		var zone_prompt := _zone_prompt()
		if zone_prompt != "":
			prompt = zone_prompt + "   " + prompt
		interact_target = null
		Events.interact_prompt.emit(prompt)
		return
	if state != "walk":
		Events.interact_prompt.emit("")
		return
	if not quick or _near_t <= 0.0:
		_near_t = NEAR_EVERY
		_near_interact.clear()
		var here := global_position
		for g in get_tree().get_nodes_in_group("interactable"):
			var g3 := g as Node3D
			if g3 != null and g3.global_position.distance_squared_to(here) < NEAR_REACH * NEAR_REACH:
				_near_interact.append(g3)
	var fwd := -global_transform.basis.z
	for v in _near_interact:
		if not is_instance_valid(v):
			continue
		var n3 := v as Node3D
		if not n3.is_inside_tree() or not n3.is_visible_in_tree():
			continue
		var n: Node = n3
		var r: float = n.get("interact_radius") if n.get("interact_radius") != null else 2.5
		var to := n3.global_position - global_position
		to.y *= 0.5
		var d := to.length()
		if d > r:
			continue
		var score := d - fwd.dot(to.normalized()) * 0.6
		if score < best_d:
			var p: String = n.get_prompt(self)
			if p == "":
				continue
			best_d = score
			best = n
			prompt = p
	interact_target = best
	Events.interact_prompt.emit(prompt)


func _zone_prompt() -> String:
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("vehicle_zone_prompt"):
		return w.vehicle_zone_prompt(self)
	return ""


func _do_interact() -> void:
	if state == "ragdoll":
		return
	if seat_vehicle and is_instance_valid(seat_vehicle):
		var w := get_tree().get_first_node_in_group("world")
		if w and w.has_method("vehicle_zone_interact") and w.vehicle_zone_interact(self):
			return
		if PlanesExt.ON and seat_vehicle is Aircraft and not (seat_vehicle as Aircraft).can_leave():   # --- planes seat ---
			Events.toast.emit("Land and stop first - then you can get out.")
			return
		Game.request("exit_vehicle", [String(seat_vehicle.name)])
		return
	if interact_target and is_instance_valid(interact_target):
		interact_target.interact(self)


var _bite_cd := 0.0
var _hand_item: Node3D = null


## Put a model from assets/models/items in the right hand ("" = empty the hand).
func hold_in_hand(item: String) -> void:
	if _hand_item and is_instance_valid(_hand_item):
		_hand_item.queue_free()
	_hand_item = null
	if rig and rig.human:
		rig.human.set_grip(1, 0.0)
	if item == "" or rig == null or rig.wrists.size() < 2:
		return
	var path := "res://assets/models/items/%s.glb" % item
	if not ResourceLoader.exists(path):
		return
	_hand_item = Props.load_model(path, 1.0, 0.0)
	if _hand_item:
		seat_in_hand(rig, _hand_item, item)


## Put a hand item into the right hand the way that thing is held. Long tools lie across the palm
## with the fist closed round the handle, the watering can hangs from its top handle in the fist;
## everything else rests on the open hand.
static func seat_in_hand(r: CharacterRig, node: Node3D, item: String) -> void:
	r.wrists[1].add_child(node)
	var person: bool = r.human != null and not r.human.is_animal
	if person and item in ["hoe", "axe", "snow_shovel", "hammer"]:   # --- build seat --- the hammer is held like the other handled tools
		# the handle crosses the palm just under the knuckles, the working end out past the thumb
		var tilt := 0.6
		node.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, -sin(tilt), cos(tilt)), Vector3(0, cos(tilt), sin(tilt))), Vector3(0.026, -0.9 * r.human.palm_len(), 0.0))
		r.human.set_grip(1, 1.0, node.transform)
	elif person and item == "watering_can":
		node.position = Vector3(0.026, -0.9 * r.human.palm_len(), 0.0)
		node.rotation = Vector3(0, PI, 0)
		r.human.set_grip(1, 1.0, node.transform)
	else:
		node.position = Vector3(0, -0.075, 0.015)
		node.rotation = Vector3(0, PI, 0)
		if r.human:
			r.human.set_grip(1, 0.0, node.transform)


## Every tool has its own motion: hoe, axe and shovel chop down with both hands, the can is tipped
## to pour, a catch is held up with a cheer.
static func tool_motion(tool: String) -> String:
	if tool in ["hoe", "axe", "snow_shovel"]:
		return "chop"
	if tool == "watering_can":
		return "pour"
	if tool == "hammer":   # --- build seat --- three quick knocks with one hand
		return "hammer"
	if tool.begins_with("fish") or tool.begins_with("junk"):
		return "cheer"
	return "swing"


## Farming chores show the right tool in the hand for a moment, with a swing.
func use_tool(tool: String) -> void:
	_show_tool(tool)
	for id in Net.targets():
		_rpc_tool.rpc_id(id, tool)


@rpc("authority", "call_remote", "reliable")
func _rpc_tool(tool: String) -> void:
	if tool in ["", "hoe", "seed_pouch", "watering_can", "axe", "feed_bucket", "snow_shovel", "hammer"] + Defs.FISH_TABLE.map(func(f: Array) -> String: return f[0]):
		_show_tool(tool)


func _show_tool(tool: String) -> void:
	if rig == null:
		return
	if tool == "":
		rig.play_emote("pick" if _life else "wave")    # harvest: bend down and pick it
		return
	if carrying.begins_with("food:"):
		return  # the food stays in the hand
	hold_in_hand(tool)
	SoundDirector.tool(tool, global_position)
	var act := tool_motion(tool)
	rig.play_emote(act)
	var held_id := _hand_item.get_instance_id() if _hand_item else 0
	var shown := 1.25 if act == "pour" else (1.1 if act == "chop" else (1.6 if act == "hammer" else 1.0))
	get_tree().create_timer(2.4 if tool.begins_with("fish") or tool.begins_with("junk") else shown).timeout.connect(_clear_tool.bind(held_id))


func _clear_tool(held_id: int) -> void:
	if _hand_item and is_instance_valid(_hand_item) and _hand_item.get_instance_id() == held_id and state != "fish":
		hold_in_hand("")


## Take a bite of the food in your hand (3 bites; each fills a third of its hunger/energy).
func _bite() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _bite_cd:
		return
	_bite_cd = now + 0.7
	_emote("eat")
	rig.set_expression("open", 0.35)
	Game.request("eat_bite")
	var w := get_tree().get_first_node_in_group("world")
	if w and w.has_method("play_sfx"):
		w.play_sfx("pop", global_position + Vector3(0, 1.4, 0))


## Ice fishing at a hole on Frosty Pond (see scripts/fishing.gd).
func start_fishing(spot: Vector3) -> void:
	if not is_local or is_bot or state != "walk" or seat_vehicle or carrying != "":
		return
	if build and build.active:
		return
	state = "fish"
	velocity = Vector3.ZERO
	var to := spot - global_position
	to.y = 0.0
	if to.length() > 0.1:
		rotation.y = atan2(-to.x, -to.z)
		_yaw = rotation.y
	fishing = FishingSession.new()
	fishing.player = self
	fishing.spot = spot
	add_child(fishing)


func stop_fishing() -> void:
	if fishing and is_instance_valid(fishing):
		fishing._end()
	fishing = null
	if state == "fish":
		state = "walk"


func do_interact_bot() -> void:
	_update_interact_target()
	_do_interact()


# ======================================================================== seats / carry
func _on_seats_changed(_vname: String) -> void:
	var s := Game.seat_of(peer_id)
	var w := get_tree().get_first_node_in_group("world")
	if s.is_empty():
		if seat_vehicle:
			_leave_seat()
		return
	var v: Node = w.get_vehicle(s[0]) if w else null
	if v == null:
		return
	if seat_vehicle == v and seat_index == s[1]:
		return
	seat_vehicle = v
	seat_index = s[1]
	$CollisionShape3D.disabled = true
	if build and build.active:
		build.stop()   # --- build seat --- getting into a car ends building (toggle would open the build menu)
	if state == "sleep":
		state = "walk"
	if is_local:
		Events.local_player_vehicle_changed.emit(v)


func _leave_seat() -> void:
	var v: Vehicle = seat_vehicle as Vehicle
	seat_vehicle = null
	seat_index = -1
	# Getting out moves the body about 3 m (seat -> beside the door) in one step. The physics engine
	# reads such a jump as a 360 m/s shove, so the body must not be solid while it happens (it used
	# to bat the parked car across the map): the shape comes back a few steps later, see below.
	_leave_serial += 1
	if v and is_instance_valid(v):
		add_collision_exception_with(v)
		_solid_after_leave(v, _leave_serial)
	else:
		$CollisionShape3D.disabled = false
	if v and is_instance_valid(v):
		global_position = _exit_spot(v)
		rotation = Vector3(0, rotation.y, 0)
		if is_local:
			var spd := v.net_velocity().length()
			velocity = Vector3.ZERO
			if spd > 7.0:
				start_ragdoll_local(v.net_velocity() * 0.9 + Vector3(0, 2, 0), v.net_velocity() * 10.0)
	rotation.x = 0.0
	rotation.z = 0.0
	if is_local:
		Events.local_player_vehicle_changed.emit(null)


var _leave_serial := 0
var _guard_pos := Vector3.INF   # where the body stood at the start of the last physics tick
var _ghost_ticks := 0


## Any code that puts the player somewhere by hand (doors, rooms, beds, admin travel, story moves, tests) makes
## the body jump in one step; the physics engine reads that as a huge speed and shoves whatever it lands next to
## (a parked car flew 300 m). So after a jump of more than 2.5 m the body is not solid for 3 ticks, like
## getting out of a car (_leave_seat).
func _teleport_guard() -> void:
	var shape := $CollisionShape3D as CollisionShape3D
	if seat_vehicle != null or state == "ragdoll":
		_guard_pos = Vector3.INF
		_ghost_ticks = 0
		return
	if _ghost_ticks > 0:
		_ghost_ticks -= 1
		velocity.y = maxf(velocity.y, 0.0)
		if _ghost_ticks == 0:
			shape.disabled = false
	elif _guard_pos != Vector3.INF and not shape.disabled and global_position.distance_squared_to(_guard_pos) > 6.25:
		shape.disabled = true
		_ghost_ticks = 3
		velocity = Vector3.ZERO
	_guard_pos = global_position


## Second half of getting out: the body turns solid again once the jump to the door is over, and
## stops ignoring the vehicle a moment later.
func _solid_after_leave(v: Vehicle, serial: int) -> void:
	for i in 3:
		await get_tree().physics_frame
	if serial == _leave_serial and seat_vehicle == null:
		$CollisionShape3D.disabled = false
	await get_tree().create_timer(0.4).timeout
	if is_instance_valid(v) and seat_vehicle != v:
		remove_collision_exception_with(v)


func _exit_spot(v: Vehicle) -> Vector3:
	var right := v.global_transform.basis.x
	right.y = 0.0
	right = right.normalized() if right.length() > 0.1 else Vector3.RIGHT
	var space := get_world_3d().direct_space_state
	var back := v.global_transform.basis.z.slide(Vector3.UP).normalized()
	for dir in [right, -right, back, Vector3.UP]:
		var reach := 1.8 + v.half_width()
		if dir == back:
			reach = maxf(reach, v.half_length() + 1.1)  # a long bus: behind it, not inside its rear wall
		var probe: Vector3 = v.global_position + (dir as Vector3) * reach
		if dir == Vector3.UP:
			probe = v.global_position + Vector3(0, 3.0, 0)
		var q := PhysicsRayQueryParameters3D.create(probe + Vector3(0, 3.0, 0), probe + Vector3(0, -6.0, 0), 1)
		q.exclude = [v.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var spot: Vector3 = hit.position + Vector3(0, 0.15, 0)
		var sq := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3
		cap.height = 1.4
		sq.shape = cap
		sq.transform = Transform3D(Basis(), spot + Vector3(0, 0.8, 0))
		sq.collision_mask = 1 | 4
		sq.exclude = [v.get_rid()]
		if space.intersect_shape(sq, 1).is_empty():
			return spot
	return v.global_position + Vector3(0, 3.0, 0)


var backpack_visual: Node3D = null


## Wear the backpack (if any) on the back of the torso.
func _on_backpack_changed(peer: int) -> void:
	if peer != peer_id or rig == null:
		return
	var cap := Game.backpack_cap(peer_id)
	if backpack_visual and is_instance_valid(backpack_visual):
		backpack_visual.queue_free()
		backpack_visual = null
	if ItemsExt.ON:   # --- items seat --- only a bought backpack (9 or 12 slots) is worn; the six pockets are not seen
		cap = 0 if cap <= Defs.FULL_BACKPACK_START else (6 if cap >= 12 else 3)
	if cap <= 0 or rig.body == null:
		return
	backpack_visual = StoreInteriors.backpack_model(cap)
	if rig.human and rig.human.skel:
		var holder := Node3D.new()
		rig.body.add_child(holder)
		var rest: Transform3D = rig.human.skel.get_bone_global_rest(rig.human.bones["spine_03"])
		holder.basis = rest.basis.orthonormalized().inverse()
		holder.add_child(backpack_visual)
		var ws: float = rig.human.world_scale()
		backpack_visual.position = Vector3(0, -0.28, -0.2 - (0.08 if int(rig.appearance.get("body", 0)) == 1 else 0.0)) / maxf(ws, 0.01)
		backpack_visual.scale = Vector3.ONE / maxf(ws, 0.01)
		backpack_visual.rotation.y = PI
		backpack_visual = holder
	else:
		rig.body.add_child(backpack_visual)
		backpack_visual.position = Vector3(0, 0.05, -0.28)
		backpack_visual.rotation.y = PI


func _on_carry_changed(peer: int, item: String) -> void:
	if peer != peer_id:
		return
	var had := carrying
	carrying = item
	if carry_visual and is_instance_valid(carry_visual):
		carry_visual.queue_free()
		carry_visual = null
	if item != "" and rig and rig.carry_socket:
		carry_visual = ItemsCarry.visual(item) if ItemsCarry.is_ours(item) else Props.carry_item(item)   # --- items seat ---
		if FarmHands.shows_birds(item):   # --- farm seat --- a poultry crate in the hands shows the hens in it
			carry_visual.free()
			carry_visual = FarmHands.carry_visual(item)
		if item.begins_with("food:") and rig.wrists.size() > 1:
			# food is held in the right hand, not hugged like a crate
			hold_in_hand("")
			rig.wrists[1].add_child(carry_visual)
			carry_visual.position = Vector3(0, -0.075, 0.015)
			carry_visual.rotation = Vector3(0, PI, 0)
		else:
			# held between the hands (or on the shoulder): placed every frame from the wrists
			rig.carry_socket.add_child(carry_visual)
			carry_visual.top_level = true
			if rig.human:
				carry_visual.scale = Vector3.ONE * (0.72 if not rig.human.is_animal else 0.55)
				if ItemsCarry.is_ours(item) and not rig.human.is_animal:   # --- items seat --- the same size in the hands as on the ground
					carry_visual.scale = Vector3.ONE * ItemsCarry.hand_scale(item)
			_carry_box = Props.bounds(carry_visual)
			_carry_box = AABB(_carry_box.position * carry_visual.scale.x, _carry_box.size * carry_visual.scale.x)
			rig.carry_mode = "shoulder" if item in ["xmas_tree", "gift_sack"] or ItemsCarry.on_shoulder(item) else ("hang" if ItemsCarry.hangs(item) else "front")   # --- items seat --- a bucket hangs from one hand
			rig.carry_grip = clampf(_carry_box.size.x + 0.05, 0.22, 0.75)
			_place_carry()
			if _life and had == "":
				# bend down and lift it: the crate shows up in the hands at the grab moment. The wait
				# belongs to the crate itself, so a crate that is used up before the grab moment takes
				# its wait with it (a plain timer holding the crate printed "Lambda capture at index 0
				# was freed" on every screen when a crate was picked up and used within 0.36 s).
				var lifting := state == "walk" and seat_vehicle == null
				_life.pick_up(null)
				if lifting:
					carry_visual.visible = false
					carry_visual.create_tween().tween_callback(carry_visual.show).set_delay(0.36)
	if is_local:
		Events.carry_changed.emit(item)


## Put the carried thing where the hands are: centred between the wrists for a front carry,
## resting on top of the right shoulder for a shoulder carry. Always level, facing forward.
func _place_carry() -> void:
	if carry_visual == null or not is_instance_valid(carry_visual) or not carry_visual.top_level or rig == null or rig.wrists.size() < 2:
		return
	if ItemsCarry.place_heavy(self):   # --- items seat --- a heavy thing stands on the ground in front (pushed) or hangs between two carriers
		return
	var yaw := Basis(Vector3.UP, rig.global_rotation.y)
	var lean := Basis(Vector3.RIGHT, rig.body.rotation.x * 0.5) if rig.body else Basis()
	var b := yaw * lean
	var c := _carry_box.get_center()
	var target: Vector3
	if rig.human and rig.human.is_animal:
		# animals carry things on their back
		target = rig.carry_socket.global_position + Vector3(0, _carry_box.size.y * 0.5, 0)
	elif rig.carry_mode == "shoulder":
		var sh: Vector3 = rig.shoulders[1].global_position
		if carrying == "gift_sack":
			# Santa-style: the sack hangs on the back, held over the right shoulder
			target = sh + Vector3(0, -0.05, 0) - yaw.z * (_carry_box.size.z * 0.5 + 0.12) + yaw.x * 0.05
		elif ItemsCarry.is_ours(carrying) and rig.shoulders.size() > 1:   # --- items seat ---
			# planks, a log: level along the shoulder, front to back, beside the (big) head, not through it
			b = yaw * (Basis(Vector3.UP, PI * 0.5) if _carry_box.size.x > _carry_box.size.z else Basis())
			var side: Vector3 = rig.shoulders[1].global_position - rig.shoulders[0].global_position
			side.y = 0.0
			side = side.normalized() if side.length() > 0.01 else yaw.x
			var wide := minf(_carry_box.size.x, _carry_box.size.z)
			target = sh + Vector3(0, _carry_box.size.y * 0.5 + 0.03, 0) + side * (wide * 0.5 + 0.03) - yaw.z * 0.12
		else:
			# long things lie along the shoulder, front to back, the hand steadying the front end
			if _carry_box.size.x > _carry_box.size.z:
				b = b * Basis(Vector3.UP, PI * 0.5)
			target = sh + Vector3(0, _carry_box.size.y * 0.5 + 0.04, 0) - yaw.z * 0.1
	elif rig.carry_mode == "hang":   # --- items seat --- a bucket, a can, a lantern hang from the right hand
		b = yaw
		target = rig.wrists[1].global_position - Vector3(0, _carry_box.size.y * 0.5 + 0.02, 0)
	else:
		# hugged against the belly: centred between the hands, its back face near the body
		var mid := (rig.wrists[0].global_position + rig.wrists[1].global_position) * 0.5
		target = mid - yaw.z * (_carry_box.size.z * 0.12)
	var sc := carry_visual.scale.x if rig.human else 1.0
	carry_visual.global_transform = Transform3D(b * Basis.from_scale(Vector3.ONE * sc), target - b * c)


# ======================================================================== networking
func _send_state(delta: float) -> void:
	if not Net.is_online():
		return
	# the time written on each position: a clock that moves on with the physics ticks (as even as
	# the movement itself) but never falls behind the real clock when this PC cannot keep up and
	# the engine skips ticks - otherwise one hitch here would make us stutter for a second on
	# every other screen
	_tx_clock += delta
	var now := Time.get_ticks_usec() / 1000000.0
	if now - _tx_clock > delta * (Engine.max_physics_steps_per_frame + 1.2):
		_tx_clock = now - delta * (Engine.max_physics_steps_per_frame - 1)
	_send_t += delta
	if _send_t < SEND_RATE:
		return
	_send_t = 0.0
	for id in Net.targets():
		_rpc_state.rpc_id(id, global_position, rotation.y, STATES.find(state), velocity, _tx_clock)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(pos: Vector3, yaw: float, st: int, vel: Vector3, sent: float) -> void:
	if not (pos.is_finite() and vel.is_finite() and is_finite(yaw) and is_finite(sent)):
		return
	_snaps.append([_rx_clock.stamp(sent, Time.get_ticks_usec() / 1000000.0), pos, yaw, st, vel])
	if _snaps.size() > 30:
		_snaps.pop_front()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_voice(data: PackedByteArray) -> void:
	if data.size() == 0 or data.size() > 2000 or Settings.voice_volume <= 0.0:
		return
	if voice_out == null:
		voice_out = VoiceChat.VoiceOut.new()
		add_child(voice_out)
	voice_out.feed(data)
	if rig and rig.expression != "open":
		rig.set_expression("open", 0.12)


func _remote_update(delta: float) -> void:
	if _snaps.is_empty():
		return
	var st: int = _snaps[-1][3]
	var new_state: String = STATES[st] if st >= 0 and st < STATES.size() else "walk"
	if new_state != "ragdoll" and state == "ragdoll":
		pass  # wait for _rpc_getup
	elif new_state != "ragdoll":
		state = new_state
	if state == "ragdoll" or seat_vehicle:
		return
	# the moment of the past being shown moves on with the frame clock (like the camera and
	# everything else on screen) and is only nudged gently towards the real clock
	var want_t := Time.get_ticks_usec() / 1000000.0 - INTERP_DELAY
	_render_t += delta
	if absf(want_t - _render_t) > 0.1:
		_render_t = want_t
	else:
		_render_t += (want_t - _render_t) * minf(delta * 2.0, 1.0)
	var render_t := _render_t
	while _snaps.size() > 2 and _snaps[1][0] <= render_t:
		_snaps.pop_front()
	var a: Array = _snaps[0]
	if _snaps.size() >= 2:
		var b: Array = _snaps[1]
		var span: float = maxf(b[0] - a[0], 0.001)
		var t := clampf((render_t - a[0]) / span, 0.0, 1.2)
		global_position = (a[1] as Vector3).lerp(b[1], t)
		rotation.y = lerp_angle(a[2], b[2], clampf(t, 0.0, 1.0))
		_net_vel = (a[4] as Vector3).lerp(b[4], clampf(t, 0.0, 1.0))   # smooth, so the legs see the same easing the owner does
	else:
		global_position = global_position.lerp(a[1], 0.3)
		rotation.y = a[2]
		_net_vel = a[4]
