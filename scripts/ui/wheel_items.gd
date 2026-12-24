class_name WheelItems
extends RefCounted
## What the radial wheel (hold Q) offers, and how a pick puts the thing in your hands (ART_UI_PLAN 7).
## Reads other seats only through their functions; every change goes through the requests the old keys used
## (stash_take, stash, combat_hold, the seed choice, build mode, emotes), so the wheel adds no network message.
## Entry keys: "hands", "gear:<id>", "bp:<carry word>", "seed:<id>", "tool:<id>", "emote:<id>".

## Fixed slice order (muscle memory): id, name, glyph. Slice 1 straight up, then clockwise.
const SLICES := [
	["hands", "Hands", "hands"],
	["tools", "Tools", "tools"],
	["weapons", "Weapons", "weapons"],
	["food", "Food & drink", "food"],
	["last", "Last used", "last"],
	["seeds", "Seeds", "seeds"],
	["carry", "Carry & place", "carry"],
	["actions", "Actions", "actions"],
]

## The ranch's tools (everybody has them): id, name, key, verb. The hammer opens build mode; the others come
## out with their own swing and the hint says where they work (chores pick the right tool by themselves).
const TOOLS := [
	["hammer", "Build hammer", "T", "build"],
	["axe", "Axe", "E", "chop at a tree"],
	["hoe", "Hoe", "E", "dig a field"],
	["watering_can", "Watering can", "E", "water a field"],
	["feed_bucket", "Feed bucket", "E", "fill a trough"],
	["fishing_rod", "Fishing rod", "E", "fish at an ice hole"],
]

## Actions: id, name, glyph.
const EMOTES := [
	["wave", "Wave", "hands"],
	["dance", "Dance", "emote_dance"],
	["cheer", "Cheer", "story"],
	["flop", "Fall over", "emote_flop"],
]

const HISTORY_MAX := 8
static var history: Array[String] = []   # most recent first (this PC only)


# ------------------------------------------------------------------ what you hold now
static func held_key(me: int) -> String:
	var c := String(Game.carry.get(me, ""))
	if c != "" and not c.begins_with("help:"):
		return "bp:" + c
	if CombatExt.ON:
		var g := CombatExt.held_by(me)
		if g != "":
			return "gear:" + g
	return "hands"


static func base_of(word: String) -> String:
	var p := word.split(":")
	if p.size() >= 2 and p[0] in ["food", "goods", "item"]:
		return p[1]
	return word


static func is_food(word: String) -> bool:
	if word.begins_with("food:"):
		return true
	if word.begins_with("item:"):
		return ItemIcon.cat_of(base_of(word)) in ["food", "drink"]
	return false


static func is_drink(word: String) -> bool:
	return ItemIcon.cat_of(base_of(word)) == "drink"


# ------------------------------------------------------------------ entries
static func _entry(key: String, name: String, pic: String, glyph: String, count: String, state: String, hk: String, verb: String) -> Dictionary:
	return {"key": key, "name": name, "pic": pic, "glyph": glyph, "count": count, "state": state, "hk": hk, "verb": verb}


## One entry for a key, or {} when that thing is not available now.
static func entry_for(key: String, me: int) -> Dictionary:
	if key == "hands":
		return _entry("hands", "Hands", "", "hands", "", "put away", "LMB", "throw snow")
	var i := key.find(":")
	if i < 0:
		return {}
	var kind := key.substr(0, i)
	var id := key.substr(i + 1)
	match kind:
		"gear":
			if not CombatExt.ON or not CombatGear.owned(id):
				return {}
			if GunDefs.is_gun(id):
				var st: Dictionary = GunDefs.stats(id)
				var am := String(st.get("ammo", ""))
				var rounds := int(Game.inventory.get(am, 0)) if am != "" else 0
				var gg := "gun_tube" if id in ["g_spud", "g_rocket"] else ("gun_long" if String(st.get("hold", "")) == "long" else "gun_pistol")
				return _entry(key, GunDefs.label(id), "", gg, "", "%d rounds in storage" % rounds, "LMB", "shoot")
			var s := CombatGear.stats(id)
			var verb := "honk" if String(s.kind) == "horn" else ("shoot" if String(s.kind) == "shot" else "swing")
			return _entry(key, CombatGear.label(id), "", "gear_" + id, "", String(s.get("desc", "")), "R", verb)
		"bp":
			var held := String(Game.carry.get(me, ""))
			if id != held and not Game.backpack_items(me).has(id):
				return {}
			return _word_entry(id, held == id)
		"seed":
			if not Defs.ITEMS.has(id):
				return {}
			var n := int(Game.inventory.get(id, 0))
			if n <= 0:
				return {}
			return _entry(key, Defs.item_name(id), id, "seeds", "x %d" % n, "in the ranch storage", "E", "plant")
		"tool":
			for t: Array in TOOLS:
				if String(t[0]) == id:
					return _entry(key, String(t[1]), "tool_" + id, "tools", "", "the ranch's", String(t[2]), String(t[3]))
		"emote":
			for e: Array in EMOTES:
				if String(e[0]) == id:
					return _entry(key, String(e[1]), "", String(e[2]), "", "", "", "")
	return {}


