extends Node
## Thin wrapper around GodotSteam. Everything degrades gracefully when Steam is missing.

signal lobby_created_ok(lobby_id: int)
signal lobby_joined_ok(lobby_id: int)
signal lobby_failed(reason: String)
signal lobby_list_received(lobbies: Array)  # Array of Dictionary {id, name, owner, members, friend}
signal join_requested_from_overlay(lobby_id: int)

const APP_ID := 480
const LOBBY_TAG_KEY := "game"
const LOBBY_TAG_VALUE := "big_head_ranch"
## Lobbies carry the network protocol (Net.protocol): game version + RPC fingerprint.
const BUILD_VERSION := "xmas-0.1"   # legacy value, kept for reference
const MAX_MEMBERS := 10

var steam: Object = null
var available: bool = false
var steam_id: int = 0
var persona: String = ""
var lobby_id: int = 0
var is_lobby_owner: bool = false
var init_message: String = "Steam not initialized"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Settings.cl_host or Settings.cl_join != "" or Settings.cl_bot:
		# Local ENet test instances never touch Steam (one Steam account per PC).
		init_message = "Steam skipped (local test mode)"
		return
	_try_init()


## Try again when Steam was not running at game start (the player may have started it since).
func retry_init() -> void:
	if available or Settings.cl_host or Settings.cl_join != "" or Settings.cl_bot:
		return
	_try_init()


func _try_init() -> void:
	_try_init_inner()
	print("[steam] ", init_message)


func _try_init_inner() -> void:
	if not Engine.has_singleton("Steam"):
		init_message = "GodotSteam not loaded"
		return
	steam = Engine.get_singleton("Steam")
	var res: Variant = steam.call("steamInitEx", APP_ID, false)
	var status := -1
	if typeof(res) == TYPE_DICTIONARY:
		status = int((res as Dictionary).get("status", -1))
		init_message = str((res as Dictionary).get("verbal", ""))
	if status != 0:
		available = false
		if init_message == "":
			init_message = "Steam init failed (is Steam running?)"
		push_warning("Steam unavailable: %s" % init_message)
		return
	available = true
	steam_id = int(steam.call("getSteamID"))
	persona = str(steam.call("getPersonaName"))
	init_message = "Steam OK: signed in as %s" % persona
	if Settings.player_name == "" or Settings.player_name.begins_with("Rancher"):
		Settings.player_name = persona.substr(0, 20)
	steam.connect("lobby_created", _on_lobby_created)
	steam.connect("lobby_joined", _on_lobby_joined)
	steam.connect("lobby_match_list", _on_lobby_match_list)
	steam.connect("join_requested", _on_join_requested)
	if steam.has_signal("join_game_requested"):
		steam.connect("join_game_requested", _on_join_game_requested)
	_check_launch_lobby()


func _process(_delta: float) -> void:
	if available:
		steam.call("run_callbacks")


func _check_launch_lobby() -> void:
	# Launched via "Join game" from Steam with +connect_lobby <id>
	var args := OS.get_cmdline_args()
	for i in args.size():
		if args[i] == "+connect_lobby" and i + 1 < args.size():
			var id := int(args[i + 1])
			if id > 0:
				call_deferred("emit_signal", "join_requested_from_overlay", id)


func create_lobby(friends_only: bool = true) -> void:
	if not available:
		lobby_failed.emit("Steam is not available")
		return
	# Lobby types: 0 private(invite only), 1 friends only, 2 public, 3 invisible
	steam.call("createLobby", 1 if friends_only else 0, MAX_MEMBERS)


func _on_lobby_created(result: int, new_lobby_id: int) -> void:
	if result != 1:
		lobby_failed.emit("Could not create Steam lobby (code %d)" % result)
		return
	lobby_id = new_lobby_id
	is_lobby_owner = true
	steam.call("setLobbyJoinable", lobby_id, true)
	steam.call("setLobbyData", lobby_id, LOBBY_TAG_KEY, LOBBY_TAG_VALUE)
	steam.call("setLobbyData", lobby_id, "version", Net.protocol)
	steam.call("setLobbyData", lobby_id, "name", "%s's ranch" % persona)
	steam.call("setLobbyData", lobby_id, "code", lobby_code(lobby_id))
	# friends-only lobbies never show up in lobby searches, so friends find us through rich presence
	steam.call("setRichPresence", "bhr_lobby", str(lobby_id))
	steam.call("setRichPresence", "status", "Hosting a ranch in Big Head Ranch")
	steam.call("setRichPresence", "connect", "+connect_lobby %d" % lobby_id)
	print("[steam] lobby created %d code %s" % [lobby_id, lobby_code(lobby_id)])
	lobby_created_ok.emit(lobby_id)


func join_lobby(id: int) -> void:
	if not available:
		lobby_failed.emit("Steam is not available")
		return
	is_lobby_owner = false
	steam.call("joinLobby", id)


