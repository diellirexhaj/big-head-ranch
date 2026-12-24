extends Node
## Debug: prints microphone capture stats for 6 seconds.
func _ready() -> void:
	var bus := AudioServer.get_bus_index("Mic")
	if bus == -1:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.set_bus_mute(bus, true)
		AudioServer.add_bus_effect(bus, AudioEffectCapture.new())
	var cap := AudioServer.get_bus_effect(bus, 0) as AudioEffectCapture
	var mic := AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "Mic"
	add_child(mic)
	mic.play()
	print("[mic] input device: ", AudioServer.input_device, " devices: ", AudioServer.get_input_device_list())
	for i in 6:
		await get_tree().create_timer(1.0).timeout
		var n := cap.get_frames_available()
		var buf := cap.get_buffer(n)
		var peak := 0.0
		for f in buf:
			peak = maxf(peak, absf(f.x))
		print("[mic] second %d: frames=%d peak=%.4f" % [i, n, peak])
	get_tree().quit()
