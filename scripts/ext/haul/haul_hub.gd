class_name HaulHub
extends Node
## Haul seat: one small node in the world that listens (vehicles appearing, a new day) so the static HaulExt can
## keep every car and trailer node in step with its state. Nothing per picture or per tick: a slow timer runs
## only while a test drive is on (the host's watch, the driver's countdown).

const UiKit := preload("res://scripts/ui/ui_kit.gd")

var _queued := false
var _tick: Timer
var _my_test := ""          # the test car I drive ("" = none)
var _my_left := 0.0
var _chip: PanelContainer = null
var _chip_l: Label = null
var _layer: CanvasLayer = null


func _ready() -> void:
	Game.vehicles_changed.connect(refresh_soon)
	Game.state_loaded.connect(refresh_soon)
	Game.day_started.connect(_on_day)
	Game.animals_changed.connect(_on_animals)
	_tick = Timer.new()
	_tick.wait_time = 0.25
	_tick.timeout.connect(_on_tick)
	add_child(_tick)
	refresh_soon()
	if _host():
		# a few seconds in, when every seat has put its doors and stores up: Grandpa's pickup gets clear doors
		get_tree().create_timer(4.0).timeout.connect(HaulExt.clear_grandpas_doors)


## Several changes in one frame make one refresh at its end.
func refresh_soon() -> void:
	if _queued:
		return
	_queued = true
	_refresh.call_deferred()


func _host() -> bool:
	return multiplayer.is_server() or not Net.is_online()


func _refresh() -> void:
	_queued = false
	HaulExt.refresh_nodes()
	if _host():
		HaulExt.host_check()
	_check_tests()


func _on_day(_d: int) -> void:
	if _host():
		HaulExt.charge_rent()


func _on_animals() -> void:
	if _host():
		HaulExt.note_loads()


# ------------------------------------------------------------------ test drives
func _check_tests() -> void:
	var mine := ""
	for vn: String in HaulExt.tests:
		if int((HaulExt.tests[vn] as Array)[0]) == Net.my_id():
			mine = vn
	if mine != _my_test:
		if _my_test != "" and mine == "":
			_back_to_lot()
		_my_test = mine
		if mine != "":
			_my_left = float((HaulExt.tests[mine] as Array)[1])
	_show_chip(_my_test != "")
	var busy := _my_test != "" or (_host() and not HaulExt.tests.is_empty())
	if busy and _tick.is_stopped():
		_tick.start()
	elif not busy and not _tick.is_stopped():
		_tick.stop()


func _on_tick() -> void:
	if _host() and not HaulExt.tests.is_empty():
		HaulExt.test_tick()
	if _my_test == "":
		return
	_my_left -= _tick.wait_time
	var car := HaulExt._node(_my_test)
	var far := 0.0
	if car and HaulDealer.lot_on:
		far = Vector2(car.global_position.x - HaulDealer.lot_xf.origin.x, car.global_position.z - HaulDealer.lot_xf.origin.z).length()
	if _chip_l:
		var s := maxi(0, int(ceil(_my_left)))
		_chip_l.text = "TEST DRIVE  %d:%02d   -   %d m from the lot (600 m at most)" % [s / 60, s % 60, int(far)]
	if _my_left <= 0.0 or far > HaulExt.TEST_RANGE:
		_my_left = 9999.0
		end_my_test()


## This PC's test drive ends: the car is stopped first (stepping out of a fast car would tumble the player),
## then the host takes it back.
func end_my_test() -> void:
	var car := HaulExt._node(_my_test)
	if car and car.is_multiplayer_authority():
		car.test_input = {}
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
	Game.request("haul_test_end", [])


func _show_chip(on: bool) -> void:
	if not on:
		if _layer:
			_layer.queue_free()
			_layer = null
			_chip = null
			_chip_l = null
		return
	if _layer:
		return
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_chip = PanelContainer.new()
	_chip.add_theme_stylebox_override("panel", UiKit.box(UiKit.PAPER, UiKit.GOLD, 2, UiKit.px(10), UiKit.px(14), UiKit.px(6)))
	_chip.anchor_left = 0.5
	_chip.anchor_right = 0.5
	_chip.offset_top = UiKit.px(70)
	_chip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_chip)
	_chip_l = UiKit.label("TEST DRIVE", UiKit.T_BODY, UiKit.INK, "bold")
	_chip.add_child(_chip_l)


## The test is over on this PC: a short fade, and I stand at the lot again.
func _back_to_lot() -> void:
	var fade := ColorRect.new()
	fade.color = Color(0.1, 0.08, 0.06, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	layer.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.35)
	tw.tween_callback(func() -> void:
		var p := get_tree().get_first_node_in_group("local_player") as Node3D
		if p and HaulDealer.lot_on:
			var at := HaulDealer.lot_xf * Vector3(0, 0, 7.5)
			# not solid for a few ticks: a body put down by hand next to a car would shove the car away
			var shape := p.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if shape:
				shape.disabled = true
			p.global_position = Vector3(at.x, MapBuilder.height(at.x, at.z) + 0.4, at.z)
			if p is CharacterBody3D:
				(p as CharacterBody3D).velocity = Vector3.ZERO
			if shape:
				get_tree().create_timer(0.1).timeout.connect(func() -> void:
					if is_instance_valid(shape):
						shape.disabled = false)
		Events.toast.emit("The test drive is over - the car is back on the lot."))
	tw.tween_property(fade, "color:a", 0.0, 0.45)
	tw.tween_callback(layer.queue_free)