static func _word_entry(word: String, in_hands: bool) -> Dictionary:
	var base := base_of(word)
	var p := word.split(":")
	var count := ""
	var state := "in your hands" if in_hands else "in your backpack"
	var hk := "X"
	var verb := "set down"
	if word.begins_with("food:"):
		var bites := int(p[2]) if p.size() > 2 else 1
		state = "%d bite%s left" % [bites, "" if bites == 1 else "s"] + (" - in your hands" if in_hands else "")
		hk = "LMB"
		verb = "drink" if is_drink(word) else "eat"
	elif word.begins_with("goods:"):
		count = "x %s" % p[2] if p.size() > 2 else ""
		verb = "set down"
	elif word.begins_with("item:"):
		var h := ItemsDefs.from_carry(word)
		if h.size() >= 2 and int(h[1]) > 1:
			count = "x %d" % int(h[1])
		if is_food(word):
			hk = "LMB"
			verb = "drink" if is_drink(word) else "eat"
	var name := Defs.carry_name(word)
	if word.begins_with("goods:"):
		name = "Crate of %s" % Defs.plural_name(base) if Defs.ITEMS.has(base) else "Crate"
	elif word.begins_with("item:"):
		var h2 := ItemsDefs.from_carry(word)
		if not h2.is_empty():
			name = String(ItemsDefs.row(String(h2[0])).get("name", name))   # "Scrap", not "1 scrap" (the count has its pill)
	var pic := base if ItemIcon.picture(base, 64.0) != null else ("crate" if word.begins_with("goods:") else base)
	return _entry("bp:" + word, name, pic, "food" if is_food(word) else "carry", count, state, hk, verb)


## The things in one slice, in a fixed order (index 0 first).
static func entries(slice: int, me: int) -> Array:
	var out: Array = []
	var held := String(Game.carry.get(me, ""))
	match String(SLICES[slice][0]):
		"hands":
			out.append(entry_for("hands", me))
		"tools":
			for t: Array in TOOLS:
				out.append(entry_for("tool:" + String(t[0]), me))
		"weapons":
			if CombatExt.ON:
				for i in range(1, CombatGear.count() + 1):
					var e := entry_for("gear:" + CombatGear.id_at(i), me)
					if not e.is_empty():
						out.append(e)
			var sb := entry_for("hands", me)
			sb.name = "Snowballs"
			sb.glyph = "toys"
			sb.state = "free, always"
			out.append(sb)
		"food", "carry":
			var want_food := String(SLICES[slice][0]) == "food"
			var words: Array = []
			if held != "" and Defs.stashable(held) and is_food(held) == want_food:
				words.append(held)
			elif held != "" and not want_food and not held.begins_with("help:") and not is_food(held):
				words.append(held)   # a crate or a log in the hands shows here too (it cannot go in the backpack)
			for w: Variant in Game.backpack_items(me):
				if is_food(String(w)) == want_food and not words.has(String(w)):
					words.append(String(w))
			for w: Variant in words:
				out.append(_word_entry(String(w), String(w) == held))
		"last":
			var cur := held_key(me)
			for k: String in history:
				if k == cur:
					continue
				var e := entry_for(k, me)
				if not e.is_empty():
					out.append(e)
				if out.size() >= HISTORY_MAX:
					break
		"seeds":
			for s: String in Defs.SEED_ORDER:
				var e := entry_for("seed:" + s, me)
				if not e.is_empty():
					out.append(e)
		"actions":
			for e: Array in EMOTES:
				out.append(entry_for("emote:" + String(e[0]), me))
	return out


