extends Node

const SAVE_PATH := "user://playground_save.json"

const GAME_META := {
	"fruit_slice": {
		"title": "Fruit Slice",
		"subtitle": "Wave fast to slice fruit & dodge bombs!",
		"scene": "res://scenes/games/fruit_slice.tscn",
		"accent": Color(1.0, 0.42, 0.35),
		"badge": "HANDS",
	},
	"keepy_uppy": {
		"title": "Keepy Uppy",
		"subtitle": "Don't let the balloons touch the floor!",
		"scene": "res://scenes/games/keepy_uppy.tscn",
		"accent": Color(0.25, 0.82, 1.0),
		"badge": "FULL BODY",
	},
	"star_catcher": {
		"title": "Star Catcher",
		"subtitle": "Grab golden stars & dodge red meteors!",
		"scene": "res://scenes/games/star_catcher.tscn",
		"accent": Color(1.0, 0.82, 0.22),
		"badge": "HANDS + HEAD",
	},
	"floor_is_lava": {
		"title": "Floor Is Lava",
		"subtitle": "Hop to safe rocks & jump over rising lava!",
		"scene": "res://scenes/games/floor_is_lava.tscn",
		"accent": Color(1.0, 0.36, 0.14),
		"badge": "JUMP + MOVE",
	},
	"pup_rescue": {
		"title": "Pup Rescue Patrol",
		"subtitle": "Spray fires, catch kittens & smash boulders!",
		"scene": "res://scenes/games/pup_rescue.tscn",
		"accent": Color(0.24, 0.62, 1.0),
		"badge": "RESCUE MISSIONS",
	},
	"freeze_dance": {
		"title": "Red Light, Green Light",
		"subtitle": "Dance fast on Green—freeze like a statue on Red!",
		"scene": "res://scenes/games/freeze_dance.tscn",
		"accent": Color(0.32, 0.94, 0.56),
		"badge": "FREEZE DANCE",
	},
	"critter_pop": {
		"title": "Critter Pop",
		"subtitle": "Bonk pop-up critters & dodge spiky hedgehogs!",
		"scene": "res://scenes/games/critter_pop.tscn",
		"accent": Color(0.95, 0.62, 0.30),
		"badge": "TODDLER FRIENDLY",
	},
	"jungle_dash": {
		"title": "Jungle Dash",
		"subtitle": "Run in place, jump logs & duck low vines!",
		"scene": "res://scenes/games/jungle_dash.tscn",
		"accent": Color(0.38, 0.92, 0.44),
		"badge": "RUN + JUMP + DUCK",
	},
}

const TROPHY_META := {
	"fruit_master": {"title": "Fruit Ninja", "desc": "Score 100+ in Fruit Slice"},
	"balloon_hero": {"title": "Balloon Hero", "desc": "15+ bounces in Keepy Uppy"},
	"star_explorer": {"title": "Star Explorer", "desc": "Score 120+ in Star Catcher"},
	"lava_jumper": {"title": "Lava Jumper", "desc": "Survive Wave 4 in Floor Is Lava"},
	"chief_pup": {"title": "Chief Rescue Pup", "desc": "Score 150+ in Pup Rescue"},
	"freeze_master": {"title": "Statue Star", "desc": "Score 150+ in Red Light Green Light"},
	"critter_champ": {"title": "Critter Champ", "desc": "Score 100+ in Critter Pop"},
	"jungle_runner": {"title": "Jungle Dasher", "desc": "Score 150+ in Jungle Dash"},
	"teamwork": {"title": "Teamwork!", "desc": "Play a game in 2-Player mode"},
}

const KID_COLORS := [
	{"name": "Sky", "color": Color(0.28, 0.88, 1.0)},
	{"name": "Bubblegum", "color": Color(0.96, 0.45, 0.85)},
	{"name": "Lime", "color": Color(0.42, 0.95, 0.48)},
	{"name": "Gold", "color": Color(1.0, 0.84, 0.22)},
	{"name": "Purple", "color": Color(0.72, 0.46, 1.0)},
	{"name": "Coral", "color": Color(1.0, 0.45, 0.36)},
]

const AR_HATS := ["none", "crown", "pup_ears", "ninja", "helmet"]
const CAMERA_FILTERS := ["normal", "neon", "comic"]

var player_count: int = 1
var udp_port: int = 4242
var video_port: int = 4243
var show_camera_feed: bool = true
var show_skeleton: bool = true
var player_color_idx: Array[int] = [0, 1]
var player_hat_idx: Array[int] = [2, 1] # Default: P1 Pup Ears, P2 Crown!
var camera_filter: String = "normal"
var total_stars: int = 0
var games_played: int = 0
var high_scores: Dictionary = {
	"fruit_slice": 0,
	"keepy_uppy": 0,
	"star_catcher": 0,
	"floor_is_lava": 0,
	"pup_rescue": 0,
	"freeze_dance": 0,
	"critter_pop": 0,
	"jungle_dash": 0,
}
var trophies: Dictionary = {}

