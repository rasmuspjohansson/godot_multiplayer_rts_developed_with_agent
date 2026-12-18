extends CanvasLayer
## Shared hover/click info tooltip for TopBar resources, map capture points, and units.
## Purely client-side UI; ignores mouse events so it never blocks selection or orders.

const CURSOR_OFFSET := Vector2(16.0, 18.0)
const VIEWPORT_MARGIN := 8.0
const MAX_WIDTH := 310.0

const RESOURCE_INFO := {
	"villagers": {
		"title": "Villagers",
		"desc": "Recruits required to draft any new army. Produced by captured Villages.",
	},
	"horses": {
		"title": "Horses",
		"desc": "Mounts used to draft cavalry units (Knights, Lancers, Horse Archers, Mounted Spearmen). Produced by captured Stables.",
	},
	"spears": {
		"title": "Spears",
		"desc": "Polearms used to draft Spearmen and Mounted Spearmen, effective against cavalry. Produced by captured Blacksmiths.",
	},
	"bows": {
		"title": "Bows",
		"desc": "Ranged weapons used to draft Bowmen and Horse Archers. Produced by captured Archery Ranges.",
	},
	"armour": {
		"title": "Armour",
		"desc": "Heavy protection used to draft armoured units with higher defense (slightly slower movement).",
	},
	"sword": {
		"title": "Swords",
		"desc": "Melee blades used to draft Swordsmen and Knights.",
	},
	"long_spear": {
		"title": "Long Spears",
		"desc": "Pikes and lances used to draft Pikemen and Lancers with extended reach against cavalry.",
	},
	"shield": {
		"title": "Shields",
		"desc": "Defensive gear used to draft shielded units with extra defense (slightly slower movement).",
	},
	"stones": {
		"title": "Stones",
		"desc": "Building material used to construct defensive palisade walls.",
	},
}

const CAPTURE_POINT_INFO := {
	"Stables": {
		"title": "Stables",
		"produces": "Horses",
		"desc": "Produces Horses over time while held. Move units nearby to capture.",
	},
	"Blacksmith": {
		"title": "Blacksmith",
		"produces": "Spears",
		"desc": "Produces Spears over time while held. Move units nearby to capture.",
	},
	"Village": {
		"title": "Village",
		"produces": "Villagers",
		"desc": "Produces Villagers over time while held. Move units nearby to capture.",
	},
	"Archery": {
		"title": "Archery Range",
		"produces": "Bows",
		"desc": "Produces Bows over time while held. Move units nearby to capture.",
	},
}

var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _last_screen_pos := Vector2.ZERO

func _ready() -> void:
	layer = 70
	_panel = PanelContainer.new()
	_panel.name = "InfoTooltipPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.11, 0.93)
	sb.border_color = Color(0.95, 0.85, 0.35, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.name = "TooltipVBox"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.89, 0.48, 1.0))
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.name = "BodyLabel"
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(220.0, 0.0)
	_body_label.add_theme_font_size_override("font_size", 13)
	_body_label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97, 1.0))
	vbox.add_child(_body_label)

	add_child(_panel)

func show_tooltip(title: String, body: String, screen_pos: Vector2) -> void:
	if _panel == null:
		return
	_title_label.text = title
	_body_label.text = body
	_last_screen_pos = screen_pos
	_panel.visible = true
	_panel.reset_size()
	var panel_size := _panel.get_combined_minimum_size()
	panel_size.x = minf(maxf(panel_size.x, 220.0), MAX_WIDTH)
	_panel.size = panel_size
	_panel.position = clamp_to_viewport(screen_pos, panel_size, _viewport_size())

func hide_tooltip() -> void:
	if _panel != null:
		_panel.visible = false

func is_showing() -> bool:
	return _panel != null and _panel.visible

func current_title() -> String:
	return _title_label.text if _title_label != null else ""

func current_body() -> String:
	return _body_label.text if _body_label != null else ""

func panel_rect() -> Rect2:
	if _panel == null:
		return Rect2()
	return Rect2(_panel.position, _panel.size)

func _viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.x > 0.0 and sz.y > 0.0:
			return sz
	return Vector2(1280.0, 720.0)

static func clamp_to_viewport(screen_pos: Vector2, panel_size: Vector2, viewport_size: Vector2) -> Vector2:
	var pos := screen_pos + CURSOR_OFFSET
	if pos.x + panel_size.x + VIEWPORT_MARGIN > viewport_size.x:
		pos.x = screen_pos.x - panel_size.x - CURSOR_OFFSET.x
	if pos.y + panel_size.y + VIEWPORT_MARGIN > viewport_size.y:
		pos.y = screen_pos.y - panel_size.y - CURSOR_OFFSET.y
	var max_x := maxf(VIEWPORT_MARGIN, viewport_size.x - panel_size.x - VIEWPORT_MARGIN)
	var max_y := maxf(VIEWPORT_MARGIN, viewport_size.y - panel_size.y - VIEWPORT_MARGIN)
	pos.x = clampf(pos.x, VIEWPORT_MARGIN, max_x)
	pos.y = clampf(pos.y, VIEWPORT_MARGIN, max_y)
	return pos

