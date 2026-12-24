class_name OutfitsExt
extends RefCounted
## Outfits for the people characters (Quaternius Modular Men, CC0). All eleven share one 62-bone
## skeleton, so a top (Body mesh), trousers (Legs mesh) and shoes (Feet mesh) of one character can
## be worn by any other: the parts are swapped onto the wearer's own skeleton. On top of that every
## part can be re-dyed and patterned through the toon cloth shader, and small add-ons are built in
## code (scarf, mittens / gloves, apron, backpack, extra hats). Everything is part of the player's
## appearance dictionary, checked by Settings.sanitize_appearance (sanitize_into below), so friends
## and late joiners see the same look through the existing appearance path.

const ON := true

## Characters whose clothes can be worn by others (the adventurer's file is bound at another scale).
const DONORS: Array[String] = ["farmer", "worker", "king", "suit", "punk", "swat", "astronaut", "beach", "casual", "hoodie"]
const TOP_NAMES := {"": "Own top", "farmer": "Work shirt + bib", "worker": "Hi-vis work shirt", "king": "Royal tunic",
	"suit": "Suit jacket", "punk": "Leather vest", "swat": "Padded jacket", "astronaut": "Coverall",
	"beach": "Open shirt", "casual": "Plain shirt", "hoodie": "Hoodie"}
const LEGS_NAMES := {"": "Own trousers", "farmer": "Work jeans", "worker": "Cargo trousers", "king": "Royal hose",
	"suit": "Suit trousers", "punk": "Ripped jeans", "swat": "Padded trousers", "astronaut": "Coverall legs",
	"beach": "Swim shorts", "casual": "Chinos", "hoodie": "Shorts"}
const FEET_NAMES := {"": "Own shoes", "farmer": "Ranch boots", "worker": "Work boots", "king": "Royal boots",
	"suit": "Dress shoes", "punk": "Punk boots", "swat": "Combat boots", "astronaut": "Moon boots",
	"beach": "Flip-flops", "casual": "Sneakers", "hoodie": "High-tops"}
## Hats built here (the classic hats come from the part kit and Settings.HATS).
const HATS_X: Array[String] = ["tophat", "chef", "earmuffs", "helmet", "hardhat", "bobble", "nightcap"]
const HAT_NAMES := {"cap": "Cap", "cowboy": "Cowboy hat", "beanie": "Beanie", "santa": "Santa hat", "elf": "Elf hat",
	"antlers": "Reindeer antlers", "none": "No hat", "tophat": "Top hat", "chef": "Chef's toque", "earmuffs": "Ear muffs",
	"helmet": "Racing helmet", "hardhat": "Hard hat", "bobble": "Bobble hat", "nightcap": "Night cap"}
const PATTERNS: Array[String] = ["plain", "stripes", "checks", "knit", "racing", "pinstripe", "dots"]
const PATTERN_NAMES := ["Plain", "Stripes", "Checks", "Christmas knit", "Racing stripe", "Pinstripes", "Polka dots"]
## Cloth colours offered in the picker (calm, earthy, a few festive ones).
const COLORS: Array[String] = ["", "#f6f1e4", "#2b2b2b", "#4a4f5a", "#2b3a5c", "#3d5f8f", "#9db7e0", "#2e6b4f", "#6b8e4e",
	"#b03a2e", "#7d2a35", "#c98a2b", "#e8c25a", "#6d4c41", "#a5784a", "#d7a6b5", "#7a5c9e", "#e67e22"]
const COLOR_NAMES := ["Original", "Cream", "Charcoal", "Slate", "Navy", "Denim", "Sky", "Pine", "Moss",
	"Berry red", "Wine", "Mustard", "Butter", "Chocolate", "Saddle", "Rose", "Plum", "Pumpkin"]
const KEYS_STR := ["o_top", "o_legs", "o_feet", "o_pat", "outfit"]
const KEYS_COL := ["o_top_c", "o_top_c2", "o_legs_c", "o_feet_c", "o_pat_c", "o_x_c", "o_x_c2"]
const KEYS_BOOL := ["o_mitts", "o_apron", "o_pack"]

