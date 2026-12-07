extends SceneTree

const Shot := preload("res://party motion/tests/shot.gd")


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Picker test timed out"); quit(1))


func verify() -> void:
	var session = root.get_node("PartySession")
	session.set_process(false)
	# A fresh room starts with four different games picked.
	assert(session.picked.size() == 4)
	var unique := {}
	for id in session.picked:
		unique[id] = true
		assert(not session.game_info(id).is_empty())
	assert(unique.size() == 4)
	assert(session.CATALOG.size() == 10)
	for game in session.CATALOG:
		assert(ResourceLoader.exists(game["scene"]))
	# Toggling adds to the end, removes, and never empties the party.
	session.picked = ["freeze"]
	assert(session.toggle_pick("hot"))
	assert(session.picked == ["freeze", "hot"])
	assert(session.toggle_pick("freeze"))
	assert(session.picked == ["hot"])
	assert(not session.toggle_pick("hot"))
	assert(session.picked == ["hot"])
	assert(not session.toggle_pick("nope"))
	session.shuffle_picks()
	assert(session.picked.size() == 4)
	# The lobby shows the picker and tonight's list.
	assert(change_scene_to_file("res://party motion/scenes/main.tscn") == OK)
	await scene_changed
	var lobby = current_scene
	session.picked = ["toss", "beat"]
	session.changed.emit()
	assert(lobby.get_node("Lineup").visible)
	assert(lobby.get_node("GamesButton").text == "PICK GAMES (2)")
	session.picked = ["hot", "beat", "crank", "sprint"]
	session.changed.emit()
	await Shot.take(self, "lobby-lineup")
	lobby._on_games_button()
	assert(lobby.get_node("GamePicker").visible)
	assert(lobby.get_node("GamePicker").tiles.size() == 10)
	assert(not lobby.get_node("Lineup").visible and not lobby.get_node("GamesButton").visible)
	await Shot.take(self, "game-picker")
	# A party plays the picks frozen at start, in order.
	session.connected = true
	session.room_code = "ABCDEF"
	session.store_player({"id": "a", "name": "MAYA", "color": "#b7ed72"})
	session.picked = ["freeze", "hot"]
	session.start_party()
	await scene_changed
	assert(current_scene.scene_file_path.ends_with("freeze_dance.tscn"))
	session.picked = ["munch"]
	assert(session.party_length() == 2)
	assert(session.controller_state("a")["roundLabel"] == "ROUND 1 OF 2 / FREEZE DANCE")
	print("picker_flow: PASS")
	quit(0)
