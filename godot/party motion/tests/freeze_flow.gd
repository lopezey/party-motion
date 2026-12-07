extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Freeze Dance test timed out"); quit(1))


func packet(game, id: String, shake: float, spin := 0.0) -> void:
	game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": shake, "rotation": [spin, 0.0, 0.0]})


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(3):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#9fd8ff"})
	assert(change_scene_to_file("res://party motion/scenes/freeze_dance.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	assert(game.controller_state("0")["game"] == "freeze_tutorial")
	assert(game.controller_state("0")["family"] == "freeze")
	await Shot.take(self, "freeze-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	game.beat_left = 100.0
	# Shared base: garbage packets are ignored, values are clamped.
	game.apply_motion_packet({"playerId": "0", "shake": NAN, "rotation": ["x", 0, 0]})
	game.apply_motion_packet({"playerId": "0", "shake": 9.0, "rotation": [9999.0, 0, 0]})
	assert(game.participants["0"]["shake"] == 1.0)
	assert(game.participants["0"]["spin"].x == 720.0)
	game.apply_motion_packet({"playerId": "ghost", "shake": 1.0})
	# Dancing scores; a player who never moves scores nothing.
	for i in range(60):
		packet(game, "0", 1.0)
		packet(game, "2", 0.0)
		game._physics_process(1.0 / 60.0)
	assert(game.participants["0"]["score"] >= 8)
	assert(game.participants["1"]["score"] == 0)
	assert(game.status_word("0") == "DANCE!")
	assert(game.status_word("1") == "WAITING FOR MOTION")
	# FREEZE: moving inside the reaction grace is forgiven.
	game.beat_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(game.beat == game.Beat.FREEZE)
	assert(game.controller_state("0")["cue"].begins_with("freeze:"))
	game.beat_left = 100.0
	packet(game, "0", 1.0)
	game._physics_process(0.1)
	assert(not game.participants["0"]["slipped"])
	var before: int = game.participants["0"]["score"]
	# Moving after the grace slips: -5 points, once per freeze.
	game._physics_process(0.3)
	for i in range(10):
		packet(game, "0", 1.0)
		packet(game, "2", 0.0)
		game._physics_process(1.0 / 60.0)
	assert(game.participants["0"]["slipped"])
	assert(game.participants["0"]["score"] == before - 5)
	assert(not game.participants["2"]["slipped"])
	assert(game.status_word("0") == "SLIPPED!")
	assert(game.status_word("2") == "FROZEN")
	assert(game.controller_state("0")["cue"].begins_with("slip:"))
	await Shot.take(self, "freeze-playing")
	# Back to dancing clears the slip.
	game.beat_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(game.beat == game.Beat.DANCE and not game.participants["0"]["slipped"])
	# Everyone offline pauses the clock; late joiners watch.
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
	assert(game.get_node("Arena/Results/Heading").text == "SMOOTHEST MOVES!")
	print("freeze_flow: PASS")
	quit(0)