## Twelve full looks. Every key may also be changed one by one afterwards.
const PRESETS := {
	"ranch_hand": {"name": "Ranch hand", "o_top": "farmer", "o_legs": "farmer", "o_feet": "farmer", "o_top_c": "#3d5f8f", "o_top_c2": "#b03a2e", "o_legs_c": "#3d5f8f", "hat": "cowboy", "hat_color": "#a5784a", "scarf": true, "o_x_c": "#c98a2b"},
	"winter_parka": {"name": "Winter parka", "o_top": "swat", "o_legs": "swat", "o_feet": "worker", "o_top_c": "#b03a2e", "o_top_c2": "#7d2a35", "o_legs_c": "#2b3a5c", "o_feet_c": "#6d4c41", "hat": "bobble", "hat_color": "#f6f1e4", "scarf": true, "o_mitts": true, "o_x_c": "#2e6b4f"},
	"xmas_sweater": {"name": "Ugly Christmas sweater", "o_top": "casual", "o_legs": "casual", "o_feet": "casual", "o_top_c": "#2e6b4f", "o_pat": "knit", "o_pat_c": "#b03a2e", "o_x_c2": "#f6f1e4", "o_legs_c": "#3d5f8f", "hat": "santa", "hat_color": "#b03a2e"},
	"mechanic": {"name": "Mechanic", "o_top": "astronaut", "o_legs": "astronaut", "o_feet": "worker", "o_top_c": "#3d5f8f", "o_top_c2": "#2b2b2b", "o_legs_c": "#3d5f8f", "o_feet_c": "#2b2b2b", "hat": "cap", "hat_color": "#b03a2e", "o_mitts": true, "o_x_c": "#4a4f5a"},
	"racer": {"name": "Racer suit", "o_top": "astronaut", "o_legs": "astronaut", "o_feet": "casual", "o_top_c": "#b03a2e", "o_top_c2": "#b03a2e", "o_pat": "racing", "o_pat_c": "#f6f1e4", "o_legs_c": "#b03a2e", "o_feet_c": "#2b2b2b", "hat": "helmet", "hat_color": "#b03a2e", "o_mitts": true, "o_x_c": "#2b2b2b"},
	"chef": {"name": "Chef", "o_top": "casual", "o_legs": "suit", "o_feet": "suit", "o_top_c": "#f6f1e4", "o_legs_c": "#2b2b2b", "hat": "chef", "hat_color": "#f6f1e4", "o_apron": true, "o_x_c2": "#2b3a5c", "scarf": true, "o_x_c": "#b03a2e"},
	"formal": {"name": "Formal coat", "o_top": "suit", "o_legs": "suit", "o_feet": "suit", "o_top_c": "#2b2b2b", "o_top_c2": "#f6f1e4", "o_pat": "pinstripe", "o_pat_c": "#7a7f8a", "o_legs_c": "#2b2b2b", "hat": "tophat", "hat_color": "#2b2b2b", "scarf": true, "o_x_c": "#7d2a35"},
	"elf": {"name": "Elf", "o_top": "hoodie", "o_legs": "casual", "o_feet": "casual", "o_top_c": "#2e6b4f", "o_legs_c": "#b03a2e", "o_feet_c": "#2e6b4f", "o_pat": "dots", "o_pat_c": "#e8c25a", "hat": "elf", "hat_color": "#2e6b4f", "scarf": true, "o_x_c": "#b03a2e"},
	"lumberjack": {"name": "Lumberjack", "o_top": "casual", "o_legs": "farmer", "o_feet": "worker", "o_top_c": "#b03a2e", "o_pat": "checks", "o_pat_c": "#2b2b2b", "o_legs_c": "#3d5f8f", "o_feet_c": "#6d4c41", "hat": "beanie", "hat_color": "#2b2b2b", "o_mitts": true, "o_x_c": "#6d4c41"},
	"skater": {"name": "Ice skater", "o_top": "hoodie", "o_legs": "suit", "o_feet": "worker", "o_top_c": "#7d2a35", "o_pat": "knit", "o_pat_c": "#f6f1e4", "o_x_c2": "#e8c25a", "o_legs_c": "#2b2b2b", "o_feet_c": "#f6f1e4", "hat": "earmuffs", "hat_color": "#f6f1e4", "scarf": true, "o_x_c": "#f6f1e4", "o_mitts": true},
	"pyjamas": {"name": "Pyjamas", "o_top": "casual", "o_legs": "casual", "o_feet": "beach", "o_top_c": "#9db7e0", "o_pat": "stripes", "o_pat_c": "#f6f1e4", "o_legs_c": "#9db7e0", "o_feet_c": "#d7a6b5", "hat": "nightcap", "hat_color": "#9db7e0"},
	"cowboy": {"name": "Cowboy", "o_top": "punk", "o_legs": "farmer", "o_feet": "farmer", "o_top_c": "#6d4c41", "o_top_c2": "#f6f1e4", "o_legs_c": "#3d5f8f", "o_feet_c": "#6d4c41", "hat": "cowboy", "hat_color": "#6d4c41", "scarf": true, "o_x_c": "#b03a2e"},
}
const PRESET_ORDER: Array[String] = ["ranch_hand", "winter_parka", "xmas_sweater", "mechanic", "racer", "chef", "formal", "elf", "lumberjack", "skater", "pyjamas", "cowboy"]

