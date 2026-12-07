extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Peekaboo test timed out"); quit(1))


func step(game, seconds: float, ids: Array) -> void:
	var steps := int(round(seconds * 60.0))
	for i in range(steps):
		for id in ids:
			game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": 0.0, "rotation": [0.0, 0.0, 0.0]})
		game._physics_process(1.0 / 60.0)


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(3):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#b29aee"})
	assert(change_scene_to_file("res://party motion/scenes/peekaboo.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	# Ready-up still works alongside the face actions.
	game.handle_action("0", "ready")
	assert(game.participants["0"]["ready"])
	await Shot.take(self, "peekaboo-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	game.set_monster(game.Monster.SLEEP)
	game.monster_left = 100.0
	# Screen up while it sleeps collects; face down collects nothing.
	game.handle_action("1", "face_down")
	step(game, 1.0, ["0", "1"])
	assert(game.participants["0"]["score"] >= 9)
	assert(game.participants["1"]["score"] == 0)
	assert(game.status_word("1") == "HIDDEN")
	# Player 2 never sends anything: no points (old phones can't hide, but also don't idle-farm).
	assert(game.participants["2"]["score"] == 0)
	# The monster always stirs before it looks.
	game.monster_left = 0.0
	step(game, 1.0 / 60.0, ["0", "1"])
	assert(game.monster == game.Monster.STIR)
	assert(game.status_word("0") == "HIDE NOW!")
	assert(game.controller_state("0")["cue"].begins_with("stir:"))
	game.monster_left = 0.0
	var before: int = game.participants["0"]["score"]
	step(game, 1.0 / 60.0, ["0", "1"])
	assert(game.monster == game.Monster.AWAKE)
	game.monster_left = 100.0
	# Face up while it looks: caught once, -5, no scoring while stunned.
	assert(game.status_word("0") == "CAUGHT!")
	assert(game.participants["0"]["score"] == before - 5)
	assert(game.controller_state("0")["cue"].begins_with("caught:"))
	assert(game.status_word("1") == "HIDDEN")
	assert(game.participants["1"]["score"] == 0)
	step(game, 1.0, ["0", "1"])
	assert(game.participants["0"]["score"] == before - 5)
	await Shot.take(self, "peekaboo-playing")
	# Back to sleep: the stun wears off and collecting resumes.
	game.set_monster(game.Monster.SLEEP)
	game.monster_left = 100.0
	step(game, 1.0, ["0"])
	assert(game.participants["0"]["score"] > before - 5)
	game.handle_action("1", "face_up")
	assert(not game.participants["1"]["face_down"])
	game.handle_action("ghost", "face_down")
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
	print("peekaboo_flow: PASS")
	quit(0)
