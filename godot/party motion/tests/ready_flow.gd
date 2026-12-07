extends SceneTree


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Ready flow test timed out"); quit(1))


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	for i in range(3):
		session.store_player({"id": str(i), "name": "PLAYER %d" % i, "color": "#8cf28a"})
	# The lobby host greets the room on arrival.
	assert(change_scene_to_file("res://party motion/scenes/main.tscn") == OK)
	await scene_changed
	assert(current_scene.get_node("PartyHost").get_node("Bubble").visible)
	assert(change_scene_to_file("res://party motion/scenes/motion_munch.tscn") == OK)
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	var row = game.get_node("Arena/Tutorial/ReadyRow")
	var count_label: Label = game.get_node("Arena/Tutorial/ReadyCount")
	assert(row.entry_count() == 3)
	assert(count_label.text == "0 of 3 ready")
	var host = game.get_node("PartyHost")
	assert(host.visible and host.get_node("Bubble").visible)
	var join_host: String = session.server_base.trim_prefix("https://").trim_prefix("http://")
	assert(game.get_node("RoomCaption").text == join_host)

	assert(game.phase == game.Phase.TUTORIAL and game.ready_count() == 0)
	# Repeated taps from a flaky connection count once.
	game.handle_action("0", "ready")
	game.handle_action("0", "ready")
	assert(game.ready_count() == 1)
	assert(game.controller_state("0")["ready"] == true)
	assert(game.controller_state("1")["ready"] == false)
	assert(game.controller_state("0")["hostButtonLabel"] == "START ANYWAY (1/3 READY)")
	game.handle_action("1", "ready")
	assert(count_label.text == "2 of 3 ready")
	assert(row.is_marked_ready("1") and not row.is_marked_ready("2"))
	game.handle_action("2", "ready")
	assert(game.ready_beat > 0.0)
	assert(game.controller_state("0")["hostButtonLabel"] == "START ROUND")
	# Un-readying cancels the beat.
	game.handle_action("2", "unready")
	assert(game.ready_beat < 0.0)
	# A player who leaves doesn't block everyone else.
	session.players["2"]["connected"] = false
	game.sync_roster(session.players)
	assert(game.everyone_ready() and game.ready_beat > 0.0)
	assert(row.entry_count() == 2)
	game.tick_ready_beat(1.3)
	assert(game.phase == game.Phase.COUNTDOWN and game.ready_beat < 0.0)
	assert(not host.visible)
	assert(game.get_node("RoomCaption").text == "ROOM CODE")
	game.finish_round()
	assert(host.visible and host.get_node("Bubble").text != "")
	# Ready changes outside the intro are ignored.
	game.handle_action("1", "unready")
	assert(game.participants["1"]["ready"] == true)
	assert(game.phase == game.Phase.RESULTS)

	# A fresh round starts with nobody ready, and spectators can't ready.
	game.begin(session.players)
	assert(game.ready_count() == 0)
	game.handle_action("zzz", "ready")
	assert(game.ready_count() == 0)
	# The leader starting during the beat starts exactly once.
	game.handle_action("0", "ready")
	game.handle_action("1", "ready")
	assert(game.ready_beat > 0.0)
	game.handle_command("start_round", session.players)
	assert(game.phase == game.Phase.COUNTDOWN and game.ready_beat < 0.0)
	game.tick_ready_beat(2.0)
	assert(game.phase == game.Phase.COUNTDOWN)

	# Nobody connected: no auto-start, the leader can still end the round.
	for id in session.players:
		session.players[id]["connected"] = false
	game.begin(session.players)
	assert(not game.everyone_ready())
	assert(game.controller_state("")["hostCommand"] == "show_final")
	# Spectators can't ready; participants can.
	for id in session.players:
		session.players[id]["connected"] = true
	game.begin(session.players)
	assert(game.controller_state("0")["canReady"] == true)
	assert(game.controller_state("zzz")["canReady"] == false)

	# Every game auto-starts through its real physics loop, not just Munch.
	for scene in ["motion_munch", "shake_sprint", "slime_balance"]:
		assert(change_scene_to_file("res://party motion/scenes/%s.tscn" % scene) == OK)
		await scene_changed
		var g = current_scene
		g.set_physics_process(false)
		for id in session.players:
			g.handle_action(id, "ready")
		for i in range(20):
			g._physics_process(0.1)
		assert(g.phase != g.Phase.TUTORIAL)
	print("ready_flow: PASS")
	quit(0)
