extends Node

const PLAYER_COLORS: Array = [
	Color.RED,
	Color.BLUE,
	Color.GREEN,
	Color.ORANGE,
	Color.PURPLE
]

const RESOURCE_KEYS: Array[String] = [
	"villagers", "horses", "spears", "bows", "armour", "sword", "long_spear", "shield", "stones",
]
const STARTING_RESOURCES := {
	"horses": 10,
	"spears": 10,
	"bows": 10,
	"villagers": 10,
	"armour": 10,
	"sword": 10,
	"long_spear": 10,
	"shield": 10,
	"stones": 10.0,
}

var players := {}
var local_player_name := ""
var is_auto_test := false

var resources := {}
var capture_points := {}
var last_combat_time: float = -999.0
## Lobby-selected map name (`S`, `XL`, custom editor maps). CLI `--map=` is the default.
var selected_map := ""
## Lobby defence tool. 1 raises a ridge under the palisade. 2 is the default:
## palisades sit on the current ground, and a dig tool moves earth between two polygons.
const DEFENCE_RIDGE := 1
const DEFENCE_DIG := 2
var defence_system := DEFENCE_DIG
## CLI `--stress-units=N`: soldiers per player to spawn (0 = use map defaults).
var stress_units_per_player: int = 0
## Auto-test match cap (seconds). Default 120; overridden by CLI `--match-timeout=N`.
var match_timeout_seconds: float = 120.0
## CLI `--dragons`: spawn map dragons even during auto-test (default off for stable CI).
var spawn_map_dragons: bool = false
## CLI `--resources=N`: starting count of every resource. Negative keeps STARTING_RESOURCES.
var starting_resource_amount: int = -1

func default_resources() -> Dictionary:
	if starting_resource_amount < 0:
		return STARTING_RESOURCES.duplicate()
	var out := {}
	for key in RESOURCE_KEYS:
		out[key] = starting_resource_amount
	return out

func reset_match_state():
	resources.clear()
	capture_points.clear()
	last_combat_time = -999.0
	for pid in players.keys():
		resources[pid] = default_resources()