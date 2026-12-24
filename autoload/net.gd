extends Node
## Session management: ENet (direct IP / local) and Steam lobbies. Host = peer 1 (listen server).

signal connection_ok()
signal connection_failed(reason: String)
signal peer_registered(id: int)
signal peer_left(id: int)
signal server_closed()
signal peer_ready(id: int)

const PORT := 24565
const MAX_PLAYERS := 10

enum Mode { NONE, ENET, STEAM }

var mode: Mode = Mode.NONE
var hosting := false  # true only on the machine that hosts the session (owns the save)
var players: Dictionary = {}  # peer_id -> {name, appearance, steam_id}
var ready_peers: PackedInt32Array = PackedInt32Array()  # peers that have the world spawned (safe to receive node RPCs)
var join_address: String = ""

## Network protocol: game version + NET_REV. Two builds only play together when this matches
## exactly (RPCs are matched by index, so a different build would call the wrong functions).
var protocol := ""
## Raw handshake packets (plain bytes, independent of RPC numbering, so they work across builds):
## client -> host "BHR?<protocol>", host -> client "BHR=ok" or "BHR!<reason>".
const HELLO := "BHR?"
const HELLO_OK := "BHR=ok"
const REJECT := "BHR!"
const HELLO_TIMEOUT := 15.0


## A steady clock for movement that arrives over the network (one per remote player or car).
## Packets are only read once a frame and the internet delivers them unevenly, so "the moment it
## arrived" is a bad time stamp: a running friend would speed up and slow down many times a second.
## Every movement packet carries the sender's own movement clock instead (Player._send_state); the
## stamp is "when it was sent, plus the usual delay", and the usual delay is learned slowly from
## the arrivals. Checked with tools/netsim.py (a model of sender, network and receiver).
class SteadyClock:
	var delay := NAN        # usual gap between the sender's clock and ours (travel time included)
	var heard := 0.0        # when the newest packet really arrived (tests compare against this)
	var _odd_since := -1.0

	func stamp(sent: float, now: float) -> float:
		heard = now
		var d := now - sent
		if is_nan(delay):
			delay = d
		elif absf(d - delay) > 0.25:
			# far off the usual delay. A late bunch after a hitch is simply late; only believe a
			# new delay once it has stayed (the sender froze for a moment, or its clock restarted)
			if _odd_since < 0.0:
				_odd_since = now
			elif now - _odd_since > 0.35:
				delay = d
				_odd_since = -1.0
		else:
			_odd_since = -1.0
			delay = lerpf(delay, d, 0.1)
		return sent + delay
var _verified: Dictionary = {}   # host: peer -> true once its hello matched
var _rejected: Dictionary = {}   # host: peers being kicked (ignore everything they send)
var _hello_wait := -1.0          # client: seconds since connecting without the host's answer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	(multiplayer as SceneMultiplayer).peer_packet.connect(_on_peer_packet)
	Steamworks.lobby_created_ok.connect(_on_steam_lobby_created)
	Steamworks.lobby_joined_ok.connect(_on_steam_lobby_joined)
	Steamworks.lobby_failed.connect(func(r: String) -> void: connection_failed.emit(r))
	# Never decode objects from the network.
	(multiplayer as SceneMultiplayer).allow_object_decoding = false
	protocol = _compute_protocol()
	_hook_game.call_deferred()
	if OS.get_cmdline_user_args().has("--proto-mismatch-test"):
		protocol += "-test"   # pretend to be a different build (tests the version check)
	print("[net] protocol %s" % protocol)


func _hook_game() -> void:
	Game.state_loaded.connect(_on_game_state_loaded, CONNECT_DEFERRED)


## Late join: things that only listen for small updates (store delivery pallets, cargo-truck loads,
## crates riding in vehicles) refresh once the full state from the host has arrived.
func _on_game_state_loaded() -> void:
	if multiplayer.is_server():
		return
	Game.stock_changed.emit()
	for vname in Game.goods:
		Game.cargo_changed.emit(String(vname))
	Game.wanted_changed.emit()


## Deterministic on purpose: an earlier version hashed the scripts' RPC lists, but that hash came
## out different between two runs of the same build (script load order), so it is NOT used.
## Bump NET_REV whenever an @rpc is added/removed/changed, and application/config/version for builds.
const NET_REV := 9   # 9: the new map is the game (Evergreen Valley; places, planes, cozy interiors, social, story on the plan); 8: the full version (new seats: items, start, story, hunt, haul, cozy, orders, social; save version 2); 7: wild land (felling, claiming), guns and the range, structure building; 5: toy fights (block, shop, held gear), new bear states, bank, casino, cinema, cave, beds; 2: plug-in board state message (master); 3: player movement packets carry the sender's movement clock; 4: plug-in seats add messages and shared state (punching, bear, garage, arcade scores, drag race)