## Which entry of a slice is its "current" thing: what you hold, else the one you used last, else the first.
static func current_index(slice: int, list: Array, me: int) -> int:
	if list.is_empty():
		return -1
	var hk := held_key(me)
	if String(SLICES[slice][0]) == "seeds":
		var w := _world()
		if w and w.has_method("selected_seed"):
			hk = "seed:" + String(w.selected_seed())
	for i in list.size():
		if String(list[i].key) == hk and String(SLICES[slice][0]) != "last":
			return i
	for k: String in history:
		for i in list.size():
			if String(list[i].key) == k:
				return i
	return 0


# ------------------------------------------------------------------ taking a thing
static func _world() -> Node:
	var t := Engine.get_main_loop() as SceneTree
	return t.get_first_node_in_group("world") if t else null


static func remember(key: String) -> void:
	if key == "":
		return
	history.erase(key)
	history.push_front(key)
	if history.size() > HISTORY_MAX + 1:
		history.resize(HISTORY_MAX + 1)


## Puts the thing behind `key` in your hands. Returns false (with a toast) when it cannot be done now.
static func take(p: Player, key: String) -> bool:
	if p == null:
		return false
	var me := Net.my_id()
	var cur := held_key(me)
	var carry := String(Game.carry.get(me, ""))
	var gear := CombatExt.held_by(me) if CombatExt.ON else ""
	var i := key.find(":")
	var kind := key.substr(0, i) if i >= 0 else key
	var id := key.substr(i + 1) if i >= 0 else ""
	match kind:
		"hands":
			if gear != "":
				Game.request("combat_hold", [0])
			if carry != "" and not carry.begins_with("help:"):
				if Defs.stashable(carry):
					Game.request("stash")
				else:
					Events.toast.emit("Set down what you hold first (X).")
					return false
		"gear":
			if not CombatGear.owned(id):
				return false
			if carry != "" and not carry.begins_with("help:"):
				if not Defs.stashable(carry):
					Events.toast.emit("Set down what you hold first (X).")
					return false
				Game.request("stash")
			Game.request("combat_hold", [CombatGear.index_of(id)])
		"bp":
			if id == carry:
				return true
			var slot := Game.backpack_items(me).find(id)
			if slot < 0:
				return false
			if carry != "" and not Defs.stashable(carry):
				Events.toast.emit("Set down what you hold first (X).")
				return false
			if gear != "":
				Game.request("combat_hold", [0])
			Game.request("stash_take", [slot])
		"seed":
			var w := _world()
			var si := Defs.SEED_ORDER.find(id)
			if w == null or si < 0:
				return false
			w.seed_index = si
			Events.toast.emit("Planting: %s (%d in the ranch storage) - E on a field" % [Defs.item_name(id), int(Game.inventory.get(id, 0))])
		"tool":
			if id == "hammer":
				if p.build and not p.build.active and p.seat_vehicle == null:
					p.build.toggle()
			else:
				p.use_tool(id)
				var e := entry_for(key, me)
				if not e.is_empty():
					Events.toast.emit("%s: %s - %s" % [String(e.name), String(e.hk), String(e.verb)])
		"emote":
			if p.state != "walk":
				return false
			if id == "flop":
				p.start_ragdoll_local(p.velocity, Vector3(0, 2, 0) - p.global_transform.basis.z * 60.0)
			else:
				p._emote(id)
			return true   # an action is not "held": it does not go into Last used
		_:
			return false
	if cur != key:
		remember(cur)
		remember(key)
	return true


## Tap Q: back to the last thing you held (what you hold now becomes the last thing).
static func swap_last(p: Player) -> bool:
	var me := Net.my_id()
	var cur := held_key(me)
	for k: String in history:
		if k != cur and not entry_for(k, me).is_empty() and not k.begins_with("emote:"):
			return take(p, k)
	if cur != "hands":
		return take(p, "hands")
	Events.toast.emit("Hold Q to open the wheel.")
	return false
