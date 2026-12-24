extends RefCounted
## A photo for every chapter (design 19, SHOULD): when a chapter ends, every PC takes a real picture of its
## own view of the world (rendered once by a second camera, so the play screen is not on it) and the
## journal pins it on that chapter's page. Each PC keeps its own photos next to its saves
## (<save dir>/photos/<ranch>_chapter_<n>.jpg); with --nosave they live in memory only.
## Use it with:  const StoryPhotos := preload("res://scripts/ext/story/story_photos.gd")

const W := 640
const H := 360

static var _tex: Dictionary = {}   ## "<ranch>_<chapter>" -> ImageTexture


## The ranch's photo id: the host gives every ranch a number once (it travels with the story state).
static func ranch() -> int:
	if not StoryState.flags.has("rid") and Net.is_host():
		StoryState.flags["rid"] = 1 + randi() % 999999999
	return int(StoryState.flags.get("rid", 0))


static func _key(chapter_i: int) -> String:
	return "%d_%d" % [ranch(), chapter_i]


static func _path(chapter_i: int) -> String:
	return "%s/photos/%d_chapter_%d.jpg" % [Game.save_dir, ranch(), chapter_i]


## Take the photo of a chapter that just ended (once; a later chapter end never replaces it).
static func take(host: Node, chapter_i: int) -> void:
	if DisplayServer.get_name() == "headless" or Settings.cl_bot or ranch() == 0 or has(chapter_i):
		return
	var vp := host.get_viewport()
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var sv := SubViewport.new()
	sv.size = Vector2i(W, H)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	sv.msaa_3d = vp.msaa_3d
	var c := Camera3D.new()
	c.fov = cam.fov
	c.near = cam.near
	c.far = cam.far
	c.environment = cam.environment
	c.attributes = cam.attributes
	c.cull_mask = cam.cull_mask
	sv.add_child(c)
	host.add_child(sv)
	c.global_transform = cam.global_transform
	c.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(sv):
		return
	var img := sv.get_texture().get_image()
	sv.queue_free()
	if img == null or img.is_empty():
		return
	_tex[_key(chapter_i)] = ImageTexture.create_from_image(img)
	if not Settings.cl_nosave:
		DirAccess.make_dir_recursive_absolute(Game.save_dir + "/photos")
		img.save_jpg(_path(chapter_i), 0.85)
	print("[story] photo of chapter %d taken" % chapter_i)


static func has(chapter_i: int) -> bool:
	return _tex.has(_key(chapter_i)) or (not Settings.cl_nosave and FileAccess.file_exists(_path(chapter_i)))


## The photo of a chapter, or null (a friend who joined later, or a chapter skipped by the owner, has none).
static func get_tex(chapter_i: int) -> Texture2D:
	var k := _key(chapter_i)
	if _tex.has(k):
		return _tex[k]
	if Settings.cl_nosave or ranch() == 0 or not FileAccess.file_exists(_path(chapter_i)):
		return null
	var img := Image.load_from_file(_path(chapter_i))   # a picture this PC wrote itself, never a Resource
	if img == null or img.is_empty() or img.get_width() > 2048 or img.get_height() > 2048:
		return null
	_tex[k] = ImageTexture.create_from_image(img)
	return _tex[k]