var last_game_id: String = ""
var last_score: int = 0
var last_best_streak: int = 0
var last_is_new_best: bool = false


func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	load_save()


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var scores: Variant = parsed.get("high_scores", {})
	if typeof(scores) == TYPE_DICTIONARY:
		for key in high_scores.keys():
			if scores.has(key):
				high_scores[key] = int(scores[key])
	player_count = clampi(int(parsed.get("player_count", 1)), 1, 2)
	show_camera_feed = bool(parsed.get("show_camera_feed", true))
	show_skeleton = bool(parsed.get("show_skeleton", true))
	camera_filter = str(parsed.get("camera_filter", "normal"))
	total_stars = int(parsed.get("total_stars", 0))
	games_played = int(parsed.get("games_played", 0))
	var pcols: Variant = parsed.get("player_color_idx", [0, 1])
	if typeof(pcols) == TYPE_ARRAY and pcols.size() >= 2:
		player_color_idx = [clampi(int(pcols[0]), 0, KID_COLORS.size() - 1), clampi(int(pcols[1]), 0, KID_COLORS.size() - 1)]
	var phats: Variant = parsed.get("player_hat_idx", [2, 1])
	if typeof(phats) == TYPE_ARRAY and phats.size() >= 2:
		player_hat_idx = [clampi(int(phats[0]), 0, AR_HATS.size() - 1), clampi(int(phats[1]), 0, AR_HATS.size() - 1)]
	var saved_trophies: Variant = parsed.get("trophies", {})
	if typeof(saved_trophies) == TYPE_DICTIONARY:
		trophies = saved_trophies.duplicate()


func save_data() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	var payload := {
		"player_count": player_count,
		"show_camera_feed": show_camera_feed,
		"show_skeleton": show_skeleton,
		"camera_filter": camera_filter,
		"player_color_idx": player_color_idx,
		"player_hat_idx": player_hat_idx,
		"total_stars": total_stars,
		"games_played": games_played,
		"high_scores": high_scores,
		"trophies": trophies,
	}
	file.store_string(JSON.stringify(payload, "\t"))


func get_player_color(pid: int) -> Color:
	var idx: int = player_color_idx[clampi(pid, 0, 1)]
	return KID_COLORS[idx % KID_COLORS.size()]["color"]


func get_player_hat(pid: int) -> String:
	var idx: int = player_hat_idx[clampi(pid, 0, 1)]
	return AR_HATS[idx % AR_HATS.size()]


func unlock_trophy(trophy_id: String) -> void:
	if TROPHY_META.has(trophy_id) and not bool(trophies.get(trophy_id, false)):
		trophies[trophy_id] = true
		save_data()


func get_trophy_count() -> int:
	var count := 0
	for k in TROPHY_META.keys():
		if bool(trophies.get(k, false)):
			count += 1
	return count


func record_score(game_id: String, score: int, best_streak: int = 0) -> bool:
	last_game_id = game_id
	last_score = score
	last_best_streak = best_streak
	games_played += 1
	total_stars += maxi(1, score / 10)
	var prev_best: int = int(high_scores.get(game_id, 0))
	last_is_new_best = score > prev_best
	if last_is_new_best:
		high_scores[game_id] = score
	if player_count >= 2:
		unlock_trophy("teamwork")
	if game_id == "fruit_slice" and score >= 100:
		unlock_trophy("fruit_master")
	elif game_id == "keepy_uppy" and score >= 15:
		unlock_trophy("balloon_hero")
	elif game_id == "star_catcher" and score >= 120:
		unlock_trophy("star_explorer")
	elif game_id == "floor_is_lava" and best_streak >= 4:
		unlock_trophy("lava_jumper")
	elif game_id == "pup_rescue" and score >= 150:
		unlock_trophy("chief_pup")
	elif game_id == "freeze_dance" and score >= 150:
		unlock_trophy("freeze_master")
	elif game_id == "critter_pop" and score >= 100:
		unlock_trophy("critter_champ")
	elif game_id == "jungle_dash" and score >= 150:
		unlock_trophy("jungle_runner")
	save_data()
	return last_is_new_best


func get_high_score(game_id: String) -> int:
	return int(high_scores.get(game_id, 0))


func get_lan_ips() -> PackedStringArray:
	var result := PackedStringArray()
	for addr in IP.get_local_addresses():
		if ":" in addr:
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		result.append(addr)
	return result


func go_to_hub() -> void:
	get_tree().change_scene_to_file("res://scenes/hub.tscn")


func launch_game(game_id: String) -> void:
	if not GAME_META.has(game_id):
		return
	get_tree().change_scene_to_file(GAME_META[game_id]["scene"])
