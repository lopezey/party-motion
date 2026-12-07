extends SceneTree


func _initialize() -> void:
	call_deferred("verify")
	create_timer(20).timeout.connect(func(): push_error("Host flow test timed out"); quit(1))


func verify() -> void:
	var host = load("res://party motion/scenes/party_host.tscn").instantiate()
	root.add_child(host)
	var bubble: Label = host.get_node("Bubble")
	var vars := {"name": "Maximilianus", "game": "SLIME BALANCE"}
	# Every event has 2–5 lines that stay short even with long names filled in.
	for event in host.LINES:
		var lines: Array = host.LINES[event]
		assert(lines.size() >= 2 and lines.size() <= 5)
		for line in lines:
			assert(line.format(vars).length() < 60)

	assert(host.say("player_joined", {"name": "Maya"}).contains("Maya"))
	assert(host.say("lobby_idle") != host.say("lobby_idle"))
	assert(host.say("nope") == "")

	# Ready chatter is throttled so eight quick taps don't spam the room.
	host._process(3.0)
	assert(host.say("player_ready", {"name": "A"}) != "")
	assert(host.say("player_ready", {"name": "B"}) == "")
	host._process(3.0)
	assert(host.say("player_ready", {"name": "C"}) != "")

	# The typewriter finishes, then hush hides the bubble.
	var line: String = host.say("all_ready")
	assert(bubble.visible and bubble.visible_characters == 0)
	host._process(10.0)
	assert(bubble.visible_characters == -1 or bubble.visible_characters >= line.length())
	host.hush()
	assert(not bubble.visible)
	print("host_flow: PASS")
	quit(0)
