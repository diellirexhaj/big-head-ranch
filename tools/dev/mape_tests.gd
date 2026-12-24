extends Node
## Runs only the traffic tests of the new map (tests/plan_traffic_tests.gd), for quick checks while working on them:
##   "$G" --headless --path . res://tools/dev/mape_tests.tscn
## The full unit tests (tests/test_runner.tscn) run the same tests at the end of the traffic tests.


func _ready() -> void:
	var count := [0, 0]
	var check := func(ok: bool, what: String) -> void:
		count[0] += 1
		if not ok:
			count[1] += 1
		print(("  ok    " if ok else "  FAIL  ") + what)
	var t0 := Time.get_ticks_msec()
	(load("res://tests/plan_traffic_tests.gd") as GDScript).call("run", self, check)
	print("MAPE TESTS %s: %d checks, %d failed, %.1f s" % ["PASSED" if count[1] == 0 else "FAILED", count[0], count[1], float(Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(0 if count[1] == 0 else 1)
