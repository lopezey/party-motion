extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Hot Slime test timed out"); quit(1))


func shake(game, id: String, seconds: float, level := 1.0) -> void:
	for i in range(int(round(seconds * 60.0))):
		game.apply_motion_packet({"playerId": id, "tilt": [0.0, 0.0], "shake": level, "rotation": [0.0, 0.0, 0.0]})
		game._physics_process(1.0 / 60.0)


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(3):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#ff6b5c"})
	assert(change_scene_to_file("res://party motion/scenes/hot_slime.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	assert(game.round_seconds == 45.0)
	await Shot.take(self, "hot-intro")
	game.prepare_round()
	game._physics_process(3.1)
	assert(game.phase == game.Phase.PLAYING)
	assert(game.holder in ["0", "1", "2"])
	# Pin the bomb on player 0 with a long fuse.
	game.holder = "0"
	game.cooldown = 0.0
	game.fuse_left = 100.0
	game.fuse_total = 100.0
	assert(game.status_word("0") == "YOU HAVE IT! SHAKE!")
	# A gentle shake doesn't pass; a hard one held for 0.25 s does.
	shake(game, "0", 0.5, 0.5)
	assert(game.holder == "0")
	shake(game, "0", 0.3)
	assert(game.holder != "0" and game.last_passer == "0")
	assert(game.controller_state("0")["cue"].begins_with("pass:"))
	assert(game.controller_state(game.holder)["cue"].begins_with("hot:"))
	# The receiver can't pass straight away, then passes on but never straight back.
	var receiver: String = game.holder
	shake(game, receiver, 0.3)
	assert(game.holder == receiver)
	shake(game, receiver, 0.6)
	assert(game.holder != receiver and game.holder != "0")
	await Shot.take(self, "hot-playing")
	# The fuse pops on the holder: OUT, then a new bomb lands on someone still in.
	var victim: String = game.holder
	game.fuse_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(game.participants[victim]["out"])
	assert(game.status_word(victim) == "OUT")
	assert(game.holder.is_empty())
	game._physics_process(1.1)
	assert(not game.holder.is_empty() and game.holder != victim)
	# Pause holds the clock.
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
	# Second pop leaves one survivor: the round ends and they get the bonus.
	var second: String = game.holder
	game.fuse_left = 0.0
	game._physics_process(1.0 / 60.0)
	assert(game.phase == game.Phase.RESULTS)
	var survivor := ""
	for id in game.participants:
		if not game.participants[id]["out"]:
			survivor = id
	assert(not survivor.is_empty() and survivor != victim and survivor != second)
	var player: Dictionary = game.participants[survivor]
	assert(player["score"] == floori(player["alive_time"] + 0.00001) + 10)
	assert(game.get_node("Arena/Results/Heading").text == "LAST SLIME STANDING!")
	print("hot_flow: PASS")
	quit(0)
