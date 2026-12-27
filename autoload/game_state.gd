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
}

var player_count: int = 1
var udp_port: int = 4242
var high_scores: Dictionary = {
	"fruit_slice": 0,
	"keepy_uppy": 0,
	"star_catcher": 0,
}

var last_game_id: String = ""
var last_score: int = 0
var last_best_streak: int = 0
var last_is_new_best: bool = false


func _ready() -> void:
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


func save_data() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	var payload := {
		"player_count": player_count,
		"high_scores": high_scores,
	}
	file.store_string(JSON.stringify(payload, "\t"))


func record_score(game_id: String, score: int, best_streak: int = 0) -> bool:
	last_game_id = game_id
	last_score = score
	last_best_streak = best_streak
	var prev_best: int = int(high_scores.get(game_id, 0))
	last_is_new_best = score > prev_best
	if last_is_new_best:
		high_scores[game_id] = score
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