func _compute_protocol() -> String:
	var ver := str(ProjectSettings.get_setting("application/config/version", "dev"))
	# --- map seat --- host and friend must build the same map: a friend on the other map is refused like a
	# different build (the map plan's version too, so two different plans never meet)
	var map_tag := ("-map%d" % int(MapPlan.data().get("version", 0))) if MapPlan.on() else ""
	return "%s-n%d%s" % [ver, NET_REV, map_tag]


func _process(delta: float) -> void:
	# client: the host must answer our hello; an old or different build never does
	if _hello_wait < 0.0:
		return
	_hello_wait += delta
	if _hello_wait > HELLO_TIMEOUT:
		_hello_wait = -1.0
		print("[net] host never answered the version check")
		_fail_and_leave("The host didn't answer. They may have a different version of Big Head Ranch - everyone needs the same build.")


func _fail_and_leave(reason: String) -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	ready_peers = PackedInt32Array()
	connection_failed.emit(reason)


func _on_peer_packet(id: int, data: PackedByteArray) -> void:
	if data.size() > 200:
		return
	var s := data.get_string_from_utf8()
	if multiplayer.is_server():
		if not s.begins_with(HELLO) or _rejected.has(id):
			return
		var theirs := s.substr(HELLO.length(), 64)
		if theirs == protocol:
			_verified[id] = true
			_send_raw(id, HELLO_OK)
		else:
			print("[net] peer %d has a different version (%s, ours %s)" % [id, theirs, protocol])
			_reject(id, "version:" + protocol)
		return
	if id != 1:
		return
	if s == HELLO_OK:
		_hello_wait = -1.0
	elif s.begins_with(REJECT):
		_hello_wait = -1.0
		var why := s.substr(REJECT.length(), 80)
		var msg := "The host turned you away."
		if why.begins_with("version:"):
			msg = "Different game version: the host has %s, you have %s. Everyone needs the same build of Big Head Ranch." % [why.substr(8), protocol]
		elif why == "full":
			msg = "That ranch is full (%d players max)." % MAX_PLAYERS
		print("[net] rejected by host: %s" % why)
		_fail_and_leave(msg)


func _send_raw(id: int, text: String) -> void:
	(multiplayer as SceneMultiplayer).send_bytes(text.to_utf8_buffer(), id, MultiplayerPeer.TRANSFER_MODE_RELIABLE)


## Host: tell a peer why, then drop them a moment later (so the message gets out first).
func _reject(id: int, why: String) -> void:
	if _rejected.has(id):
		return
	_rejected[id] = true
	_send_raw(id, REJECT + why)
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		var mp := multiplayer.multiplayer_peer
		if mp != null and not (mp is OfflineMultiplayerPeer) and multiplayer.is_server() and multiplayer.get_peers().has(id):
			mp.disconnect_peer(id))


## ENet: notice a crashed/vanished peer after ~20 s instead of the default 30 s.
func _set_timeout(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		var pp := (mp as ENetMultiplayerPeer).get_peer(id)
		if pp:
			pp.set_timeout(32, 5000, 20000)


func _notification(what: int) -> void:
	# quitting the game: tell everyone right away (otherwise friends wait for a timeout)
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not is_inside_tree():
			return
		var mp := multiplayer.multiplayer_peer
		if mp != null and not (mp is OfflineMultiplayerPeer):
			mp.close()
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
			ready_peers = PackedInt32Array()


func is_online() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer) \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1


# ---------------------------------------------------------------- hosting / joining
func host_enet(port: int = PORT) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		connection_failed.emit("Could not open port %d (is another game already hosting?)" % port)
		return
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	mode = Mode.ENET
	host_port = port
	_host_started()


var host_port := PORT   # the port we host direct-IP games on


## One plain sentence for the pause card: which address friends should type to join you.
## LAN addresses first (same Wi-Fi), VPN ones (Tailscale/ZeroTier/Hamachi style) as a second
## choice; virtual adapters (WSL, Hyper-V, VirtualBox, VMware, Docker) are left out.
func host_address_hint() -> String:
	var lan: Array[String] = []
	var vpn: Array[String] = []
	for itf in IP.get_local_interfaces():
		var nm := (String(itf.get("friendly", "")) + " " + String(itf.get("name", ""))).to_lower()
		var virtual_adapter := false
		for bad in ["vethernet", "wsl", "hyper-v", "virtualbox", "vmware", "docker", "loopback", "vbox", "bluetooth"]:
			if bad in nm:
				virtual_adapter = true
		for a in itf.get("addresses", []):
			var ip := String(a)
			if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254"):
				continue
			var parts := ip.split(".")
			var o1 := int(parts[0])
			var o2 := int(parts[1])
			if o1 == 100 and o2 >= 64 and o2 <= 127:
				vpn.append(ip)   # carrier-grade NAT range: Tailscale and friends
			elif virtual_adapter:
				continue
			elif (o1 == 192 and o2 == 168) or o1 == 10 or (o1 == 172 and o2 >= 16 and o2 <= 31):
				lan.append(ip)
			else:
				vpn.append(ip)
	var port_txt := "" if host_port == PORT else ":%d" % host_port
	var out := ""
	if not lan.is_empty():
		out = "Friends on the same Wi-Fi join: %s%s" % [lan[0], port_txt]
		if lan.size() > 1:
			out += "  (or %s)" % ", ".join(lan.slice(1, 3))
	if not vpn.is_empty():
		out += ("\n" if out != "" else "") + "Over a VPN (Tailscale etc.) friends join: %s%s" % [vpn[0], port_txt]
	if out == "":
		out = "No network found. Use 'Host with Steam friends' instead."
	return out + "\nOver the internet, 'Host with Steam friends' is easiest (no IP needed)."


