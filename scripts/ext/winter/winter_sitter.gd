extends Node3D
## Winter seat: a townsperson who sits (or stands behind a counter), turns towards a friend as if chatting
## and now and then lifts a steaming mug. Cosmetic and local: the same seed gives the same person on every PC.
## Node origin = seat surface (or the ground for a standing one); the node's -Z looks at the table.

const VIS_RANGE := 70.0
const MUG := "res://assets/models/items/cocoa_mug.glb"
const STEAM_RANGE := 30.0      # the steam puffs are not drawn further away than this: none made then
const STEP := 0.083            # mid distance: animate() as often as HumanBody steps the animation

var rig: CharacterRig
var standing := false
var chat_yaw := 0.0            # extra turn towards the neighbour (radians)
var npc_name := ""
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _sip := 4.0
var _steam := 1.0
var _far := false
var _anim_acc := 0.0
var _mug: Node3D
var _bubble: Label3D
var _say_t := 3.0               # seconds until the next line (negative = a line is showing)
const CHAT := ["Mmm, still hot!", "Did you see the lake?", "Cold toes, warm hands.", "One more cup?", "Ha! No way!",
	"The ice is thick this year.", "Smells like cinnamon.", "My cousin fell on the ramp.", "Look at the lights!",
	"Who won the race?", "Snow again tonight.", "Pass the marshmallows?", "So cosy in here.", "Tell me more!",
	"I caught a pike once.", "Merry Christmas!"]


func setup(seed_value: int, stand: bool, turn: float) -> void:
	_rng.seed = seed_value
	standing = stand
	chat_yaw = turn
	npc_name = Townsfolk.NAMES[_rng.randi() % Townsfolk.NAMES.size()]
	name = "WinterFolk_%s_%d" % [npc_name, seed_value % 1000]
	var app := {
		"body": _rng.randi() % 2,
		"skin": Settings.SKIN_TONES[_rng.randi() % Settings.SKIN_TONES.size()],
		"hair": Settings.HAIR_STYLES[_rng.randi() % 5],
		"hair_color": Settings.HAIR_COLORS[_rng.randi() % Settings.HAIR_COLORS.size()],
		"eye_color": "#2b3a8c",
		"top": "sweater",
		"shirt": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"pants": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"shoes": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"hat": ["beanie", "santa", "beanie", "elf", "none", "beanie"][_rng.randi() % 6],
		"hat_color": Settings.CLOTH_COLORS[_rng.randi() % Settings.CLOTH_COLORS.size()],
		"facial": Settings.FACIAL[_rng.randi() % Settings.FACIAL.size()] if _rng.randf() < 0.3 else "none",
		"glasses": _rng.randf() < 0.25,
		"scarf": true,
		"char": HumanBody.PEOPLE[_rng.randi() % HumanBody.PEOPLE.size()],
	}
	rig = CharacterRig.new()
	rig.rotation.y = PI
	add_child(rig)
	rig.build(app)
	Props.set_vis_range(rig, VIS_RANGE)
	_t = _rng.randf() * 20.0
	_sip = _rng.randf_range(2.0, 9.0)
	LodHub.add(self, VIS_RANGE)
	if rig.wrists.size() > 1 and rig.wrists[1] != null and ResourceLoader.exists(MUG):
		_mug = Props.food_item("cocoa", 3)
		if _mug:
			(rig.wrists[1] as Node3D).add_child(_mug)
			_mug.position = Vector3(0, -0.075, 0.015)
			_mug.rotation = Vector3(0, PI, 0)
			Props.set_vis_range(_mug, 40.0)
	add_to_group("interactable")
	# a small paper speech bubble: ink letters with a cream outline, shown now and then while chatting
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = 30
	_bubble.pixel_size = 0.0055
	_bubble.outline_size = 14
	_bubble.modulate = Color("#2b2620")
	_bubble.outline_modulate = Color("#f3ead6")
	_bubble.position = Vector3(0, 2.05 if standing else 1.3, 0)
	_bubble.visibility_range_end = 22.0
	_bubble.visible = false
	if ResourceLoader.exists(MapBuilder.SIGN_FONT):
		_bubble.font = load(MapBuilder.SIGN_FONT)
	add_child(_bubble)
	_say_t = _rng.randf_range(1.0, 10.0)


var interact_radius := 1.7


func get_prompt(_p: Node) -> String:
	return "E: Say hi to %s" % npc_name


func interact(_p: Node) -> void:
	rig.play_emote("wave")
	_sip = 5.0
	var lines := ["Best cocoa this side of Sled Hill!", "Have you tried the obstacle course yet?", "The skate hut lends skates for free.", "Mind the candy canes on the ice!", "Sit down, there is room by the fire.", "They say the lake ice holds a whole truck.", "My toes are finally warm again.", "Merry Christmas, rancher!"]
	Events.toast.emit("%s: \"%s\"" % [npc_name, lines[_rng.randi() % lines.size()]])


## LodHub: out of sight = asleep (no _process, AnimationPlayer + skeleton stopped).
func _lod_far(far: bool) -> void:
	if far == _far:
		return
	_far = far
	var hb: Node = rig.human
	if hb:
		hb.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	_anim_acc = STEP
	set_process(not far)


func _process(delta: float) -> void:
	_t += delta
	_chat(delta)
	var hb := rig.human
	_anim_acc += delta
	if hb == null or hb._lod == 0 or _anim_acc >= STEP:
		# look at the friend, glance away, look back: slow and soft, never a statue (further away this
		# moves on with the animation steps, like the rest of the body)
		var sway := sin(_t * 0.37) * 0.16 + sin(_t * 0.91 + 1.3) * 0.07
		rig.rotation.y = PI + chat_yaw * (0.75 + 0.25 * sin(_t * 0.23)) + sway
		rig.animate(_anim_acc, Vector3.ZERO, true, "walk" if standing else "sit")
		_anim_acc = 0.0
	if _mug == null:
		return
	_sip -= delta
	if _sip <= 0.0:
		_sip = _rng.randf_range(6.0, 13.0)
		rig.play_emote("eat")
	_steam -= delta
	if _steam <= 0.0:
		_steam = 0.7
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(global_position) < STEAM_RANGE * STEAM_RANGE:
			var b := Burst.spawn(self, _mug.global_position + Vector3(0, 0.1, 0), Color(1, 1, 1, 0.55), 3, 0.12, 0.05, 1.3, 0.5, 0.0)
			b.visibility_range_end = STEAM_RANGE


## Now and then say a short line: fade in, hold, fade out (cosmetic, local).
func _chat(delta: float) -> void:
	if _bubble == null:
		return
	_say_t -= delta
	if not _bubble.visible:
		if _say_t <= 0.0:
			_bubble.text = CHAT[_rng.randi() % CHAT.size()]
			_bubble.visible = true
			_say_t = 3.6
		return
	var a := clampf(minf(3.6 - _say_t, _say_t) / 0.35, 0.0, 1.0)
	_bubble.modulate.a = a
	_bubble.outline_modulate.a = a
	if _say_t <= 0.0:
		_bubble.visible = false
		_say_t = _rng.randf_range(7.0, 14.0)