## What each cloth material of a part is: m = main colour (gets the pattern), d = main a shade
## darker, s = second colour; anything not listed keeps its own colour (soles, metal, stripes, skin).
const ROLES := {
	"farmer": {"top": {"LightBlue": "m", "Brown": "s"}, "legs": {"LightBlue": "m"}, "feet": {"Brown": "m", "Brown2": "d"}},
	"worker": {"top": {"LightBrown": "m", "Worker_Vest": "s"}, "legs": {"Brown": "m", "Brown2": "d"}, "feet": {"Grey": "m"}},
	"king": {"top": {"Blue": "m", "Beige": "s"}, "legs": {"DarkBrown": "m"}, "feet": {"Metal": "m"}},
	"suit": {"top": {"Suit": "m", "Tie": "s"}, "legs": {"Suit": "m"}, "feet": {"Black": "m"}},
	"punk": {"top": {"Black": "m", "White": "s"}, "legs": {"LightBlue": "m"}, "feet": {"Black": "m"}},
	"swat": {"top": {"Swat": "m", "Swat_Black": "s"}, "legs": {"Swat": "m", "Swat_Black": "d"}, "feet": {"Swat_Black": "m"}},
	"astronaut": {"top": {"SciFi_Main": "m", "SciFi_MainDark": "d", "SciFi_Light": "s"}, "legs": {"SciFi_Main": "m", "SciFi_MainDark": "d", "SciFi_Light": "s"}, "feet": {"SciFi_Light_Accent": "m"}},
	"beach": {"top": {"LightBrown": "m"}, "legs": {"Red_Dark": "m"}, "feet": {"Red_Dark": "m"}},
	"casual": {"top": {"LightBrown": "m"}, "legs": {"LightBlue": "m"}, "feet": {"Red_Dark": "m"}},
	"hoodie": {"top": {"Purple": "m"}, "legs": {"LightBlue": "m"}, "feet": {"Purple": "m"}},
	"adventurer": {"top": {"Green": "m", "LightGreen": "s"}, "legs": {"Brown": "m", "Brown2": "d"}, "feet": {"Grey": "m"}},
}

static var _cloth_shader: Shader = null
static var _mats: Dictionary = {}


static func is_person(app: Dictionary) -> bool:
	return String(app.get("char", "farmer")) in HumanBody.PEOPLE


static func wears_swaps(char_id: String) -> bool:
	return char_id != "adventurer" and char_id in HumanBody.PEOPLE


## Copies the outfit keys of `d` (from the network or disk) into `out` after checking each one.
static func sanitize_into(d: Dictionary, out: Dictionary) -> void:
	for k in KEYS_STR:
		out[k] = ""
	for k in KEYS_COL:
		out[k] = ""
	for k in KEYS_BOOL:
		out[k] = false
	for k in ["o_top", "o_legs", "o_feet"]:
		var v: Variant = d.get(k)
		if v is String and (v == "" or DONORS.has(v)):
			out[k] = v
	var pv: Variant = d.get("o_pat")
	if pv is String and PATTERNS.has(pv):
		out.o_pat = pv
	var ov: Variant = d.get("outfit")
	if ov is String and PRESETS.has(ov):
		out.outfit = ov
	for k in KEYS_COL:
		var v: Variant = d.get(k)
		if v is String and (v == "" or ((v as String).length() <= 9 and Color.html_is_valid(v))):
			out[k] = v
	for k in KEYS_BOOL:
		if d.get(k) is bool:
			out[k] = d[k]
	var hv: Variant = d.get("hat")
	if hv is String and HATS_X.has(hv):
		out.hat = hv


## The appearance with a full outfit put on (keeps character, skin, glasses).
static func wear_preset(app: Dictionary, id: String) -> Dictionary:
	var out := app.duplicate()
	if not PRESETS.has(id):
		return out
	for k in KEYS_STR + KEYS_COL:
		out[k] = ""
	for k in KEYS_BOOL:
		out[k] = false
	out.scarf = false
	var p: Dictionary = PRESETS[id]
	for k in p:
		if k != "name":
			out[k] = p[k]
	out.outfit = id
	return out


## Back to the character's own clothes.
static func reset(app: Dictionary) -> Dictionary:
	var out := app.duplicate()
	for k in KEYS_STR + KEYS_COL:
		out[k] = ""
	for k in KEYS_BOOL:
		out[k] = false
	out.scarf = false
	out.hat = "none"
	return out


## Every choice picked at random (a full preset half of the time).
static func randomize(app: Dictionary) -> Dictionary:
	if randf() < 0.5:
		return wear_preset(app, PRESET_ORDER[randi() % PRESET_ORDER.size()])
	var out := reset(app)
	out.o_top = DONORS[randi() % DONORS.size()]
	out.o_legs = DONORS[randi() % DONORS.size()]
	out.o_feet = DONORS[randi() % DONORS.size()]
	out.o_top_c = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_top_c2 = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_legs_c = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_feet_c = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_pat = PATTERNS[randi() % PATTERNS.size()] if randf() < 0.5 else "plain"
	out.o_pat_c = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_x_c = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.o_x_c2 = COLORS[1 + randi() % (COLORS.size() - 1)]
	var hats: Array = ["cap", "cowboy", "beanie", "santa", "elf", "none"] + HATS_X
	out.hat = hats[randi() % hats.size()]
	out.hat_color = COLORS[1 + randi() % (COLORS.size() - 1)]
	out.scarf = randf() < 0.35
	out.o_mitts = randf() < 0.3
	out.o_apron = randf() < 0.15
	out.o_pack = randf() < 0.2
	return out


## Test runs: `-- --outfit <preset> [--outfit-char <person>]` dresses the own character.
static func cli_outfit(app: Dictionary) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--outfit")
	if i < 0 or i + 1 >= args.size():
		return app
	var out := app.duplicate()
	var j := args.find("--outfit-char")
	if j >= 0 and j + 1 < args.size() and HumanBody.MODELS.has(args[j + 1]):
		out.char = args[j + 1]
	out = wear_preset(out, args[i + 1])
	# `--outfit-change <preset> <seconds>`: change clothes during the run (friends must see it)
	var c := args.find("--outfit-change")
	if c >= 0 and c + 2 < args.size():
		var to := args[c + 1]
		var t := float(args[c + 2])
		var tree := Engine.get_main_loop() as SceneTree
		if tree:
			tree.create_timer(t).timeout.connect(func() -> void:
				print("[outfits] changing my outfit to ", to)
				Net.update_my_appearance(wear_preset(Settings.appearance, to)))
	return Settings.sanitize_appearance(out)


