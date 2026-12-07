extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Beat Shake test timed out"); quit(1))


func flick(game, id: String) -> void:
	game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": 0.0, "rotation": [0.0, 0.0, 0.0]})
	game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": 1.0, "rotation": [0.0, 0.0, 0.0]})


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(2):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#ffd84d"})
	assert(change_scene_to_file("res://party motion/scenes/beat_shake.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	await Shot.take(self, "beat-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	assert(game.notes.size() > 10)
	assert(is_equal_approx(game.notes[1] - game.notes[0], 1.2))
	# Shake as note 0 lands (plus the lag allowance): PERFECT, 3 points.
	game.clock = game.notes[0] + 0.10
	flick(game, "0")
	assert(game.participants["0"]["score"] == 3)
	assert(game.status_word("0") == "PERFECT!")
	assert(game.controller_state("0")["cue"].begins_with("perfect:"))
	# Holding the shake high doesn't re-trigger; it has to dip first.
	game.apply_motion_packet({"playerId": "0", "shake": 1.0})
	assert(game.participants["0"]["score"] == 3)
	# 0.2 s late on note 1: GOOD, 1 point.
	game.clock = game.notes[1] + 0.10 + 0.2
	flick(game, "0")
	assert(game.participants["0"]["score"] == 4)
	assert(game.status_word("0") == "GOOD")
	# A stray shake between notes is a MISS and scores nothing.
	game.clock = (game.notes[1] + game.notes[2]) * 0.5 + 0.10
	flick(game, "0")
	assert(game.participants["0"]["score"] == 4)
	assert(game.status_word("0") == "MISS")
	# Each note scores once.
	game.clock = game.notes[1] + 0.10
	flick(game, "0")
	assert(game.participants["0"]["score"] == 4)
	# Player 1 never shakes: passed notes become misses, score stays 0.
	game.clock = game.notes[2] + 1.0
	game._physics_process(1.0 / 60.0)
	assert(game.participants["1"]["judged"].get(0, "") == "MISS")
	assert(game.participants["1"]["score"] == 0)
	await Shot.take(self, "beat-playing")
	for player in session.players.values():
		player["connected"] = false
	game.sync_roster(session.players)
	var paused: float = game.time_left
	game._physics_process(1.0)
	assert(game.time_left == paused)
	for player in session.players.values():
		player["connected"] = true
	game.sync_roster(session.players)
	session.store_player({"id": "late", "name": "LATE"})
	game.sync_roster(session.players)
	assert(game.controller_state("late")["instructions"].contains("Watch"))
	game.time_left = 0.01
	game._physics_process(0.1)
	assert(game.phase == game.Phase.RESULTS)
	assert(game.score_label(game.participants["0"]) == "4 pts · 1 perfect")
	print("beat_flow: PASS")
	quit(0)
