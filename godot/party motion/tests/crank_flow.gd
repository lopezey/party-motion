extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Balloon Crank test timed out"); quit(1))


func twist(game, rates: Dictionary, seconds: float) -> void:
	for i in range(int(round(seconds * 60.0))):
		for id in rates:
			game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": 0.0, "rotation": [rates[id], 0.0, 0.0]})
		game._physics_process(1.0 / 60.0)


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(3):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#ff8fc8"})
	assert(change_scene_to_file("res://party motion/scenes/balloon_crank.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	await Shot.take(self, "crank-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	for id in ["0", "1", "2"]:
		var p: Dictionary = game.participants[id]
		assert(p["pop_at"] >= 60.0 and p["pop_at"] <= 100.0)
		p["pop_at"] = 80.0
		p["strain_at"] = 65.0
	# One turn per second = 20 size per second. Player 0 stops at ~50; player 1 keeps going.
	twist(game, {"0": 360.0, "1": 360.0}, 2.5)
	assert(game.status_word("0") == "PUMPING")
	var banked_size: float = game.participants["0"]["size"]
	assert(banked_size > 45.0 and banked_size < 55.0)
	twist(game, {"0": 0.0, "1": 360.0}, 1.5)
	assert(game.participants["0"]["size"] == banked_size)
	assert(game.status_word("1") == "STRETCHING…")
	twist(game, {"0": 0.0, "1": 360.0}, 1.0)
	assert(game.participants["1"]["popped"])
	assert(game.status_word("1") == "POPPED!")
	assert(game.controller_state("1")["cue"].begins_with("pop:"))
	# Player 2 never twists: nothing grows.
	assert(game.participants["2"]["size"] == 0.0)
	await Shot.take(self, "crank-playing")
	# The bell banks intact balloons only.
	game.stage_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(not game.pumping)
	assert(game.participants["0"]["score"] == floori(banked_size))
	assert(game.participants["1"]["score"] == 0)
	assert(game.status_word("0").begins_with("BANKED"))
	# Pause, spectators.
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
	# Two more balloons, then the round ends on its own.
	for balloon in range(2):
		game.stage_left = 0.0
		game._physics_process(1.0 / 60.0)
		assert(game.pumping and game.balloon_index == balloon + 1)
		game.participants["0"]["pop_at"] = 200.0
		twist(game, {"0": 360.0}, 1.0)
		game.stage_left = 0.0
		game._physics_process(1.0 / 60.0)
	game.stage_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(game.phase == game.Phase.RESULTS)
	assert(game.participants["0"]["banked"].size() == 3)
	var total := 0
	for value in game.participants["0"]["banked"]:
		total += value
	assert(game.participants["0"]["score"] == total)
	print("crank_flow: PASS")
	quit(0)