func join_enet(address: String, port: int = PORT) -> void:
	var peer := ENetMultiplayerPeer.new()
	address = address.strip_edges()
	if ":" in address:
		var p := address.split(":")
		address = p[0]
		port = int(p[1])
	join_address = address
	var err := peer.create_client(address, port)
	if err != OK:
		connection_failed.emit("Could not start connection to %s" % address)
		return
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	mode = Mode.ENET


func host_steam() -> void:
	if not Steamworks.available:
		connection_failed.emit("Steam is not running or not available. Use \"Host without Steam (same Wi-Fi or IP address)\" instead.")
		return
	Steamworks.create_lobby(true)


func join_steam(lobby_id: int) -> void:
	if not Steamworks.available:
		connection_failed.emit("Steam is not available")
		return
	Steamworks.join_lobby(lobby_id)


func _on_steam_lobby_created(_lobby_id: int) -> void:
	if not ClassDB.class_exists("SteamMultiplayerPeer"):
		connection_failed.emit("SteamMultiplayerPeer missing")
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	_enable_relay(peer)
	var err: int = peer.call("create_host", 0)
	if err != OK:
		connection_failed.emit("Steam host failed (%d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	mode = Mode.STEAM
	_host_started()


func _on_steam_lobby_joined(lobby_id: int) -> void:
	var owner := Steamworks.lobby_owner_id()
	if owner == 0 or owner == Steamworks.steam_id:
		connection_failed.emit("Lobby has no host")
		return
	var their := Steamworks.lobby_version()
	if their != "" and their != protocol:
		print("[net] lobby %d runs %s, we run %s" % [lobby_id, their, protocol])
		connection_failed.emit("Different game version: your friend has %s, you have %s. Everyone needs the same build of Big Head Ranch." % [their, protocol])
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	_enable_relay(peer)
	var err: int = peer.call("create_client", owner, 0)
	if err != OK:
		connection_failed.emit("Steam connect failed (%d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	mode = Mode.STEAM
	print("[net] joining steam lobby %d owner %d" % [lobby_id, owner])


func _enable_relay(peer: Object) -> void:
	# client->client traffic (player/vehicle states) is relayed through the host
	for prop in peer.get_property_list():
		if prop.name == "server_relay":
			peer.set("server_relay", true)


func _host_started() -> void:
	hosting = true
	players.clear()
	_verified.clear()
	_rejected.clear()
	ready_peers = PackedInt32Array([1])
	players[1] = {"name": Settings.player_name, "appearance": Settings.appearance, "steam_id": Steamworks.steam_id}
	print("[net] hosting (%s)" % ("steam" if mode == Mode.STEAM else "enet"))
	connection_ok.emit()
	peer_registered.emit(1)


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Steamworks.leave_lobby()
	players.clear()
	ready_peers = PackedInt32Array()
	_verified.clear()
	_rejected.clear()
	_hello_wait = -1.0
	mode = Mode.NONE
	hosting = false


## Peers other than me that are ready to receive per-node RPCs.
func targets() -> PackedInt32Array:
	var out := PackedInt32Array()
	var me := my_id()
	for id in ready_peers:
		if id != me:
			out.append(id)
	return out


## Client: tell the host my world is spawned. Host: record and broadcast the ready list.
func mark_ready() -> void:
	if multiplayer.is_server():
		return
	_client_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not players.has(id) or ready_peers.has(id):
		return
	ready_peers.append(id)
	_sync_ready.rpc(ready_peers)
	peer_ready.emit(id)


@rpc("authority", "call_remote", "reliable")
func _sync_ready(list: PackedInt32Array) -> void:
	ready_peers = list


# ---------------------------------------------------------------- callbacks
func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[net] peer connected %d" % id)
		_set_timeout(id)


func _on_peer_disconnected(id: int) -> void:
	var ri := ready_peers.find(id)
	if ri >= 0:
		ready_peers.remove_at(ri)
	_verified.erase(id)
	_rejected.erase(id)
	_chat_t.erase(id)
	if players.has(id):
		print("[net] peer left %d (%s)" % [id, players[id].name])
		players.erase(id)
		peer_left.emit(id)
		if multiplayer.is_server():
			_sync_players.rpc(_public_players())


func _on_connected_to_server() -> void:
	print("[net] connected as %d" % multiplayer.get_unique_id())
	_set_timeout(1)
	# version check first (raw bytes arrive before the registration RPC on the same channel)
	_send_raw(1, HELLO + protocol)
	_hello_wait = 0.0
	connection_ok.emit()
	_register.rpc_id(1, Settings.player_name, Settings.appearance, Steamworks.steam_id)


func _on_connection_failed() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	connection_failed.emit("Could not connect. Check the address, and that the host's game is running.")


func _on_server_disconnected() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	ready_peers = PackedInt32Array()
	_hello_wait = -1.0
	print("[net] disconnected from the host")
	server_closed.emit()


# ---------------------------------------------------------------- registration
@rpc("any_peer", "call_remote", "reliable")
func _register(pname: Variant, appearance: Variant, steam_id: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) or _rejected.has(id):
		return
	if not _verified.has(id):
		# an older build that doesn't know the version check
		print("[net] peer %d registered without a version check" % id)
		_reject(id, "version:" + protocol)
		return
	if players.size() >= MAX_PLAYERS:
		_reject(id, "full")
		return
	var n := clean_text(str(pname)).substr(0, 20)
	if n == "":
		n = "Rancher%d" % (id % 1000)
	n = _unique_name(n)
	players[id] = {
		"name": n,
		"appearance": Settings.sanitize_appearance(appearance),
		"steam_id": int(steam_id) if steam_id is int else 0,
	}
	_sync_players.rpc(_public_players())
	peer_registered.emit(id)


@rpc("authority", "call_remote", "reliable")
func _sync_players(list: Variant) -> void:
	if typeof(list) != TYPE_DICTIONARY:
		return
	players.clear()
	for k in list:
		var v: Variant = list[k]
		if typeof(v) == TYPE_DICTIONARY:
			players[int(k)] = {"name": str(v.get("name", "?")).substr(0, 20), "appearance": Settings.sanitize_appearance(v.get("appearance")), "steam_id": int(v.get("steam_id", 0))}
	Events.players_changed.emit()


## Two friends with the same name would share a backpack and confuse chat: add a number.
func _unique_name(n: String) -> String:
	var taken := {}
	for k in players:
		taken[String(players[k].name)] = true
	if not taken.has(n):
		return n
	for k in range(2, 20):
		var cand := "%s %d" % [n.substr(0, 17), k]
		if not taken.has(cand):
			return cand
	return n


func _public_players() -> Dictionary:
	Events.players_changed.emit()
	return players.duplicate(true)


var _chat_t: Dictionary = {}


static func clean_text(t: String) -> String:
	var out := ""
	for c in t:
		out += " " if c.unicode_at(0) < 32 else c
	return out.strip_edges().substr(0, 140)


func send_chat(text: String) -> void:
	text = clean_text(text)
	if text == "":
		return
	if is_online():
		_chat.rpc(text)
	_show_chat(my_id(), text)


@rpc("any_peer", "call_remote", "reliable")
func _chat(text: Variant) -> void:
	var id := multiplayer.get_remote_sender_id()
	if typeof(text) != TYPE_STRING or not players.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_chat_t.get(id, -99999)) < 800:
		return
	_chat_t[id] = now
	var t := clean_text(text as String)
	if t != "":
		_show_chat(id, t)


func _show_chat(id: int, text: String) -> void:
	Events.toast.emit("[%s] %s" % [player_name(id), text])


func player_name(id: int) -> String:
	if players.has(id):
		return players[id].name
	return "Rancher"


## Update my appearance (character creator / clothing store) and broadcast.
func update_my_appearance(app: Dictionary) -> void:
	Settings.appearance = Settings.sanitize_appearance(app)
	Settings.save_settings()
	if is_online():
		_set_appearance.rpc(Settings.appearance)
	else:
		_apply_appearance(my_id(), Settings.appearance)


@rpc("any_peer", "call_local", "reliable")
func _set_appearance(app: Variant) -> void:
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = my_id()
	elif not players.has(id):
		return
	_apply_appearance(id, Settings.sanitize_appearance(app))


func _apply_appearance(id: int, app: Dictionary) -> void:
	if players.has(id):
		players[id].appearance = app
	var world := get_tree().get_first_node_in_group("world")
	if world and world.has_method("apply_appearance"):
		world.apply_appearance(id, app)
