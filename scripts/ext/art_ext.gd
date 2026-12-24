class_name ArtExt
extends RefCounted
## Art seat (full version): the audit picture tours and, later, the new look (animals, icons, menus).
## This file is only the plug for scripts/ext/ext.gd; the work is in scripts/ext/art/.
## Both tours are loaded by path, so a fault in a tour file can never stop the game from starting.
## `--shot ext_art_audit` (models, icons, building fronts, car interiors) -> shots/full/.
## `--shot ext_art_goat...` -> scripts/ext/art/goat_shots.gd (the remodelled goat).
## `--shot ext_art_farm` -> scripts/ext/art/farm_shots.gd (the remade farm animals and their young).
## `--shot ext_art_ui` -> scripts/ext/art/ui_shots.gd (new pause menu, old one, shop cards with picture icons).

const ON := true
const GOAT_SHOTS := "res://scripts/ext/art/goat_shots.gd"
const AUDIT_SHOTS := "res://scripts/ext/art/audit_shots.gd"
const UI_SHOTS := "res://scripts/ext/art/ui_shots.gd"
const FARM_SHOTS := "res://scripts/ext/art/farm_shots.gd"


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


## `--shot ext_art...`: mode is the text after "ext_".
static func shot(mode: String, main: Node, player: Node3D) -> void:
	if mode.begins_with("art_farm"):   # the remade farm animals in the game (scripts/ext/art/farm_shots.gd)
		await (load(FARM_SHOTS) as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_goat"):
		if ResourceLoader.exists(GOAT_SHOTS):
			await (load(GOAT_SHOTS) as GDScript).call("run", mode, main, player)
		else:
			print("[art] no goat tour yet: ", GOAT_SHOTS)
			main.get_tree().quit()
		return
	if mode.begins_with("art_all"):   # the goat tour, then the UI tour, in one start of the game
		await (load(GOAT_SHOTS) as GDScript).call("run", mode, main, player)
		await (load(UI_SHOTS) as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_placesigns"):   # the named places' signs on the new map (--newmap)
		await (load("res://scripts/ext/art/placesign_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_fronts"):   # the fronts and signs kit on a short street in the real game
		await (load("res://scripts/ext/art/fronts_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_labels"):   # the kit's world labels on the town's people, day and night (label_shots.gd)
		await (load("res://scripts/ext/art/label_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_review"):   # the final art/UI review: every screen a player sees (review_shots.gd)
		await (load("res://scripts/ext/art/review_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_menus"):   # every menu and panel the art seat redesigns, at the window's size
		await (load("res://scripts/ext/art/menu_shots.gd") as GDScript).call("run", mode, main, player)
		return
	if mode.begins_with("art_ui"):
		await (load(UI_SHOTS) as GDScript).call("run", mode, main, player)
		return
	await (load(AUDIT_SHOTS) as GDScript).call("run", mode, main, player)
