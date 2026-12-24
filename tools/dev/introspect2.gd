extends SceneTree
func _init() -> void:
	for m in ClassDB.class_get_method_list("Steam", true):
		var n: String = m.name
		if n.contains("FriendGame") or n.contains("RichPresence") or n == "getFriendPersonaState" or n == "getFriendRelationship":
			var args := []
			for a in m.args: args.append("%s:%s" % [a.name, type_string(a.type)])
			print("  ", n, "(", ", ".join(args), ") -> ", type_string(m.return.type))
	quit()
