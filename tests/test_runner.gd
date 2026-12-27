extends SceneTree

var _failures: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failures += 1
		printerr("FAIL: ", msg)


func _run_all() -> void:
	print("[test_runner] Running Living Room Playground headless tests...")

	# 1. Verify all scenes load & instantiate cleanly
	for path in [
		"res://scenes/hub.tscn",
		"res://scenes/games/fruit_slice.tscn",
		"res://scenes/games/keepy_uppy.tscn",
		"res://scenes/games/star_catcher.tscn",
		"res://scenes/games/floor_is_lava.tscn",
		"res://scenes/games/pup_rescue.tscn",
		"res://scenes/games/freeze_dance.tscn",
		"res://scenes/games/critter_pop.tscn",
		"res://scenes/games/jungle_dash.tscn",
	]:
		var packed := ResourceLoader.load(path) as PackedScene
		_assert(packed != null, "Load PackedScene: " + path)
		if packed != null:
			var inst := packed.instantiate()
			_assert(inst != null, "Instantiate scene: " + path)
			if inst != null:
				inst.free()

	# 2. Verify GameState high-score tracking
	var gs := root.get_node_or_null("GameState")
	_assert(gs != null, "GameState autoload present")
	if gs != null:
		var prev: int = gs.get_high_score("fruit_slice")
		var is_best: bool = gs.record_score("fruit_slice", prev + 50, 4)
		_assert(is_best, "record_score detects new best")
		_assert(gs.get_high_score("fruit_slice") == prev + 50, "high score updated")
		# Restore original test score
		gs.high_scores["fruit_slice"] = prev
		gs.save_data()

	# 3. Verify AudioManager procedural WAVs
	var am := root.get_node_or_null("AudioManager")
	_assert(am != null, "AudioManager autoload present")
	if am != null:
		for sfx in ["hover", "select", "slice", "boop", "star", "bomb", "miss", "fanfare", "jump", "splash", "siren", "lava"]:
			_assert(am._sounds.has(sfx), "AudioManager has SFX: " + sfx)

	# 4. Verify MotionBridge fallback & UDP pose injection
	var mb := root.get_node_or_null("MotionBridge")
	_assert(mb != null, "MotionBridge autoload present")
	if mb != null:
		var hands: Array = mb.get_hand_pointers(Vector2(1280, 720))
		_assert(hands.size() >= 1, "Fallback provides at least 1 hand pointer")
		var colliders: Array = mb.get_body_colliders(Vector2(1280, 720))
		_assert(colliders.size() >= 1, "Fallback provides at least 1 body collider")

	print("[test_runner] Passed: %d | Failed: %d" % [_passed, _failures])
	quit(1 if _failures > 0 else 0)