## Test runs: `--outfit-tab Colours` opens the outfit picker on that tab.
static func cli_tab() -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--outfit-tab")
	return args[i + 1] if i >= 0 and i + 1 < args.size() else "Outfits"


# ======================================================================== on the body
static func _slot_of(mesh_name: String) -> String:
	if mesh_name.ends_with("_Body"):
		return "top"
	if mesh_name.ends_with("_Legs") or mesh_name.ends_with("_Pants"):
		return "legs"
	if mesh_name.ends_with("_Feet"):
		return "feet"
	return ""


## Swaps in other characters' tops / trousers / shoes. Called by HumanBody.build after the model
## is loaded and scaled, before the looks are applied. `meshes` is updated in place.
static func swap_parts(body: HumanBody, skel: Skeleton3D, meshes: Dictionary) -> void:
	if body.is_animal or not wears_swaps(body.model_id):
		return
	var app := body.appearance
	if OS.get_cmdline_user_args().has("--outfit"):
		print("[outfits] dressed %s outfit=%s top=%s legs=%s feet=%s hat=%s" % [body.model_id, app.get("outfit", ""), app.get("o_top", ""), app.get("o_legs", ""), app.get("o_feet", ""), app.get("hat", "")])
	for slot in ["top", "legs", "feet"]:
		var donor := String(app.get("o_" + slot, ""))
		if donor == "" or donor == body.model_id or not DONORS.has(donor):
			continue
		var path := HumanBody.DIR + String(HumanBody.MODELS[donor][0])
		if not ResourceLoader.exists(path):
			continue
		var src: Node = (load(path) as PackedScene).instantiate()
		var got: MeshInstance3D = null
		for n in src.find_children("*", "MeshInstance3D", true, false):
			if _slot_of(String(n.name)) == slot:
				got = n as MeshInstance3D
		if got != null:
			for n in meshes.keys():
				if _slot_of(String(n)) == slot:
					var old: MeshInstance3D = meshes[n]
					meshes.erase(n)
					old.get_parent().remove_child(old)
					old.queue_free()
			var mi := MeshInstance3D.new()
			mi.name = "Worn_" + String(got.name)
			mi.mesh = got.mesh
			mi.skin = got.skin
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			skel.add_child(mi)
			mi.transform = got.transform
			mi.skeleton = NodePath("..")
			meshes[String(mi.name)] = mi
		src.free()


## The skin keeps its own colour; clothing surfaces get the picked colours and pattern.
## Returns null when this surface keeps the character's original colour.
static func cloth_material(body: HumanBody, mi: MeshInstance3D, surface: int, mname: String, orig: Color) -> Material:
	if body.is_animal:
		return null
	var app := body.appearance
	var slot := _slot_of(String(mi.name))
	if slot == "":
		return null
	var owner := body.model_id
	if String(mi.name).begins_with("Worn_"):
		owner = String(app.get("o_" + slot, body.model_id))
	var role := String((ROLES.get(owner, {}) as Dictionary).get(slot, {}).get(mname, ""))
	if role == "":
		return null
	var main_key := {"top": "o_top_c", "legs": "o_legs_c", "feet": "o_feet_c"}[slot] as String
	var col := String(app.get(main_key, ""))
	if role == "s":
		col = String(app.get("o_top_c2", "")) if slot == "top" else ""
		if slot == "legs":
			col = String(app.get("o_top_c2", ""))
	var pat := String(app.get("o_pat", "plain")) if slot == "top" and role == "m" else "plain"
	if col == "" and pat in ["plain", ""]:
		return null
	var c := Color(col) if col != "" and Color.html_is_valid(col) else orig
	if role == "d" and col != "":
		c = c.darkened(0.18)
	return _cloth(body, mi, c, pat, String(app.get("o_pat_c", "")), String(app.get("o_x_c2", "")))


static func _cloth(body: HumanBody, mi: MeshInstance3D, c: Color, pat: String, pc: String, pc2: String) -> Material:
	var pi := maxi(PATTERNS.find(pat), 0)
	if pi == 0:
		return Toon.char_mat(c)
	if _cloth_shader == null:
		_cloth_shader = load("res://shaders/toon/toon_cloth.gdshader") as Shader
	if _cloth_shader == null:
		return Toon.char_mat(c)
	var base := Toon.char_mat(c)
	var sm := ShaderMaterial.new()
	sm.shader = _cloth_shader
	if base is ShaderMaterial:
		for p in ["albedo", "wrap_amount", "band_softness", "band_mix", "rim_strength", "shadow_lift", "snow_receive"]:
			sm.set_shader_parameter(p, (base as ShaderMaterial).get_shader_parameter(p))
	sm.set_shader_parameter("albedo", c)
	sm.set_shader_parameter("snow_receive", 0.0)
	sm.set_shader_parameter("pattern", pi)
	sm.set_shader_parameter("pat_color", Color(pc) if pc != "" and Color.html_is_valid(pc) else c.darkened(0.45))
	sm.set_shader_parameter("pat_color2", Color(pc2) if pc2 != "" and Color.html_is_valid(pc2) else Color("#f6f1e4"))
	# mesh space -> body space (metres, +Y up from the feet, +Z forward)
	var xf := Transform3D()
	var cur: Node = mi
	while cur != null and cur != body:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	sm.set_shader_parameter("to_body", Projection(xf))
	return sm


