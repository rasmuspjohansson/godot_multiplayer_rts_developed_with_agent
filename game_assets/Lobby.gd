extends Control

@onready var player_list: VBoxContainer = $VBoxContainer/PlayerList
@onready var ready_button: Button = $VBoxContainer/ReadyButton
@onready var status_label: Label = $VBoxContainer/StatusLabel
@onready var name_edit: LineEdit = $VBoxContainer/NameEdit
@onready var color_box_container: HBoxContainer = $VBoxContainer/ColorBoxContainer

const COLOR_BOX_BORDER := 3

var local_ready := false
var color_boxes: Array = []
var _map_option: OptionButton
var _updating_map_ui := false
var _defence_group: ButtonGroup
var _defence_ridge: CheckBox
var _defence_dig: CheckBox
var _updating_defence_ui := false

func _ready():
	if name_edit:
		name_edit.text = GameState.local_player_name if GameState.local_player_name else "Unknown Player"
	_build_map_picker()
	_build_defence_picker()
	_build_color_boxes()
	ready_button.pressed.connect(_on_ready_pressed)
	_update_ui()

	if multiplayer.is_server():
		if GameState.selected_map == "":
			GameState.selected_map = MapConfig.map_size
		print("Lobby: Server waiting for players...")
		broadcast_selected_map()
		broadcast_defence_system()
	else:
		rpc_id(1, "request_selected_map")
		rpc_id(1, "request_defence_system")

func _on_ready_pressed():
	if name_edit:
		GameState.local_player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() else "Unknown Player"
	local_ready = !local_ready
	ready_button.text = "Not Ready" if local_ready else "Ready"
	var my_id = multiplayer.get_unique_id()
	var pname = GameState.local_player_name

	if multiplayer.is_server():
		_receive_ready.call(local_ready, pname)
	else:
		rpc_id(1, "_receive_ready", local_ready, pname)
		var marker = "TEST_A_READY" if GameState.local_player_name == "A" else "TEST_B_READY"
		if local_ready:
			print("%s: %s pressed ready" % [marker, GameState.local_player_name])

@rpc("any_peer", "reliable")
func _receive_ready(is_ready: bool, pname: String = ""):
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if sender_id in GameState.players:
		if pname != "":
			GameState.players[sender_id]["name"] = pname
		GameState.players[sender_id]["ready"] = is_ready
		var name_str = GameState.players[sender_id]["name"]
		var marker = "TEST_A_READY" if name_str == "A" else "TEST_B_READY"
		print("%s: Server received ready=%s from '%s' (id=%d)" % [marker, is_ready, name_str, sender_id])
		rpc("_sync_players", GameState.players)
		_check_all_ready()

@rpc("authority", "reliable")
func _sync_players(players: Dictionary):
	GameState.players = players
	_update_ui()

func _build_color_boxes():
	for child in color_box_container.get_children():
		child.queue_free()
	color_boxes.clear()
	for i in range(GameState.PLAYER_COLORS.size()):
		var box := Panel.new()
		box.custom_minimum_size = Vector2(32, 32)
		var style := StyleBoxFlat.new()
		style.bg_color = GameState.PLAYER_COLORS[i]
		style.set_border_width_all(COLOR_BOX_BORDER)
		style.border_color = Color.TRANSPARENT
		box.add_theme_stylebox_override("panel", style)
		box.set_meta("color_index", i)
		box.gui_input.connect(_on_color_box_gui_input.bind(i))
		color_box_container.add_child(box)
		color_boxes.append(box)

func _on_color_box_gui_input(event: InputEvent, index: int):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_color_box_clicked(index)

func _on_color_box_clicked(index: int):
	if multiplayer.is_server():
		return
	get_tree().root.get_node("Main").rpc_id(1, "set_my_color", index)

func _update_ui():
	for child in player_list.get_children():
		child.queue_free()

	var my_id = multiplayer.get_unique_id()
	var my_color_index = GameState.players.get(my_id, {}).get("color_index", 0)
	for i in range(color_boxes.size()):
		var box = color_boxes[i]
		if not is_instance_valid(box):
			continue
		var taken_by_other = false
		for pid in GameState.players:
			if pid != my_id and GameState.players[pid].get("color_index", 0) == i:
				taken_by_other = true
				break
		var style: StyleBoxFlat = box.get_theme_stylebox("panel")
		var base: Color = GameState.PLAYER_COLORS[i]
		style.bg_color = base.darkened(0.6) if taken_by_other else base
		style.border_color = Color.WHITE if i == my_color_index and not multiplayer.is_server() else Color.TRANSPARENT

	for id in GameState.players:
		var info = GameState.players[id]
		var lbl = Label.new()
		var ready_str = "[READY]" if info.get("ready", false) else "[NOT READY]"
		lbl.text = "%s %s" % [info.get("name", "???"), ready_str]
		player_list.add_child(lbl)

	if multiplayer.is_server():
		status_label.text = "Server - %d player(s) connected" % GameState.players.size()
	else:
		status_label.text = "Waiting for all players to ready up..."

func _check_all_ready():
	if GameState.players.size() < 2:
		return
	for id in GameState.players:
		if not GameState.players[id].get("ready", false):
			return
	print("TEST_GAME_START: All players ready, starting match!")
	rpc("_start_match")
	_start_match()

