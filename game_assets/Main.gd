extends Node

const PORT = 8910
const MAX_CLIENTS = 4

var is_server := false
var player_name := ""
var auto_test := false
var preferred_color := -1
var _server_host := "localhost"

func _get_server_host(args: Array) -> String:
	for i in range(args.size()):
		var a = args[i]
		if a.begins_with("--host="):
			return a.split("=")[1]
		if a == "--host" and i + 1 < args.size():
			return args[i + 1]
	if OS.has_environment("GODOT_SERVER_HOST"):
		return OS.get_environment("GODOT_SERVER_HOST")
	return "localhost"

func _ready():
	var args = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	print("Args: ", args)
	auto_test = "--auto-test" in args
	GameState.spawn_map_dragons = "--dragons" in args
	for i in range(args.size()):
		var a := str(args[i])
		if a.begins_with("--stress-units="):
			GameState.stress_units_per_player = maxi(0, int(a.split("=")[1]))
		elif a.begins_with("--match-timeout="):
			GameState.match_timeout_seconds = maxf(0.0, float(a.split("=")[1]))
		elif a.begins_with("--resources="):
			GameState.starting_resource_amount = maxi(0, int(a.split("=")[1]))
		elif a == "--resources" and i + 1 < args.size():
			GameState.starting_resource_amount = maxi(0, int(str(args[i + 1])))
	if GameState.starting_resource_amount >= 0:
		print("TEST_STARTING_RESOURCES: %d of each" % GameState.starting_resource_amount)
	if GameState.selected_map == "":
		GameState.selected_map = MapConfig.map_size

	if "--map-editor" in args:
		_start_map_editor()
		return
	if "--server" in args:
		GameState.is_auto_test = auto_test
		_start_server()
	elif "--client" in args:
		for i in range(args.size()):
			var a = args[i]
			if a.begins_with("--name="):
				player_name = a.split("=")[1]
			elif a.begins_with("--color="):
				preferred_color = int(a.split("=")[1])
			elif a == "--color" and i + 1 < args.size():
				preferred_color = int(args[i + 1])
		if player_name == "":
			player_name = "Unknown Player"
		GameState.local_player_name = player_name
		GameState.is_auto_test = auto_test
		if auto_test or "--no-vsync" in args:
			# Perf markers must measure the game, not the monitor: with vsync on, a blanked
			# display makes every swap block for ~1 s on Mesa and the client reports 1 fps.
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_server_host = _get_server_host(args)
		_start_client()
	else:
		print("ERROR: Pass --server or --client")
		get_tree().quit()

func _start_server():
	is_server = true
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		print("ERROR: Failed to create server: ", err)
		get_tree().quit()
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("TEST_SERVER_START: Dedicated server started on port %d" % PORT)
	_load_lobby()

func _start_client():
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_client(_server_host, PORT)
	if err != OK:
		print("ERROR: Failed to connect to server: ", err)
		get_tree().quit()
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	print("Connecting to server as '%s' at %s:%d..." % [player_name, _server_host, PORT])

func _on_connected_to_server():
	var marker = "TEST_CLIENT_A_START" if player_name == "A" else "TEST_CLIENT_B_START"
	print("%s: Connected to server (peer_id=%d, name=%s)" % [marker, multiplayer.get_unique_id(), player_name])
	rpc_id(1, "register_player", player_name, preferred_color)
	_load_lobby()
	if auto_test:
		var mock = preload("res://MockPlayer.gd").new()
		mock.name = "MockPlayer"
		add_child(mock)

func _on_connection_failed():
	print("ERROR: Connection to server failed")
	get_tree().quit()

func _on_server_disconnected():
	print("TEST_CLIENT_DISCONNECT: Server disconnected, quitting")
	get_tree().quit()

var _peer_connect_count := 0

func _on_peer_connected(id: int):
	_peer_connect_count += 1
	if _peer_connect_count == 1:
		print("TEST_CLIENT_A_START: Peer connected (first client): %d" % id)
	else:
		print("TEST_CLIENT_B_START: Peer connected (client #%d): %d" % [_peer_connect_count, id])
	var lobby = get_node_or_null("UI/Lobby")
	if lobby and lobby.has_method("broadcast_selected_map"):
		lobby.broadcast_selected_map()
	if lobby and lobby.has_method("broadcast_defence_system"):
		lobby.broadcast_defence_system()

func _on_peer_disconnected(id: int):
	print("TEST_PEER_DISCONNECT: Peer disconnected: %d" % id)
	if is_server:
		GameState.players.erase(id)
		rpc("_sync_players_from_main", GameState.players)
		_return_to_lobby_if_empty()