# ======================================================================== add-ons
## Scarf, mittens / gloves, apron, backpack: simple shapes fitted to the wearer's own mesh at rest
## and fixed to its bones, so they follow every move. Hats from HATS_X go on the head holder.
static func add_extras(body: HumanBody, skel: Skeleton3D, meshes: Dictionary) -> void:
	if body.is_animal or skel == null:
		return
	var app := body.appearance
	var xc := _colr(app, "o_x_c", "#b03a2e")
	var xc2 := _colr(app, "o_x_c2", "#f6f1e4")
	var top_mi: MeshInstance3D = null
	for n in meshes:
		if _slot_of(String(n)) == "top":
			top_mi = meshes[n]
	if top_mi == null:
		return
	if bool(app.get("o_mitts", false)):
		for side in ["l", "r"]:
			var hb: int = body.bones.get("hand_" + side, -1)
			if hb < 0:
				continue
			# box of hand + fingers in the hand bone's own space, so the mitten lines up with the hand
			var hand := _bones_box(body, skel, top_mi, _bone_tree(skel, hb), hb)
			if hand.size.length() < 0.0001:
				continue
			var ba := BoneAttachment3D.new()
			ba.name = "Outfit_mitt_" + side
			ba.bone_name = skel.get_bone_name(hb)
			skel.add_child(ba)
			var m := _ellipsoid(Vector3.ONE, xc)
			m.transform = Transform3D(Basis.from_scale(hand.size * 0.5 * Vector3(1.22, 1.22, 1.22)), hand.get_center())
			ba.add_child(m)
			var thick := minf(hand.size.x, minf(hand.size.y, hand.size.z))
			var cuff := _ellipsoid(Vector3.ONE, xc.darkened(0.15))
			cuff.transform = Transform3D(Basis.from_scale(Vector3.ONE * thick * 0.62), Vector3.ZERO)
			ba.add_child(cuff)
	# the punk's tall mohawk would stick out through any hat: tuck it away under one
	var hat := String(app.get("hat", "none"))
	# (and a racing helmet goes over the hair)
	var tuck := ""
	if body.model_id == "punk" and not hat in ["none", "", "antlers"]:
		tuck = "Red"
	if hat == "helmet":
		tuck = "Red" if body.model_id == "punk" else "Hair"
	if tuck != "":
		for n in meshes:
			if String(n).ends_with("_Head"):
				var hm: MeshInstance3D = meshes[n]
				for si in hm.mesh.get_surface_count():
					var sm := hm.mesh.surface_get_material(si)
					if sm and String(sm.resource_name) == tuck:
						hm.set_surface_override_material(si, _hidden_mat())
	var chest: int = body.bones.get("spine_03", -1)
	var neck: int = body.bones.get("neck_01", -1)
	if bool(app.get("scarf", false)) and neck >= 0:
		var nb := body._rest_box(top_mi, [], neck)
		var cbox := body._rest_box(top_mi, [], chest) if chest >= 0 else nb
		var c := body._rel * skel.get_bone_global_rest(neck).origin
		var r := maxf(nb.size.x, nb.size.z) * 0.5
		if r < 0.03:
			r = 0.07
		var t := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r * 0.95
		tm.outer_radius = r * 1.75
		tm.rings = 24
		tm.ring_segments = 10
		t.mesh = tm
		t.scale = Vector3(1.0, 0.75, 1.0)
		t.material_override = _knit(xc, xc2)
		_on_bone(body, skel, neck, t, Vector3(c.x, c.y - r * 0.15, c.z + r * 0.12))
		var tail := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(r * 0.9, r * 3.0, r * 0.35)
		tail.mesh = bm
		tail.material_override = _knit(xc, xc2)
		var front_z := maxf(cbox.end.z, c.z + r) + r * 0.25
		tail.rotation.z = 0.12
		_on_bone(body, skel, chest if chest >= 0 else neck, tail, Vector3(c.x + r * 0.7, c.y - r * 2.1, front_z))
	# the whole trunk (hips, belly, chest) of the worn top, at rest
	var trunk_set := {}
	for bn in ["Hips", "Abdomen", "Chest"]:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			trunk_set[bi] = true
	var trunk := _bones_box(body, skel, top_mi, trunk_set)
	if bool(app.get("o_apron", false)) and chest >= 0 and trunk.size.y > 0.1:
		var w := trunk.size.x * 0.8
		var top_y := trunk.end.y - trunk.size.y * 0.3
		var bot_y := trunk.position.y - 0.14
		var ap := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(w, top_y - bot_y, 0.016)
		ap.mesh = am
		ap.material_override = Toon.char_mat(xc2)
		_on_bone(body, skel, chest, ap, Vector3(trunk.get_center().x, (top_y + bot_y) * 0.5, trunk.end.z + 0.02))
		ap.rotation.x = 0.1
		# waist tie
		var tie := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(trunk.size.x * 1.02, 0.035, trunk.size.z * 1.04)
		tie.mesh = tb
		tie.material_override = Toon.char_mat(xc2.darkened(0.2))
		var hips_b := skel.find_bone("Hips")
		_on_bone(body, skel, hips_b if hips_b >= 0 else chest, tie, Vector3(trunk.get_center().x, trunk.position.y + trunk.size.y * 0.32, trunk.get_center().z))
	if bool(app.get("o_pack", false)) and chest >= 0 and trunk.size.y > 0.1:
		var bp := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(trunk.size.x * 0.66, trunk.size.y * 0.55, 0.15)
		bp.mesh = bm2
		bp.material_override = Toon.char_mat(xc2)
		var cy := trunk.end.y - trunk.size.y * 0.5
		_on_bone(body, skel, chest, bp, Vector3(trunk.get_center().x, cy, trunk.position.z - 0.07))
		var flap := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(trunk.size.x * 0.68, trunk.size.y * 0.18, 0.16)
		flap.mesh = fm
		flap.material_override = Toon.char_mat(xc2.darkened(0.25))
		_on_bone(body, skel, chest, flap, Vector3(trunk.get_center().x, cy + trunk.size.y * 0.2, trunk.position.z - 0.072))