func _build_map_picker() -> void:
	var box: VBoxContainer = $VBoxContainer
	var map_label := Label.new()
	map_label.text = "Map:"
	var ready_idx := ready_button.get_index()
	box.add_child(map_label)
	box.move_child(map_label, ready_idx)
	_map_option = OptionButton.new()
	_map_option.item_selected.connect(_on_map_item_selected)
	box.add_child(_map_option)
	box.move_child(_map_option, ready_idx + 1)
	_refill_map_option()

func _refill_map_option() -> void:
	if _map_option == null:
		return
	_updating_map_ui = true
	_map_option.clear()
	var names := MapConfig.list_maps()
	var current := GameState.selected_map if GameState.selected_map != "" else MapConfig.map_size
	var sel := 0
	for i in range(names.size()):
		_map_option.add_item(names[i])
		if names[i] == current:
			sel = i
	if names.size() > 0:
		_map_option.select(sel)
	_updating_map_ui = false

func _on_map_item_selected(idx: int) -> void:
	if _updating_map_ui or _map_option == null:
		return
	var name_str := _map_option.get_item_text(idx)
	if multiplayer.is_server():
		_apply_selected_map(name_str)
	else:
		rpc_id(1, "set_selected_map", name_str)

@rpc("any_peer", "reliable")
func request_selected_map() -> void:
	if not multiplayer.is_server():
		return
	var sid := multiplayer.get_remote_sender_id()
	rpc_id(sid, "_sync_selected_map", GameState.selected_map)

@rpc("any_peer", "reliable")
func set_selected_map(name_str: String) -> void:
	if not multiplayer.is_server():
		return
	_apply_selected_map(name_str)

func _apply_selected_map(name_str: String) -> void:
	var names := MapConfig.list_maps()
	var allowed := false
	for n in names:
		if n == name_str:
			allowed = true
			break
	if not allowed:
		return
	GameState.selected_map = name_str
	MapConfig.reload(name_str)
	for pid in GameState.players:
		GameState.players[pid]["ready"] = false
	print("TEST_MAP_SELECTED: %s" % name_str)
	broadcast_selected_map()
	rpc("_sync_players", GameState.players)
	_update_ui()

func broadcast_selected_map() -> void:
	if not multiplayer.is_server():
		return
	rpc("_sync_selected_map", GameState.selected_map)

@rpc("authority", "call_local", "reliable")
func _sync_selected_map(name_str: String) -> void:
	GameState.selected_map = name_str
	local_ready = false
	if ready_button:
		ready_button.text = "Ready"
	_refill_map_option()

func _build_defence_picker() -> void:
	var box: VBoxContainer = $VBoxContainer
	var at := _map_option.get_index() + 1
	var label := Label.new()
	label.text = "Defence:"
	box.add_child(label)
	box.move_child(label, at)
	_defence_group = ButtonGroup.new()
	_defence_ridge = _make_defence_radio("Palisade on ridge", GameState.DEFENCE_RIDGE)
	box.add_child(_defence_ridge)
	box.move_child(_defence_ridge, at + 1)
	_defence_dig = _make_defence_radio("Palisade and digging", GameState.DEFENCE_DIG)
	box.add_child(_defence_dig)
	box.move_child(_defence_dig, at + 2)
	_sync_defence_buttons()

func _make_defence_radio(text: String, system: int) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_group = _defence_group
	box.toggled.connect(_on_defence_toggled.bind(system))
	return box

func _on_defence_toggled(on: bool, system: int) -> void:
	if _updating_defence_ui or not on:
		return
	if multiplayer.is_server():
		_apply_defence_system(system)
	else:
		rpc_id(1, "set_defence_system", system)

func _sync_defence_buttons() -> void:
	if _defence_ridge == null or _defence_dig == null:
		return
	_updating_defence_ui = true
	var digging := GameState.defence_system == GameState.DEFENCE_DIG
	_defence_dig.button_pressed = digging
	_defence_ridge.button_pressed = not digging
	_updating_defence_ui = false

@rpc("any_peer", "reliable")
func request_defence_system() -> void:
	if not multiplayer.is_server():
		return
	var sid := multiplayer.get_remote_sender_id()
	rpc_id(sid, "_sync_defence_system", GameState.defence_system)

@rpc("any_peer", "reliable")
func set_defence_system(system: int) -> void:
	if not multiplayer.is_server():
		return
	_apply_defence_system(system)

func _apply_defence_system(system: int) -> void:
	if system != GameState.DEFENCE_RIDGE and system != GameState.DEFENCE_DIG:
		return
	GameState.defence_system = system
	for pid in GameState.players:
		GameState.players[pid]["ready"] = false
	print("TEST_DEFENCE_SELECTED: %d" % system)
	broadcast_defence_system()
	rpc("_sync_players", GameState.players)
	_update_ui()

func broadcast_defence_system() -> void:
	if not multiplayer.is_server():
		return
	rpc("_sync_defence_system", GameState.defence_system)

@rpc("authority", "call_local", "reliable")
func _sync_defence_system(system: int) -> void:
	if system != GameState.DEFENCE_RIDGE and system != GameState.DEFENCE_DIG:
		return
	GameState.defence_system = system
	local_ready = false
	if ready_button:
		ready_button.text = "Ready"
	_sync_defence_buttons()

@rpc("authority", "reliable")
func _start_match():
	print("TEST_GAME_START: Match starting, loading World scene")
	var map_name := GameState.selected_map if GameState.selected_map != "" else MapConfig.map_size
	MapConfig.reload(map_name)
	var main = get_tree().root.get_node("Main")
	main.load_world()