func _on_lobby_joined(new_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != 1:
		lobby_failed.emit("Could not join lobby (code %d)" % response)
		return
	lobby_id = new_lobby_id
	if is_lobby_owner:
		return  # owner also receives lobby_joined; nothing else to do
	lobby_joined_ok.emit(lobby_id)


func leave_lobby() -> void:
	if available:
		steam.call("clearRichPresence")
	if available and lobby_id != 0:
		steam.call("leaveLobby", lobby_id)
	lobby_id = 0
	is_lobby_owner = false


func request_lobby_list() -> void:
	if not available:
		lobby_list_received.emit([])
		return
	steam.call("addRequestLobbyListStringFilter", LOBBY_TAG_KEY, LOBBY_TAG_VALUE, 0)  # 0 = equal
	steam.call("addRequestLobbyListDistanceFilter", 3)  # worldwide
	steam.call("addRequestLobbyListResultCountFilter", 50)
	steam.call("requestLobbyList")


## Lobbies that Steam friends are hosting/in right now (works for friends-only lobbies).
func friend_lobbies() -> Array:
	var out: Array = []
	if not available:
		return out
	var flags := 0x04
	var n := int(steam.call("getFriendCount", flags))
	for i in n:
		var fid := int(steam.call("getFriendByIndex", i, flags))
		var lid := 0
		var rp := str(steam.call("getFriendRichPresence", fid, "bhr_lobby"))
		if rp.is_valid_int():
			lid = int(rp)
		if lid == 0:
			var gp: Variant = steam.call("getFriendGamePlayed", fid)
			if gp is Dictionary and int((gp as Dictionary).get("id", 0)) == APP_ID:
				lid = int((gp as Dictionary).get("lobby", 0))
		if lid == 0:
			continue
		out.append({"id": lid, "name": "%s's ranch" % str(steam.call("getFriendPersonaName", fid)), "code": lobby_code(lid), "members": int(steam.call("getNumLobbyMembers", lid)), "friend": true})
	return out


func _on_join_game_requested(_user: int, connect: String) -> void:
	var parts := connect.split(" ", false)
	for i in parts.size():
		if parts[i] == "+connect_lobby" and i + 1 < parts.size() and parts[i + 1].is_valid_int():
			join_requested_from_overlay.emit(int(parts[i + 1]))
			return


func _on_lobby_match_list(lobbies: Array) -> void:
	var out: Array = friend_lobbies()
	var seen := {}
	for l in out:
		seen[int(l.id)] = true
	var friends := _friend_ids()
	for l in lobbies:
		var id := int(l)
		if seen.has(id):
			continue
		if str(steam.call("getLobbyData", id, "version")) != Net.protocol:
			continue
		var owner := int(steam.call("getLobbyOwner", id))
		out.append({
			"id": id,
			"name": str(steam.call("getLobbyData", id, "name")),
			"code": str(steam.call("getLobbyData", id, "code")),
			"members": int(steam.call("getNumLobbyMembers", id)),
			"friend": friends.has(owner),
		})
	lobby_list_received.emit(out)


func _friend_ids() -> Dictionary:
	var d := {}
	if not available:
		return d
	var flags := 0x04  # k_EFriendFlagImmediate
	var n := int(steam.call("getFriendCount", flags))
	for i in n:
		d[int(steam.call("getFriendByIndex", i, flags))] = true
	return d


func _on_join_requested(new_lobby_id: int, _friend_id: int) -> void:
	join_requested_from_overlay.emit(new_lobby_id)


func open_invite_overlay() -> void:
	if available and lobby_id != 0:
		steam.call("activateGameOverlayInviteDialog", lobby_id)


## The protocol the lobby's host runs ("" if unknown).
func lobby_version() -> String:
	if not available or lobby_id == 0:
		return ""
	return str(steam.call("getLobbyData", lobby_id, "version"))


func lobby_owner_id() -> int:
	if not available or lobby_id == 0:
		return 0
	return int(steam.call("getLobbyOwner", lobby_id))


## Short human-friendly code from a lobby id (last 6 base-36 chars) for the code fallback.
static func lobby_code(id: int) -> String:
	const CHARS := "0123456789ABCDEFGHJKLMNPQRSTUVWXYZ"
	var s := ""
	var v := id & 0xFFFFFFFF
	for i in 6:
		s = CHARS[v % CHARS.length()] + s
		v = v / CHARS.length()
	return s


## Find a lobby in the last received list by code.
func find_by_code(lobbies: Array, code: String) -> int:
	# codes never hold the letters O and I (see lobby_code): a friend who heard "oh" or "eye" means 0 or 1
	code = code.strip_edges().to_upper().replace("O", "0").replace("I", "1")
	for l in lobbies:
		if str(l.code) == code:
			return int(l.id)
	return 0