static var _hidden: Material = null


static func _hidden_mat() -> Material:
	if _hidden == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() { discard; }
"
		var m := ShaderMaterial.new()
		m.shader = sh
		_hidden = m
	return _hidden


static func _bone_tree(skel: Skeleton3D, b: int) -> Dictionary:
	var out := {b: true}
	for c in skel.get_bone_children(b):
		out.merge(_bone_tree(skel, c))
	return out


## Rest-pose box (body space, metres) of the vertices of `mi` bound mostly to one of `want` bones.
static func _bones_box(body: HumanBody, skel: Skeleton3D, mi: MeshInstance3D, want: Dictionary, in_bone: int = -1) -> AABB:
	var to_bone := skel.get_bone_global_rest(in_bone).affine_inverse() if in_bone >= 0 else Transform3D()
	var out := AABB()
	var first := true
	if mi == null or mi.mesh == null:
		return out
	var skin := mi.skin
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bns: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var per := 8 if verts.size() > 0 and bns.size() >= verts.size() * 8 else 4
		for vi in verts.size():
			var bi := -1
			var bw := -1.0
			if bns.size() >= (vi + 1) * per and wts.size() >= (vi + 1) * per:
				for j in per:
					if wts[vi * per + j] > bw:
						bw = wts[vi * per + j]
						bi = bns[vi * per + j]
			if bi < 0 or skin == null or bi >= skin.get_bind_count():
				continue
			var sb := skin.get_bind_bone(bi)
			if sb < 0:
				sb = skel.find_bone(skin.get_bind_name(bi))
			if not want.has(sb):
				continue
			var ps := skel.get_bone_global_rest(sb) * (skin.get_bind_pose(bi) * verts[vi])
			var pn := (to_bone * ps) if in_bone >= 0 else (body._rel * ps)
			if first:
				out = AABB(pn, Vector3.ZERO)
				first = false
			else:
				out = out.expand(pn)
	return out


static func _colr(app: Dictionary, key: String, fallback: String) -> Color:
	var v := String(app.get(key, ""))
	return Color(v) if v != "" and Color.html_is_valid(v) else Color(fallback)


static func _knit(c: Color, c2: Color) -> Material:
	return Toon.char_mat(c) if c2 == c else Toon.char_mat(c)