func _return_to_lobby_if_empty() -> void:
	if not is_server:
		return
	if not multiplayer.get_peers().is_empty():
		return
	var in_match := get_node_or_null("Level/World") != null
	var in_game_over := get_node_or_null("UI/GameOver") != null
	if not in_match and not in_game_over:
		print("TEST_LOBBY_RESET: All clients disconnected (already in lobby)")
		return
	GameState.reset_match_state()
	GameState.players.clear()
	_peer_connect_count = 0
	_clear_scenes()
	_load_lobby()
	print("TEST_LOBBY_RESET: All clients disconnected, returned to lobby")

const LOBBY_RETURN_DELAY_SEC := 5.0

func return_to_lobby_after_match() -> void:
	if not is_server:
		return
	if GameState.is_auto_test:
		# Automated runs must not linger in the lobby: the clients render with vsync off and
		# would slow down the headless checks that verify_test_logs.sh runs afterwards.
		# Clients quit on their own when the server disconnects.
		print("TEST_AUTO_TEST_QUIT: auto-test match finished, server quitting")
		get_tree().quit()
		return
	GameState.reset_match_state()
	for pid in GameState.players:
		GameState.players[pid]["ready"] = false
	rpc("_client_return_to_lobby", GameState.players)

@rpc("authority", "call_local", "reliable")
func _client_return_to_lobby(players: Dictionary) -> void:
	GameState.players = players
	_clear_scenes()
	_load_lobby()
	print("TEST_LOBBY_RETURN: Returned to lobby after match")

func _get_first_available_color() -> int:
	var used := []
	for pid in GameState.players:
		var idx = GameState.players[pid].get("color_index", 0)
		if idx >= 0 and idx < GameState.PLAYER_COLORS.size() and idx not in used:
			used.append(idx)
	for i in range(GameState.PLAYER_COLORS.size()):
		if i not in used:
			return i
	return 0

func _is_color_available(color_index: int, except_peer_id: int = 0) -> bool:
	if color_index < 0 or color_index >= GameState.PLAYER_COLORS.size():
		return false
	for pid in GameState.players:
		if pid != except_peer_id and GameState.players[pid].get("color_index", 0) == color_index:
			return false
	return true

@rpc("any_peer", "reliable")
func register_player(p_name: String, requested_color: int = -1):
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if not GameState.players.has(sender_id) and GameState.players.size() >= MapConfig.max_players():
		print("Server: refused '%s' (id=%d) — map max_players=%d" % [p_name, sender_id, MapConfig.max_players()])
		multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		return
	var color_index = _get_first_available_color()
	if _is_color_available(requested_color, sender_id):
		color_index = requested_color
	GameState.players[sender_id] = {"name": p_name, "ready": false, "color_index": color_index}
	print("Server: Player '%s' registered (id=%d) color=%d" % [p_name, sender_id, color_index])
	rpc("_sync_players_from_main", GameState.players)

@rpc("any_peer", "reliable")
func set_my_color(color_index: int):
	if not multiplayer.is_server():
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id not in GameState.players:
		return
	if color_index < 0 or color_index >= GameState.PLAYER_COLORS.size():
		return
	for pid in GameState.players:
		if pid != sender_id and GameState.players[pid].get("color_index", 0) == color_index:
			return
	GameState.players[sender_id]["color_index"] = color_index
	rpc("_sync_players_from_main", GameState.players)

@rpc("authority", "reliable")
func _sync_players_from_main(players: Dictionary):
	GameState.players = players
	var lobby = get_node_or_null("UI/Lobby")
	if lobby and lobby.has_method("_update_ui"):
		lobby._update_ui()

func _clear_scenes():
	for child in $Level.get_children():
		child.queue_free()
	for child in $UI.get_children():
		child.queue_free()

func _start_map_editor() -> void:
	var editor = load("res://MapEditor.tscn").instantiate()
	$UI.add_child(editor)
	print("TEST_MAP_EDITOR_START: Map editor ready")

func _load_lobby():
	var vol := get_node_or_null("AudioUI/VolumePanel")
	if vol:
		vol.visible = true
	var lobby = load("res://Lobby.tscn").instantiate()
	$UI.add_child(lobby)

func load_world():
	_clear_scenes()
	var vol := get_node_or_null("AudioUI/VolumePanel")
	if vol:
		vol.visible = false
	var world = load("res://World.tscn").instantiate()
	$Level.add_child(world)

func load_game_over(winner_name: String):
	_clear_scenes()
	var go = load("res://GameOver.tscn").instantiate()
	go.winner_name = winner_name
	$UI.add_child(go)
