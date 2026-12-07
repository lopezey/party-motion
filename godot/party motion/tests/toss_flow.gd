extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Slime Toss test timed out"); quit(1))


## Forward/back tilt that puts the aim marker exactly on `x`.
func tilt_for(game, x: float) -> float:
	var near: float = game.pad().x + 170.0
	var far: float = game.arena.size.x - 70.0
	return (x - near) / (far - near) * 2.0 - 1.0


## One motion packet with a given shake, holding the aim tilt.
func packet(game, id: String, shake: float, tilt_y: float) -> void:
	game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": shake, "rotation": [0.0, 0.0, 0.0]})
	game.participants[id]["target_tilt"] = Vector2(0.0, tilt_y)


func run(game, seconds: float, aims := {}) -> void:
	for i in range(int(round(seconds * 60.0))):
		for id in aims:
			packet(game, id, 0.0, aims[id])
		game._physics_process(1.0 / 60.0)


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(2):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#8cf28a"})
	assert(change_scene_to_file("res://party motion/scenes/slime_toss.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	await Shot.take(self, "toss-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	var on_target := tilt_for(game, game.target_x())
	# Level phone lands short; the marker and status say which way to tilt.
	run(game, 0.5, {"0": 0.0})
	assert(game.aim_x(game.participants["0"]) < game.target_x())
	assert(game.status_word("0") == "AIM FARTHER")
	run(game, 0.6, {"0": on_target})
	assert(absf(game.aim_x(game.participants["0"]) - game.target_x()) < 2.0)
	assert(game.status_word("0") == "ON TARGET!")
	run(game, 0.1, {"0": on_target, "1": 0.0})
	await Shot.take(self, "toss-playing")
	# A normal flick lands right on the marker. The aim locks when the flick
	# starts, so tipping the phone during the flick doesn't move the landing.
	packet(game, "0", 0.0, on_target)
	packet(game, "0", 0.7, on_target)
	assert(game.status_word("0") == "FLICK!")
	run(game, 0.35, {"0": 1.0})
	assert(game.participants["0"]["state"] == "flying")
	assert(game.controller_state("0")["cue"].begins_with("throw:"))
	run(game, 1.1)
	assert(game.participants["0"]["state"] == "landed")
	assert(game.participants["0"]["score"] == 10)
	assert(game.status_word("0") == "BULLSEYE!")
	assert(game.participants["0"]["ghost"].size() > 1)
	# Player 1 never flicks: NO THROW when the aim window closes.
	run(game, game.stage_left + 0.02)
	assert(game.participants["1"]["state"] == "none")
	assert(game.participants["1"]["throws"] == [0])
	assert(game.stage_name == "result")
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
	# Next throw keeps the ghost. A soft flick on target still scores (it only
	# nudges the landing); aiming way short scores nothing.
	run(game, game.stage_left + 0.02)
	assert(game.throw_index == 1 and game.participants["0"]["state"] == "aim")
	assert(game.participants["0"]["ghost"].size() > 1)
	run(game, 0.6, {"0": -1.0})
	packet(game, "0", 0.0, -1.0)
	packet(game, "0", 0.45, -1.0)
	run(game, 1.5, {"0": -1.0})
	assert(game.participants["0"]["throws"] == [10, 0])
	while game.throw_index < 2:
		run(game, 0.1)
	assert(game.stage_name == "aim")
	run(game, 0.6, {"0": on_target})
	packet(game, "0", 0.0, on_target)
	packet(game, "0", 0.45, on_target)
	run(game, 1.5, {"0": on_target})
	assert(game.participants["0"]["throws"] == [10, 0, 10])
	run(game, game.aim_seconds + game.result_seconds + 0.2)
	assert(game.phase == game.Phase.RESULTS)
	assert(game.participants["0"]["score"] == 20)
	print("toss_flow: PASS")
	quit(0)
