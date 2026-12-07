extends SceneTree


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Three-game party timed out"); quit(1))


func snapshot(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://").path_join("../work/" + filename + ".png")
	assert(root.get_texture().get_image().save_png(output) == OK)


func verify() -> void:
	assert(change_scene_to_file("res://party motion/scenes/main.tscn") == OK)
	await scene_changed
	var session = root.get_node("PartySession")
	session.set_process(false)
	session.connected = true
	session.room_code = "ABCDEF"
	for id in ["a", "b"]:
		session.store_player({"id": id, "name": "MAYA" if id == "a" else "EDER", "color": "#b7ed72" if id == "a" else "#ee87b1"})
	session.picked = ["munch", "sprint", "balance"]
	var original_socket = session.socket
	session.start_party()
	await scene_changed
	var munch = current_scene
	munch.set_physics_process(false)
	assert(session.round_index == 0)
	munch.handle_command("start_round", session.players)
	munch._physics_process(3.1)
	munch.participants["a"]["score"] = 5
	munch.participants["b"]["score"] = 2
	munch.finish_round()
	assert(session.party_scores["a"]["crowns"] == 1)
	assert(session.controller_state("a")["hostCommand"] == "next_round")
	munch.finish_round()
	assert(session.party_scores["a"]["crowns"] == 1) # Duplicate results cannot award again.
	session.handle_message({"type": "party_command", "command": "next_round"})
	session.handle_message({"type": "party_command", "command": "next_round"})
	await scene_changed
	var race = current_scene
	race.set_physics_process(false)
	assert(race.scene_file_path.ends_with("shake_sprint.tscn"))
	assert(session.round_index == 1 and session.socket == original_socket)
	assert(session.controller_state("a")["game"] == "shake_tutorial")
	await snapshot("shake-tutorial")
	session.handle_message({"type": "party_command", "command": "start_round"})
	assert(race.lanes.size() == 2)
	assert(race.snacks.get_child_count() == 0)
	race._physics_process(3.1)
	assert(session.controller_state("a")["game"] == "shake")
	# Malformed, unknown-player and tilt-only packets never advance the racer.
	race.apply_motion_packet({"playerId": "a", "shake": NAN})
	race.apply_motion_packet({"playerId": "a", "shake": "bad"})
	race.apply_motion_packet({"playerId": "unknown", "shake": 1.0})
	race.apply_motion_packet({"playerId": "a", "tilt": [1.0, 1.0]})
	race._physics_process(0.1)
	assert(race.participants["a"]["score"] == 0.0)
	# Valid shaking moves only the matching lane; stale input stops progress.
	session.handle_message({"type": "motion", "playerId": "b", "shake": 1.0})
	race._physics_process(0.1)
	assert(race.participants["b"]["score"] > 0.0 and race.participants["a"]["score"] == 0.0)
	race._physics_process(0.4)
	var stopped: float = race.participants["b"]["score"]
	race._physics_process(0.1)
	assert(race.participants["b"]["score"] == stopped)
	for i in range(60):
		session.handle_message({"type": "motion", "playerId": "b", "shake": 0.8})
		race._physics_process(1.0 / 60.0)
	await snapshot("shake-playing")
	var saved_score: float = race.participants["b"]["score"]
	session.handle_message({"type": "player_left", "playerId": "a"})
	session.handle_message({"type": "player_left", "playerId": "b"})
	var paused: float = race.time_left
	race._physics_process(1.0)
	assert(race.time_left == paused)
	session.handle_message({"type": "player_joined", "player": {"id": "a", "name": "MAYA", "color": "#b7ed72"}})
	session.handle_message({"type": "player_joined", "player": {"id": "b", "name": "EDER", "color": "#ee87b1"}})
	assert(race.participants["b"]["score"] == saved_score)
	# Let B win the race; each player now has one crown and three points.
	race.participants["b"]["score"] = race.finish_distance - 0.1
	session.handle_message({"type": "motion", "playerId": "b", "shake": 5.0})
	assert(race.participants["b"]["shake"] == 1.0)
	race._physics_process(0.1)
	assert(race.phase == race.Phase.RESULTS)
	assert(session.party_scores["b"]["crowns"] == 1)
	assert(session.controller_state("a")["hostCommand"] == "next_round")
	assert(session.controller_state("a")["hostButtonLabel"] == "NEXT: SLIME BALANCE")
	await snapshot("shake-results")
	session.handle_message({"type": "party_command", "command": "next_round"})
	await scene_changed
	var balance = current_scene
	balance.set_physics_process(false)
	assert(balance.scene_file_path.ends_with("slime_balance.tscn"))
	assert(session.round_index == 2 and session.socket == original_socket)
	assert(session.controller_state("a")["game"] == "balance_tutorial")
	assert(session.controller_state("a")["roundLabel"] == "ROUND 3 OF 3 / SLIME BALANCE")
	await snapshot("balance-tutorial")
	session.handle_message({"type": "party_command", "command": "start_round"})
	assert(balance.balance_rows.size() == 2 and balance.snacks.get_child_count() == 0)
	balance._physics_process(3.1)
	assert(session.controller_state("a")["game"] == "balance")
	# Track the common target for one second; a large forward tilt is ignored.
	for i in range(60):
		session.handle_message({"type": "motion", "playerId": "a", "tilt": [balance.target_center, 1.0]})
		session.handle_message({"type": "motion", "playerId": "b", "tilt": [-1.0, 0.0]})
		balance._physics_process(1.0 / 60.0)
	assert(balance.participants["a"]["score"] > balance.participants["b"]["score"])
	assert(balance.participants["a"]["tilt"].y == 0.0)
	await snapshot("balance-playing")
	balance.finish_round()
	assert(session.party_scores["a"]["crowns"] == 2)
	assert(session.controller_state("a")["hostCommand"] == "show_final")
	await snapshot("balance-results")
	session.handle_message({"type": "party_command", "command": "show_final"})
	assert(session.party_final)
	assert(balance.get_node("Arena/Results/Heading").text == "PARTY CHAMPION!")
	assert(balance.get_node("Arena/Results/Winner").text == "MAYA")
	assert(session.controller_state("a")["crowns"] == 2)
	assert(session.controller_state("a")["hostCommand"] == "play_again")
	await snapshot("party-final")
	session.handle_message({"type": "party_command", "command": "play_again"})
	await scene_changed
	assert(current_scene.scene_file_path.ends_with("motion_munch.tscn"))
	assert(session.round_index == 0 and not session.party_final)
	assert(session.party_scores["a"]["crowns"] == 0 and session.recorded_rounds.is_empty())
	print("PASS: three-game party, shake and balance routing, crowns, final champion, replay reset.")
	quit()
