extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Slime Slalom test timed out"); quit(1))


func ride_to(game, item: Dictionary, xs: Dictionary) -> void:
	# Hold each player's tilt until the item reaches the rider line.
	for i in range(240):
		for id in xs:
			game.apply_motion(id, [xs[id], 0.0])
		game._physics_process(1.0 / 60.0)
		if game.travelled >= item["distance"]:
			return


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(2):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#7fe3d0"})
	assert(change_scene_to_file("res://party motion/scenes/slime_slalom.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	await Shot.take(self, "slalom-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	# One shared course; gates narrow and swing wider (Fitts's law).
	var gates: Array = game.course.filter(func(item): return item["kind"] == "gate")
	assert(game.course[0]["kind"] == "gate")
	assert(gates[-1]["half"] < gates[0]["half"])
	assert(absf(gates[-1]["center"]) > absf(gates[0]["center"]))
	# The slope speeds up over the round, and each lane scrolls in its own clipped window.
	assert(game.lane_windows.size() == 2 and game.lane_windows[0].clip_contents)
	game._physics_process(1.0 / 60.0)
	var early: float = game.scroll_speed
	# Player 0 rides through the first gate; player 1 steers far away.
	var first: Dictionary = game.course[0]
	ride_to(game, first, {"0": first["center"], "1": -1.0 if first["center"] > 0.0 else 1.0})
	assert(game.participants["0"]["score"] == 1)
	assert(game.participants["1"]["score"] == 0)
	assert(game.status_word("0") == "GATE!")
	assert(game.status_word("1") == "MISSED")
	assert(game.controller_state("0")["cue"].begins_with("gate:"))
	await Shot.take(self, "slalom-playing")
	game._physics_process(1.0 / 60.0)
	assert(game.scroll_speed > early)
	# Rocks crash you and lock steering for a second.
	ride_to(game, game.course[1], {"0": game.course[1]["center"]})
	var rock: Dictionary = game.course[2]
	assert(rock["kind"] == "rock")
	ride_to(game, rock, {"0": rock["center"]})
	assert(game.status_word("0") == "CRASH!")
	var locked: float = game.participants["0"]["x"]
	for i in range(20):
		game.apply_motion("0", [-locked, 0.0])
		game._physics_process(1.0 / 60.0)
	assert(game.participants["0"]["x"] == locked)
	# Pause, spectators, timer.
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
	print("slalom_flow: PASS")
	quit(0)
