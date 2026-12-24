class_name HaulDefs
extends RefCounted
## Haul seat: numbers of the trailers, the tow ball and Grandpa's pickup (docs/full/GAME_DESIGN.md 12).
## Prices and holds come from Defs.FULL_TRAILERS / FULL_SLOTS / FULL_TOWS; this file adds what the game needs
## to draw and tow them. Model spots are the art seat's (docs/full/ART_MANIFEST.md): model space, front = +Z,
## origin = the ground under the middle of the axles. In the game a trailer's body faces -Z like every car, so
## a spot (x, y, z) of the model is (-x, y, -z) on the body.

## Model files: the art seat's first, then a stand-in of ours; neither there = a plain box trailer from code.
const ART := "res://assets/models/full/art/%s.glb"
const OURS := "res://assets/models/full/haul/%s.glb"

## hitch = the coupler (model space), bed = what the load stands on (body space: pos, size across x along),
## box = the body's collision box (model space centre and size, the tongue left out so the car never touches
## it), ramp = degrees the node "ramp" turns to lie on the ground, len = coupler to the tail.
const TRAILERS := {
	"trailer_stock": {"hitch": Vector3(0, 0.42, 3.70), "bed": {"pos": Vector3(0, 0.46, 0.1), "size": Vector2(1.9, 4.2), "cols": 2, "rows": 4},
		"box": [Vector3(0, 1.25, -0.05), Vector3(2.3, 1.7, 4.6)], "ramp": -104.0, "len": 6.13, "jack": 0.42},
	"trailer_flat": {"hitch": Vector3(0, 0.56, 4.20), "bed": {"pos": Vector3(0, 0.67, 0.0), "size": Vector2(2.1, 5.0), "cols": 3, "rows": 4, "deck": true},
		"box": [Vector3(0, 0.45, -0.1), Vector3(2.5, 0.5, 5.4)], "ramp": -108.0, "len": 6.96, "jack": 0.56},
	"trailer_big": {"hitch": Vector3(0, 0.42, 5.10), "bed": {"pos": Vector3(0, 0.46, 0.1), "size": Vector2(2.1, 7.0), "cols": 2, "rows": 6},
		"box": [Vector3(0, 1.25, -0.05), Vector3(2.5, 1.7, 7.4)], "ramp": -104.0, "len": 8.93, "jack": 0.42},
}

const TOW_MAX_ANGLE := deg_to_rad(60.0)   # the trailer's angle to the car never grows past this (12.3)
const TOW_SPEED := 0.85                   # top speed with a trailer on the hook
const HITCH_REACH := 2.5                  # the ball within this of the coupler: "E - Hitch"
const BALL_Y := 0.46                      # height of the tow ball over the ground (the car standing level)
const OLD_ENGINE := 0.8                   # Grandpa's pickup before the garage restores it
const OLD_PAINT := "#7f8c74"              # faded sage, with the art seat's rust patches over it
const OLD_FUEL := 0.25                    # a quarter tank on arrival
const OLD_SLOTS := 6
const RESTORED_SLOTS := 8


static func is_trailer(type: String) -> bool:
	return TRAILERS.has(type) and Defs.FULL_TRAILERS.has(type)


## The wheelbarrow (12.4): a vehicle row too, pushed by a player.
const BARROW := "wheelbarrow"
const BARROW_SLOTS := 2
const BARROW_ROW := {"hitch": Vector3(0, 0.5, -0.85), "bed": {"pos": Vector3(0, 0.46, 0.02), "size": Vector2(0.55, 0.8), "cols": 1, "rows": 2},
	"box": [Vector3(0, 0.45, 0.1), Vector3(0.7, 0.55, 1.0)], "ramp": 0.0, "len": 1.76, "jack": 0.0}


## Trailers and the wheelbarrow: rows of Game.vehicles whose node is ours, not a car.
static func is_towed(type: String) -> bool:
	return is_trailer(type) or type == BARROW


static func barrow_def() -> Dictionary:
	return {"name": "Wheelbarrow", "model": model_path(BARROW), "price": 4000, "mass": 40.0, "engine": 0.0, "top_speed": 0.0,
		"grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.2, "anti_roll": 0.5, "drive": "none", "seats": 0, "steer": 0.0,
		"cargo": 0, "scale": 1.0, "cargo_bed": BARROW_ROW.bed, "trailer": true}


## The row a Vehicle node reads as its `def` (name, model, bed, no engine). Any PC.
static func vehicle_def(type: String) -> Dictionary:
	var t: Dictionary = TRAILERS.get(type, TRAILERS.trailer_stock)
	var f: Dictionary = Defs.FULL_TRAILERS.get(type, {})
	return {"name": String(f.get("name", "Trailer")), "model": model_path(type), "price": int(f.get("price", 0)),
		"mass": 900.0, "engine": 0.0, "top_speed": 0.0, "grip": 1.0, "rear_grip": 1.0, "drift": 0.0, "com_y": 0.3,
		"anti_roll": 0.5, "drive": "none", "seats": 0, "steer": 0.0, "cargo": 0, "scale": 1.0, "cargo_bed": t.bed, "trailer": true}


## The model file for a trailer kind ("" = none on disk: draw the box from code).
static func model_path(type: String, ramp_down: bool = false) -> String:
	var stem := type + ("_ramp_down" if ramp_down else "")
	for fmt: String in [ART, OURS]:
		var p := fmt % stem
		if ResourceLoader.exists(p):
			return p
	return ""


## The coupler on the trailer body (body space, -Z = front).
static func coupler(type: String) -> Vector3:
	var h: Vector3 = (TRAILERS.get(type, TRAILERS.trailer_stock) as Dictionary).hitch
	return Vector3(-h.x, h.y, -h.z)


## The tow ball of a car, body space: just behind the middle of its rear bumper.
static func ball(car: Vehicle) -> Vector3:
	return Vector3(0.0, BALL_Y + 0.02, car.half_length() + 0.08)


## Can this vehicle type pull a trailer?
static func tows(type: String) -> bool:
	return Defs.FULL_TOWS.has(type) or (type == "bramble")