static func _dome(radii: Vector3, c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 1.0
	s.is_hemisphere = true
	s.radial_segments = 20
	s.rings = 8
	m.mesh = s
	m.scale = radii
	m.material_override = Toon.char_mat(c)
	return m


static func _ellipsoid(radii: Vector3, c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 16
	s.rings = 8
	m.mesh = s
	m.scale = radii
	m.material_override = Toon.char_mat(c)
	return m


## Fixes `node` (built in body space, metres) to a bone so that at rest it sits at `at_body`.
static func _on_bone(body: HumanBody, skel: Skeleton3D, bone: int, node: Node3D, at_body: Vector3) -> void:
	var ba := BoneAttachment3D.new()
	ba.name = "Outfit_" + skel.get_bone_name(bone) + "_" + str(skel.get_child_count())
	ba.bone_name = skel.get_bone_name(bone)
	skel.add_child(ba)
	var rest := skel.get_bone_global_rest(bone)
	var holder := Node3D.new()
	ba.add_child(holder)
	var origin_body := body._rel * rest.origin
	holder.transform = body._upright_in_bone(rest, at_body - origin_body)
	holder.add_child(node)


## Hats made of simple shapes, sized from the head (skull box, this node's space; h = holder origin).
static func add_hat(body: HumanBody, holder: Node3D, hat: String, skull: AABB, whole: AABB, h: Vector3) -> void:
	var hc := _colr(body.appearance, "hat_color", "#b03a2e")
	var w := maxf(skull.size.x, whole.size.x * 0.92)
	var top := lerpf(skull.end.y, whole.end.y, 0.3)
	var cx := skull.get_center().x
	var cz := skull.get_center().z - skull.size.z * 0.04
	var r := w * 0.5
	var root := Node3D.new()
	root.name = "OutfitHat"
	holder.add_child(root)
	root.position = Vector3(cx, top, cz) - h
	match hat:
		"tophat":
			_cyl(root, r * 0.78, r * 0.74, r * 1.25, Vector3(0, r * 0.55, 0), hc)
			_cyl(root, r * 1.25, r * 1.25, r * 0.06, Vector3(0, -r * 0.05, 0), hc)
			_cyl(root, r * 0.79, r * 0.79, r * 0.2, Vector3(0, r * 0.1, 0), Color("#7d2a35"))
		"chef":
			_cyl(root, r * 0.98, r * 1.0, r * 0.5, Vector3(0, r * 0.1, 0), Color("#f6f1e4"))
			var puff := _ellipsoid(Vector3(r * 1.2, r * 0.75, r * 1.2), Color("#fbf8f0"))
			puff.position = Vector3(0, r * 0.75, 0)
			root.add_child(puff)
		"earmuffs":
			var band := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = r * 1.02
			tm.outer_radius = r * 1.12
			band.mesh = tm
			band.rotation.z = PI * 0.5
			band.rotation.y = PI * 0.5
			band.scale = Vector3(1, 1, 1)
			band.material_override = Toon.char_mat(Color("#4a4f5a"))
			band.position = Vector3(0, -skull.size.y * 0.35, 0)
			root.add_child(band)
			for sx in [-1.0, 1.0]:
				var muff := _ellipsoid(Vector3(r * 0.22, r * 0.36, r * 0.36), hc)
				muff.position = Vector3(sx * (skull.size.x * 0.5 + r * 0.08), -skull.size.y * 0.45, skull.size.z * 0.02)
				root.add_child(muff)
		"helmet":
			# open-face racing helmet: a dome down to the brows, ear guards, the face stays free
			var shell := _dome(Vector3(r * 1.12, skull.size.y * 0.62, skull.size.z * 0.66), hc)
			shell.position = Vector3(0, -skull.size.y * 0.4, -skull.size.z * 0.04)
			root.add_child(shell)
			var stripe := _dome(Vector3(r * 0.24, shell.scale.y * 1.03, shell.scale.z * 1.03), Color("#f6f1e4"))
			stripe.position = shell.position
			root.add_child(stripe)
			var rim := _cyl(root, r * 1.13, r * 1.13, skull.size.y * 0.05, shell.position + Vector3(0, skull.size.y * 0.02, 0), Color("#2b2b2b"))
			rim.scale = Vector3(1.0, 1.0, skull.size.z * 0.66 / maxf(r * 1.12, 0.001))
			for sx in [-1.0, 1.0]:
				var guard := _ellipsoid(Vector3(r * 0.12, skull.size.y * 0.2, skull.size.z * 0.22), hc)
				guard.position = Vector3(sx * r * 1.0, -skull.size.y * 0.55, -skull.size.z * 0.06)
				root.add_child(guard)
		"hardhat":
			var dome := _ellipsoid(Vector3(r * 1.06, r * 0.7, r * 1.12), hc)
			dome.position = Vector3(0, -r * 0.05, 0)
			root.add_child(dome)
			_cyl(root, r * 1.22, r * 1.22, r * 0.05, Vector3(0, -r * 0.08, r * 0.1), hc)
		"bobble":
			var cap := _ellipsoid(Vector3(r * 1.05, r * 0.78, r * 1.08), hc)
			cap.position = Vector3(0, -r * 0.08, 0)
			root.add_child(cap)
			_cyl(root, r * 1.07, r * 1.07, r * 0.28, Vector3(0, -r * 0.42, 0), hc.darkened(0.2))
			var pom := _ellipsoid(Vector3.ONE * r * 0.32, Color("#f6f1e4"))
			pom.position = Vector3(0, r * 0.78, 0)
			root.add_child(pom)
		"nightcap":
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r * 0.05
			cm.bottom_radius = r * 1.02
			cm.height = r * 1.7
			cone.mesh = cm
			cone.material_override = Toon.char_mat(hc)
			cone.position = Vector3(0, r * 0.6, -r * 0.35)
			cone.rotation.x = -0.75
			root.add_child(cone)
			_cyl(root, r * 1.06, r * 1.06, r * 0.22, Vector3(0, -r * 0.2, 0), Color("#f6f1e4"))
			var pom2 := _ellipsoid(Vector3.ONE * r * 0.22, Color("#f6f1e4"))
			pom2.position = Vector3(0, r * 1.05, -r * 1.1)
			root.add_child(pom2)


static func _cyl(parent: Node3D, rt: float, rb: float, hgt: float, pos: Vector3, c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = hgt
	cm.radial_segments = 24
	m.mesh = cm
	m.material_override = Toon.char_mat(c)
	m.position = pos
	parent.add_child(m)
	return m


# ======================================================================== the shop
## Cozy Threads stays where the town put it (Main Street, next to Bramble Livestock); this dresses its
## front as a boutique. It is already on the map and in the place list as a shop (nav "Shops"), so no
## new place, ground or road is claimed.
static func build(root: Node3D) -> void:
	CozyFront.make(root)
	# the shop mirror and the window ask for the picker through Events.open_creator; the game UI
	# listens to it (scenes/ui/game_ui.gd), so there is exactly one listener and one panel


static func _on_open_creator(in_game: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Node = tree.current_scene if tree else null
	if main == null or not ("ui" in main):
		return
	var ui: Variant = main.get("ui")
	if ui is Node and (ui as Node).has_method("open_creator"):
		(ui as Node).call("open_creator", in_game)


static func places() -> Array:
	return []


## `--shot ext_outfits_day` / `ext_outfits_night` / `ext_outfits_panel`: the shop front with a player at
## the door, three-quarter view at eye height; the panel opened at the window.
static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree := main.get_tree()
	await tree.process_frame
	var spot: Array = MapBuilder.SHOP_SPOTS["clothes"]
	var face := float(spot[2])
	var night := mode.contains("night")
	Game.minutes = (20.5 if night else 12.5) * 60.0
	var front_n := main.world.find_child("CozyThreadsFront", true, false) as Node3D
	var door := front_n.global_position if front_n else Vector3(float(spot[0]), 0, float(spot[1]))
	player.global_position = door + Vector3(1.2, 0.3, face * 1.6)
	player.rotation.y = 0.0 if face < 0 else PI
	var cam := Camera3D.new()
	cam.fov = 55
	main.world.add_child(cam)
	if main.has_method("_attach_fx"):
		main._attach_fx(cam)
	cam.current = true
	main.ui.visible = true
	await tree.create_timer(2.0).timeout
	cam.global_position = door + Vector3(-9.5, 1.7, face * 11.0)
	cam.look_at(door + Vector3(-0.5, 2.2, 0), Vector3.UP)
	await tree.create_timer(1.5).timeout
	main._save_shot("wide")
	cam.global_position = door + Vector3(4.5, 1.65, face * 6.5)
	cam.look_at(door + Vector3(-1.0, 1.6, 0), Vector3.UP)
	await tree.create_timer(1.0).timeout
	main._save_shot("three_quarter")
	if mode.contains("panel"):
		Events.open_creator.emit(true)
		await tree.create_timer(1.5).timeout
		main._save_shot("panel")
		print("[outfits] picker open after Events.open_creator: ", main.ui.open_panel == "creator")
		# pick an outfit with a tall hat: the preview must re-frame
		if main.ui._creator_rig == null:
			tree.quit()
			return
		main.ui._creator_app = OutfitsExt.wear_preset(main.ui._creator_app, "formal")
		main.ui._creator_rig.build(main.ui._creator_app)
		main.ui._frame_creator()
		main.ui._outfit_fill()
		await tree.create_timer(1.5).timeout
		main._save_shot("panel_tophat")
	tree.quit()


# ======================================================================== checks
static func selftest() -> Array:
	var fails: Array = []
	if PRESETS.size() < 12:
		fails.append("outfits: fewer than 12 full outfits")
	for id in PRESET_ORDER:
		if not PRESETS.has(id):
			fails.append("outfits: preset order names a missing outfit " + id)
	for id in PRESETS:
		var p: Dictionary = PRESETS[id]
		var out := {}
		sanitize_into(p, out)
		for k in p:
			if k in ["name", "hat", "hat_color", "scarf"]:
				continue
			if out.get(k) != p[k]:
				fails.append("outfits: %s key %s does not survive the check" % [id, k])
		var hat := String(p.get("hat", "none"))
		if not (Settings.HATS.has(hat) or HATS_X.has(hat)):
			fails.append("outfits: %s has an unknown hat" % id)
	# hostile input is cleaned
	var bad := {"o_top": "../../evil", "o_top_c": "#zzzzzz" + "x".repeat(40), "o_mitts": "yes", "o_pat": 5, "hat": "crown_of_doom"}
	var clean := Settings.sanitize_appearance(bad)
	if clean.get("o_top") != "" or clean.get("o_top_c") != "" or clean.get("o_mitts") != false or clean.get("o_pat") != "" or clean.get("hat") == "crown_of_doom":
		fails.append("outfits: hostile appearance values were not cleaned")
	# a good look survives the whole appearance check
	var good := wear_preset(Settings.sanitize_appearance({"char": "punk"}), "winter_parka")
	var back := Settings.sanitize_appearance(good)
	for k in ["o_top", "o_legs", "o_feet", "o_top_c", "o_mitts", "hat", "scarf"]:
		if back.get(k) != good.get(k):
			fails.append("outfits: winter parka loses %s on the way through sanitize" % k)
	if not MapBuilder.SHOP_SPOTS.has("clothes"):
		fails.append("outfits: the town has no Cozy Threads spot for the boutique front")
	for d in CozyFront.DISPLAY:
		if not PRESETS.has(d):
			fails.append("outfits: shop window shows a missing outfit " + str(d))
	if COLORS.size() != COLOR_NAMES.size() or PATTERNS.size() != PATTERN_NAMES.size():
		fails.append("outfits: name lists do not match")
	return fails
