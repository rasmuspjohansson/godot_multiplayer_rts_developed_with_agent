extends CanvasLayer

signal resource_hovered(key: String, screen_pos: Vector2)
signal resource_unhovered(key: String)
signal resource_clicked(key: String, screen_pos: Vector2)

const _InfoTooltip := preload("res://InfoTooltip.gd")

var label_left: Label = null
var _player_label: Label = null
var _resource_counts: Dictionary = {}
var _resource_items: Dictionary = {}
var _last_resources: Dictionary = {}
var _menu_button: Button = null
var _settings_panel: PanelContainer = null
var _settings_vbox: VBoxContainer = null

func _ready() -> void:
	layer = 55
	var bg = ColorRect.new()
	bg.name = "TopBarBG"
	bg.offset_left = 0
	bg.offset_top = 0
	bg.offset_right = 1280
	bg.offset_bottom = 35
	bg.color = Color(0.0, 0.0, 0.0, 0.6)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.show_behind_parent = true
	add_child(bg)

	label_left = Label.new()
	label_left.name = "TopBarLabelLeft"
	label_left.offset_left = 10
	label_left.offset_top = 5
	label_left.offset_right = 240
	label_left.offset_bottom = 30
	label_left.add_theme_font_size_override("font_size", 16)
	label_left.add_theme_color_override("font_color", Color.WHITE)
	add_child(label_left)

	var right_box := HBoxContainer.new()
	right_box.name = "TopBarRight"
	right_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_box.offset_left = -320.0
	right_box.offset_top = 4.0
	right_box.offset_right = -10.0
	right_box.offset_bottom = 32.0
	right_box.add_theme_constant_override("separation", 12)
	right_box.alignment = BoxContainer.ALIGNMENT_END
	add_child(right_box)

	_player_label = Label.new()
	_player_label.name = "TopBarLabelRight"
	_player_label.add_theme_font_size_override("font_size", 18)
	_player_label.add_theme_color_override("font_color", Color.WHITE)
	right_box.add_child(_player_label)

	_menu_button = Button.new()
	_menu_button.name = "MenuButton"
	_menu_button.text = "Menu"
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.pressed.connect(_on_menu_pressed)
	right_box.add_child(_menu_button)

	_settings_panel = PanelContainer.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.visible = false
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_settings_panel.offset_left = -320.0
	_settings_panel.offset_top = 38.0
	_settings_panel.offset_right = -10.0
	_settings_panel.offset_bottom = 420.0
	add_child(_settings_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	_settings_panel.add_child(margin)

	_settings_vbox = VBoxContainer.new()
	_settings_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(_settings_vbox)

	var res_box := HBoxContainer.new()
	res_box.name = "ResourceRow"
	res_box.offset_left = 250
	res_box.offset_top = 4
	res_box.offset_right = 980
	res_box.offset_bottom = 32
	res_box.add_theme_constant_override("separation", 10)
	res_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(res_box)
	for key in GameState.RESOURCE_KEYS:
		var item := HBoxContainer.new()
		item.name = "Resource_" + key
		item.add_theme_constant_override("separation", 4)
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var info := _InfoTooltip.format_resource_info(key)
		item.tooltip_text = "%s: %s" % [info["title"], info["body"]]
		var res_key: String = key
		item.mouse_entered.connect(func():
			var rect := item.get_global_rect()
			resource_hovered.emit(res_key, Vector2(rect.position.x, rect.end.y))
		)
		item.mouse_exited.connect(func():
			resource_unhovered.emit(res_key)
		)
		item.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				var rect := item.get_global_rect()
				resource_clicked.emit(res_key, Vector2(rect.position.x, rect.end.y))
				item.accept_event()
		)
		res_box.add_child(item)
		_resource_items[key] = item
		var icon := TextureRect.new()
		icon.name = "Icon_" + key
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = _load_resource_icon(key)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(icon)
		var count := Label.new()
		count.name = "Count_" + key
		count.text = "0"
		count.add_theme_font_size_override("font_size", 16)
		count.add_theme_color_override("font_color", Color.WHITE)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(count)
		_resource_counts[key] = count

	label_left.move_to_front()
	right_box.move_to_front()
	res_box.move_to_front()

func settings_vbox() -> VBoxContainer:
	return _settings_vbox

func _on_menu_pressed() -> void:
	if _settings_panel != null:
		_settings_panel.visible = not _settings_panel.visible

func _load_resource_icon(key: String) -> Texture2D:
	var path := "res://images/resources/%s.png" % key
	var img := Image.new()
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	return null

func update_display(
	stables_count: int,
	blacksmith_count: int,
	village_count: int,
	archery_count: int,
	resources: Dictionary,
	player_name: String,
	player_color: Color = Color.WHITE,
) -> void:
	if label_left:
		label_left.text = "Stab:%d Blk:%d Vill:%d Arch:%d" % [stables_count, blacksmith_count, village_count, archery_count]
	_last_resources = resources.duplicate()
	for key in _resource_counts:
		var count: Label = _resource_counts[key]
		if key == "stones":
			count.text = "%.1f" % float(resources.get(key, 0))
		else:
			count.text = str(int(resources.get(key, 0)))
	if _player_label:
		_player_label.text = "Player: %s" % player_name
		_player_label.add_theme_color_override("font_color", player_color)
