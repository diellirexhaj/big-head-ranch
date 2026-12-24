extends SceneTree
## Dev helper: builds the traffic lane graph and writes it to logs/traffic_graph.json so it can be
## drawn and checked by eye.  Run: godot --headless --path . -s res://tools/dev/traffic_probe.gd


func _initialize() -> void:
	TrafficGraph.build()
	var out := {"nodes": [], "segs": []}
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		(out.nodes as Array).append({"id": j.id, "x": j.pos.x, "z": j.pos.y, "ins": j.ins.size(), "outs": j.outs.size(), "conns": j.conns.size(), "edges": j.edges.size()})
	for s in TrafficGraph.segs:
		var sg: TrafficGraph.Seg = s
		var pts: Array = []
		for p in sg.pts:
			pts.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		(out.segs as Array).append({"id": sg.id, "kind": sg.kind, "pts": pts, "len": sg.length, "limit": sg.limit, "node": sg.node, "from": sg.from_node,
			"nexts": Array(sg.nexts), "turn": sg.turn, "conf": Array(sg.conflicts), "prio": sg.prio, "road": sg.road, "minor": sg.minor})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://logs"))
	var f := FileAccess.open("res://logs/traffic_graph.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	var short := 0
	var dead := 0
	for n in TrafficGraph.nodes:
		if (n as TrafficGraph.Junction).edges.size() == 1:
			dead += 1
	for l in TrafficGraph.lanes:
		if (TrafficGraph.segs[l] as TrafficGraph.Seg).length < 12.0:
			short += 1
	print("[probe] dead_ends=%d short_lanes=%d busiest=%d" % [dead, short, TrafficGraph.busiest_junction()])
	quit()
