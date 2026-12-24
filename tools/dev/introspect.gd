extends SceneTree
func _init() -> void:
	for cls in ["Steam", "SteamMultiplayerPeer"]:
		print("== ", cls, " exists=", ClassDB.class_exists(cls))
		if not ClassDB.class_exists(cls): continue
		for m in ClassDB.class_get_method_list(cls, true):
			var n: String = m.name
			if cls == "Steam" and not (n.begins_with("steamInit") or n.contains("Lobby") or n.contains("lobby") or n in ["run_callbacks","getPersonaName","getSteamID","getFriendPersonaName","activateGameOverlayInviteDialog","getFriendCount","getFriendByIndex","isSteamRunning","loggedOn","getFriendGameInfo","getLobbyOwner"]):
				continue
			var args := []
			for a in m.args: args.append("%s:%s" % [a.name, type_string(a.type)])
			print("  ", n, "(", ", ".join(args), ")")
		if cls == "Steam":
			for s in ClassDB.class_get_signal_list(cls, true):
				if s.name.contains("lobby") or s.name.contains("join"):
					var args2 := []
					for a in s.args: args2.append(a.name)
					print("  signal ", s.name, "(", ", ".join(args2), ")")
	quit()
