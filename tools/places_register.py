"""One-time patch: register the places seat in scripts/ext/ext.gd and tests/test_runner.gd (marked blocks)."""
import io

M = "   # --- places seat ---"


def patch(path, pairs):
    s = io.open(path, encoding="utf-8", newline="").read()
    for old, new in pairs:
        if new in s:
            continue
        assert s.count(old) == 1, (path, old[:60], s.count(old))
        s = s.replace(old, new)
    io.open(path, "w", encoding="utf-8", newline="").write(s)


patch("scripts/ext/ext.gd", [
    ('"orders", "social", "admin"]', '"orders", "social", "places", "admin"]'),
    ("""		if SocialExt.ON:   # --- full version, step 0 ---
			_flat.append_array(SocialExt.flat_rects())
""", """		if SocialExt.ON:   # --- full version, step 0 ---
			_flat.append_array(SocialExt.flat_rects())
		if PlacesExt.ON:""" + M + """
			_flat.append_array(PlacesExt.flat_rects())
"""),
    ("""		if SocialExt.ON:   # --- full version, step 0 ---
			_roads.append_array(SocialExt.roads())
""", """		if SocialExt.ON:   # --- full version, step 0 ---
			_roads.append_array(SocialExt.roads())
		if PlacesExt.ON:""" + M + """
			_roads.append_array(PlacesExt.roads())
"""),
    ("""	if SocialExt.ON:   # --- full version, step 0 ---
		out.append_array(SocialExt.places())
""", """	if SocialExt.ON:   # --- full version, step 0 ---
		out.append_array(SocialExt.places())
	if PlacesExt.ON:""" + M + """
		out.append_array(PlacesExt.places())
"""),
    ("""	if SocialExt.ON:   # --- full version, step 0 ---
		h += SocialExt.height_offset(x, z)
""", """	if SocialExt.ON:   # --- full version, step 0 ---
		h += SocialExt.height_offset(x, z)
	if PlacesExt.ON:""" + M + """
		h += PlacesExt.height_offset(x, z)
"""),
    ("""	if StoryExt.ON:   # --- full version, step 0 ---
		StoryExt.build(root)
""", """	if PlacesExt.ON:""" + M + """ before the story: it puts the exact spots of its places (Spots.put) the story's people stand at
		PlacesExt.build(root)
		lap("seat places")
	if StoryExt.ON:   # --- full version, step 0 ---
		StoryExt.build(root)
"""),
    ("""	if SocialExt.ON and action.begins_with("social_"):   # --- full version, step 0 ---
		return SocialExt.handle(peer, action, args)
""", """	if SocialExt.ON and action.begins_with("social_"):   # --- full version, step 0 ---
		return SocialExt.handle(peer, action, args)
	if PlacesExt.ON and action.begins_with("places_"):""" + M + """
		return PlacesExt.handle(peer, action, args)
"""),
    ("""	if SocialExt.ON:   # --- full version, step 0 ---
		d["social"] = SocialExt.state()
""", """	if SocialExt.ON:   # --- full version, step 0 ---
		d["social"] = SocialExt.state()
	if PlacesExt.ON:""" + M + """
		d["places"] = PlacesExt.state()
"""),
    ("""		"social":   # --- full version, step 0 ---
			return SocialExt.state() if SocialExt.ON else {}
""", """		"social":   # --- full version, step 0 ---
			return SocialExt.state() if SocialExt.ON else {}
		"places":""" + M + """
			return PlacesExt.state() if PlacesExt.ON else {}
"""),
    ("""		"social":   # --- full version, step 0 ---
			if SocialExt.ON:
				SocialExt.apply_state(d)
""", """		"social":   # --- full version, step 0 ---
			if SocialExt.ON:
				SocialExt.apply_state(d)
		"places":""" + M + """
			if PlacesExt.ON:
				PlacesExt.apply_state(d)
"""),
    ("""	if SocialExt.ON and mode.begins_with("social"):   # --- full version, step 0 ---
		await SocialExt.shot(mode, main, player)
		return
""", """	if SocialExt.ON and mode.begins_with("social"):   # --- full version, step 0 ---
		await SocialExt.shot(mode, main, player)
		return
	if PlacesExt.ON and mode.begins_with("places"):""" + M + """
		await PlacesExt.shot(mode, main, player)
		return
"""),
])
patch("tests/test_runner.gd", [
    ("""		"social": SocialExt.selftest(),
""", """		"social": SocialExt.selftest(),
		"places": PlacesExt.selftest(),""" + M + """
"""),
])
print("ok")