static func format_resource_info(key: String, amount: Variant = null) -> Dictionary:
	var entry: Dictionary = RESOURCE_INFO.get(key, {})
	var title: String = str(entry.get("title", key.capitalize()))
	var desc: String = str(entry.get("desc", "Resource used for drafting armies or building defenses."))
	if amount != null:
		var amt_str := "%.1f" % float(amount) if key == "stones" else str(int(amount))
		title = "%s (%s)" % [title, amt_str]
	return {"title": title, "body": desc}

static func format_capture_point_info(cp_type: String, owner_name: String, is_local: bool, is_neutral: bool) -> Dictionary:
	var entry: Dictionary = CAPTURE_POINT_INFO.get(cp_type, {})
	var title: String = str(entry.get("title", cp_type))
	var desc: String = str(entry.get("desc", "Strategic capture point. Move units nearby to capture."))
	var status_line: String
	if is_neutral or owner_name.is_empty():
		status_line = "Status: Neutral (Uncaptured)"
	elif is_local:
		status_line = "Owner: %s (Yours)" % owner_name
	else:
		status_line = "Owner: %s (Enemy)" % owner_name
	return {
		"title": "%s — Capture Point" % title,
		"body": "%s\n%s" % [status_line, desc],
	}

static func readable_unit_name(unit_type_key: String) -> String:
	if unit_type_key == "bauer_horse_archer":
		return "Horse Archer"
	if unit_type_key == "dragon_2":
		return "Elder Dragon"
	var parts := unit_type_key.split("_", false)
	var out: PackedStringArray = []
	for p in parts:
		if p == "with" or p == "and":
			out.append(p)
		else:
			out.append(p.capitalize())
	return " ".join(out)

static func unit_role_summary(unit_type_key: String, is_ranged: bool, is_horse: bool) -> String:
	if unit_type_key.begins_with("dragon"):
		return "Heavy neutral monster with high health and wide area reach."
	var has_spear := unit_type_key.find("spear") >= 0 or unit_type_key.find("pike") >= 0 or unit_type_key.find("lance") >= 0
	var has_armour := unit_type_key.find("armour") >= 0 or unit_type_key.find("armored") >= 0
	var has_shield := unit_type_key.find("shield") >= 0
	var role := ""
	if is_ranged and is_horse:
		role = "Fast ranged cavalry that can fire while moving."
	elif is_ranged:
		role = "Ranged infantry that fires volleys from afar."
	elif is_horse and has_spear:
		role = "Fast shock cavalry with polearm reach."
	elif is_horse:
		role = "Fast cavalry strong on the charge against foot soldiers."
	elif has_spear:
		role = "Anti-cavalry infantry with extended polearm reach."
	else:
		role = "Close-quarters melee infantry."
	if has_armour and has_shield:
		role += " Heavily armoured & shielded."
	elif has_armour:
		role += " Armoured for extra defense."
	elif has_shield:
		role += " Shielded for extra defense."
	return role

static func format_unit_info(
	unit_type_key: String,
	hp_val: float,
	max_hp_val: float,
	atk_val: float,
	def_val: float,
	rng_val: float,
	spd_val: float,
	is_ranged: bool,
	is_horse: bool,
	owner_name: String,
	is_local: bool,
	is_neutral: bool,
	army_alive: int = 0,
	stance_name: String = ""
) -> Dictionary:
	var title := readable_unit_name(unit_type_key)
	var owner_line: String
	if is_neutral:
		owner_line = "Allegiance: Neutral"
	elif is_local:
		owner_line = "Owner: %s (Yours)" % owner_name
	else:
		owner_line = "Owner: %s (Enemy)" % owner_name
	var role := unit_role_summary(unit_type_key, is_ranged, is_horse)
	var stats := "HP: %d/%d | ATK: %d | DEF: %d | RNG: %d | SPD: %d" % [
		int(round(hp_val)),
		int(round(max_hp_val)),
		int(round(atk_val)),
		int(round(def_val)),
		int(round(rng_val)),
		int(round(spd_val)),
	]
	var lines: PackedStringArray = [owner_line, role, stats]
	if army_alive > 0 and not stance_name.is_empty():
		lines.append("Army: %d alive (%s)" % [army_alive, stance_name])
	elif army_alive > 0:
		lines.append("Army: %d alive" % army_alive)
	return {"title": title, "body": "\n".join(lines)}
