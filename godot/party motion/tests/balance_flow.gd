extends SceneTree


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Slime Balance test timed out"); quit(1))


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(8):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#8cf28a"})
	assert(change_scene_to_file("res://party motion/scenes/slime_balance.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	game.prepare_round()
	assert(game.balance_rows.size() == 8)
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	# No packets means no scoring, even with the target near neutral.
	game._physics_process(0.1)
	assert(game.participants["0"]["score"] == 0)
	# Every participant uses the same target. Identical input must yield ties.
	for i in range(30):
		game.apply_motion("0", [game.target_center, 1.0])
		game.apply_motion("1", [game.target_center, -1.0])
		game._physics_process(1.0 / 60.0)
	assert(game.participants["0"]["score"] > 0)
	assert(game.participants["0"]["score"] == game.participants["1"]["score"])
	if DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://").path_join("../work/balance-eight-playing.png")) == OK)
	var target: Vector2 = game.participants["0"]["target_tilt"]
	game.apply_motion("0", [NAN])
	game.apply_motion("0", [INF])
	game.apply_motion("0", ["bad"])
	game.apply_motion("missing", [0.0])
	assert(game.participants["0"]["target_tilt"] == target)
	game.apply_motion("0", [100.0])
	assert(game.participants["0"]["target_tilt"].x == 1.0)
	game._physics_process(0.4)
	var score: int = game.participants["0"]["score"]
	game._physics_process(0.1)
	assert(game.participants["0"]["score"] == score)
	assert(not game.participants["0"]["in_zone"])
	# A disconnect preserves scores and pauses the round if everyone is offline.
	for player in session.players.values():
		player["connected"] = false
	game.sync_roster(session.players)
	var paused: float = game.time_left
	game._physics_process(1.0)
	assert(game.time_left == paused)
	session.players["0"]["connected"] = true
	game.sync_roster(session.players)
	assert(game.participants["0"]["score"] == score)
	# Late joiners remain spectators, and the target speeds up/narrows with time.
	session.store_player({"id": "late", "name": "LATE"})
	game.sync_roster(session.players)
	assert(not game.participants.has("late"))
	assert(game.controller_state("late")["instructions"].contains("Watch"))
	game.time_left = 0.01
	game._physics_process(0.1)
	assert(game.phase == game.Phase.RESULTS)
	assert(game.target_half_width < game.starting_half_width)
	assert(absf(game.target_center) + game.target_half_width < 1.0)
	assert(game.participants["0"]["score"] == game.participants["1"]["score"])
	assert(game.get_node("Arena/Results/Heading").text == "SHARED BALANCE WIN!")
	print("PASS: eight balance rows, fresh-input scoring, x-only controls, equal-input fairness, invalid/stale input, pause, spectators and tied results.")
	quit()
