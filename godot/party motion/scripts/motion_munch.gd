# Runs a single tilt-controlled snack hunt and reports its state to the lobby.
extends Control

signal state_changed

enum Phase { TUTORIAL, COUNTDOWN, PLAYING, RESULTS }

@export_range(5, 120) var round_seconds := 30.0
@export var move_speed := 340.0
@export_range(1.0, 30.0) var input_response := 14.0
@export var acceleration := 1900.0
@export var braking := 2600.0
@export_range(0.0, 0.2) var input_deadzone := 0.035
@export var avatar_scene: PackedScene = preload("res://party motion/scenes/munch_avatar.tscn")
@export var snack_scene: PackedScene = preload("res://party motion/scenes/munch_snack.tscn")

var phase := Phase.TUTORIAL
var active := false
var participants: Dictionary = {}
var time_left := 0.0
var countdown := 3.0
var avatars: Dictionary = {}
var rng := RandomNumberGenerator.new()

@onready var arena: Control = $Arena
@onready var bodies: Node2D = $Arena/Players
@onready var snacks: Node2D = $Arena/Snacks
@onready var session: Node = get_node("/root/PartySession")


func _ready() -> void:
	rng.randomize()
	session.active_game = self
	session.transitioning = false
	session.changed.connect(refresh_controls)
	state_changed.connect(_on_state_changed)
	# F6 can preview this scene alone. Normal play uses the room's live roster.
	begin(session.round_roster())


## Lock in this round's roster; late joiners can play in the next round.
func begin(roster: Dictionary) -> void:
	clear_arena()
	participants.clear()
	for id in roster:
		if roster[id]["connected"]:
			participants[id] = {
				"name": roster[id]["name"], "color": roster[id]["color"],
				"connected": true, "score": 0, "tilt": Vector2.ZERO,
				"target_tilt": Vector2.ZERO, "age": 1.0
			}
	active = true
	visible = true
	phase = Phase.TUTORIAL
	time_left = round_seconds
	refresh_display()
	state_changed.emit()


## Reconcile reconnects without resetting scores or admitting mid-round players.
func sync_roster(roster: Dictionary) -> void:
	for id in participants:
		participants[id]["connected"] = roster.has(id) and roster[id]["connected"]
		if not participants[id]["connected"]:
			participants[id]["tilt"] = Vector2.ZERO
			participants[id]["target_tilt"] = Vector2.ZERO
		if avatars.has(id):
			avatars[id].visible = participants[id]["connected"]
	refresh_display()


func online_count() -> int:
	var count := 0
	for player in participants.values():
		count += int(player["connected"])
	return count


## Use the relay's existing commands so the current phone website works unchanged.
func handle_command(command: String, roster: Dictionary) -> void:
	if phase == Phase.RESULTS and session.party_running:
		if session.party_final and command == "play_again":
			session.restart_party()
		elif not session.party_final and command == ("next_round" if session.round_index == 0 else "show_final"):
			session.advance_party()
		return
	if command == "start_round" and phase == Phase.TUTORIAL and online_count() > 0:
		prepare_round()
	elif command == "play_again" and phase == Phase.RESULTS:
		begin(roster)
	elif command == "show_final" and phase != Phase.RESULTS and online_count() == 0:
		finish_round()


## Expand to full-screen play before placing players and starting the countdown.
func prepare_round() -> void:
	if phase != Phase.TUTORIAL:
		return
	clear_arena()
	phase = Phase.COUNTDOWN
	refresh_display()
	var index := 0
	var columns := mini(4, participants.size())
	var rows := ceili(float(participants.size()) / maxi(columns, 1))
	for id in participants:
		var avatar := avatar_scene.instantiate() as CharacterBody2D
		avatar.set_meta("player_id", id)
		bodies.add_child(avatar)
		avatar.position = Vector2(
			arena.size.x * (index % columns + 1) / (columns + 1),
			arena.size.y * (index / columns + 1) / (rows + 1)
		)
		avatar.get_node("Face").color = participants[id]["color"]
		avatar.get_node("Face").face_variant = index % 8
		avatar.get_node("Name").text = participants[id]["name"]
		avatar.visible = participants[id]["connected"]
		avatars[id] = avatar
		participants[id]["tilt"] = Vector2.ZERO
		participants[id]["target_tilt"] = Vector2.ZERO
		participants[id]["age"] = 1.0
		index += 1
	for snack_index in range(6):
		spawn_snack()
	countdown = 3.0
	phase = Phase.COUNTDOWN
	refresh_display()
	state_changed.emit()


## Accept fresh tilt only from this round's connected participants.
func apply_motion_packet(message: Dictionary) -> void:
	var axes = message.get("tilt", [])
	if axes is Array:
		apply_motion(str(message.get("playerId", "")), axes)


func apply_motion(id: String, axes: Array) -> void:
	if not participants.has(id) or not participants[id]["connected"] or axes.size() < 2:
		return
	if not (axes[0] is float or axes[0] is int) or not (axes[1] is float or axes[1] is int):
		return
	var tilt := Vector2(float(axes[0]), float(axes[1]))
	if not is_finite(tilt.x) or not is_finite(tilt.y):
		return
	var length := tilt.length()
	if length <= input_deadzone:
		tilt = Vector2.ZERO
	elif length > 0.0:
		var strength := pow(clampf((length - input_deadzone) / (1.0 - input_deadzone), 0.0, 1.0), 1.05)
		tilt = tilt / length * strength
	participants[id]["target_tilt"] = tilt.limit_length(1.0)
	participants[id]["age"] = 0.0


## Godot's physics step moves avatars and detects snack overlaps.
func _physics_process(delta: float) -> void:
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	for player in participants.values():
		player["age"] += delta
	# Pause the clock if the relay drops or all round participants disconnect.
	if online_count() == 0:
		$Timer.text = "PAUSED"
		$Arena/Countdown.text = "Waiting for players to reconnect"
		$Arena/Countdown.show()
		return
	if phase == Phase.COUNTDOWN:
		var previous_second := ceili(countdown)
		countdown = maxf(0.0, countdown - delta)
		$Arena/Countdown.text = str(ceili(countdown))
		if countdown <= 0.0:
			phase = Phase.PLAYING
			$Arena/Countdown.hide()
			state_changed.emit()
		elif ceili(countdown) != previous_second:
			state_changed.emit()
		return
	$Arena/Countdown.hide()
	time_left = maxf(0.0, time_left - delta)
	$Timer.text = "%02d SEC" % ceili(time_left)
	if time_left <= 0.0:
		finish_round()
		return
	for id in avatars:
		var player: Dictionary = participants[id]
		var avatar: CharacterBody2D = avatars[id]
		# Smooth packet-to-packet changes, but drop stale input quickly and brake
		# harder than we accelerate so releasing the tilt still feels immediate.
		var target: Vector2 = player["target_tilt"] if player["connected"] and player["age"] < 0.22 else Vector2.ZERO
		var follow := 1.0 - exp(-input_response * delta)
		player["tilt"] = (player["tilt"] as Vector2).lerp(target, follow)
		var desired_velocity: Vector2 = player["tilt"] * move_speed
		var changing_direction := avatar.velocity.dot(desired_velocity) < 0.0
		var slowing_down := desired_velocity.length_squared() < avatar.velocity.length_squared()
		var rate := braking if slowing_down or changing_direction else acceleration
		avatar.velocity = avatar.velocity.move_toward(desired_velocity, rate * delta)
		if target.is_zero_approx() and avatar.velocity.length() < 2.0:
			avatar.velocity = Vector2.ZERO
		avatar.move_and_slide()
		# Leave the compact top HUD clear while using the rest of the full screen.
		avatar.position = avatar.position.clamp(Vector2(30, 134), arena.size - Vector2(30, 30))


func spawn_snack() -> void:
	var snack := snack_scene.instantiate() as Area2D
	snacks.add_child(snack)
	# Prefer open space so fresh snacks do not appear inside a player or each other.
	for attempt in range(40):
		snack.position = Vector2(rng.randf_range(40, arena.size.x - 40), rng.randf_range(128, arena.size.y - 40))
		var clear := true
		for avatar in avatars.values():
			if avatar.position.distance_to(snack.position) < 65:
				clear = false
		for other in snacks.get_children():
			if other != snack and other.position.distance_to(snack.position) < 40:
				clear = false
		if clear:
			break
	snack.body_entered.connect(_on_snack_touched.bind(snack))


## Reserve each snack once; defer replacement until physics finishes its callback.
func _on_snack_touched(body: Node2D, snack: Area2D) -> void:
	var id: String = body.get_meta("player_id", "")
	if phase != Phase.PLAYING or snack.get_meta("consumed", false) or not participants.has(id):
		return
	if not participants[id]["connected"]:
		return
	snack.set_meta("consumed", true)
	snack.hide()
	collect_snack.call_deferred(id, snack)


func collect_snack(id: String, snack: Area2D) -> void:
	if is_instance_valid(snack):
		snack.queue_free()
	if phase != Phase.PLAYING:
		return
	participants[id]["score"] += 1
	spawn_snack()
	refresh_display()
	state_changed.emit()


## Rank everyone who entered the round, awarding shared wins for equal scores.
func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	phase = Phase.RESULTS
	session.record_round(participants)
	var ids := participants.keys()
	ids.sort_custom(func(a, b): return participants[a]["score"] > participants[b]["score"])
	var winners: Array[String] = []
	var best := int(participants[ids[0]]["score"]) if not ids.is_empty() else 0
	var lines := ""
	for id in ids:
		var player: Dictionary = participants[id]
		if player["score"] == best:
			winners.append(player["name"])
		lines += "%s    %d %s\n" % [player["name"], player["score"], "snack" if player["score"] == 1 else "snacks"]
	$Arena/Results/Heading.text = "SHARED WIN!" if winners.size() > 1 else "NICE MUNCHING!"
	$Arena/Results/Winner.text = ", ".join(winners) if winners.size() <= 3 else "%d players tied with %d snacks" % [winners.size(), best]
	$Arena/Results/ScoreScroll/Scores.text = lines
	refresh_display()
	state_changed.emit()


func show_party_results() -> void:
	$Tag.text = "PARTY RESULTS / TWO GAMES COMPLETE"
	$Title.text = "PARTY MOTION"
	var ids: Array = session.ranked_party_ids()
	var winners: Array[String] = []
	var lines := ""
	for id in ids:
		var player: Dictionary = session.party_scores[id]
		var best: Dictionary = session.party_scores[ids[0]]
		if player["crowns"] == best["crowns"] and player["points"] == best["points"]:
			winners.append(player["name"])
		lines += "%s    %d crowns    %d points\n" % [player["name"], player["crowns"], player["points"]]
	$Arena/Results/Heading.text = "PARTY CHAMPIONS!" if winners.size() > 1 else "PARTY CHAMPION!"
	$Arena/Results/Winner.text = ", ".join(winners) if not winners.is_empty() else "Party complete"
	$Arena/Results/ScoreScroll/Scores.text = lines + "\nMost crowns wins. Placement points break ties."
	refresh_controls()
	state_changed.emit()


func clear_arena() -> void:
	for container in [bodies, snacks]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	avatars.clear()


func refresh_display() -> void:
	# The instructions/results use a reading layout. Countdown and play use the
	# entire viewport, with only scores, time, and the room code overlaid.
	var playing := phase == Phase.COUNTDOWN or phase == Phase.PLAYING
	arena.offset_left = 0.0 if playing else 48.0
	arena.offset_top = 0.0 if playing else 188.0
	arena.offset_right = 0.0 if playing else -48.0
	arena.offset_bottom = 0.0 if playing else -66.0
	$Arena/Field.visible = playing
	$Tag.visible = not playing
	$Tag.text = "HOW TO PLAY" if phase == Phase.TUTORIAL else "ROUND RESULTS"
	if session.party_running:
		$Tag.text = "ROUND %d OF 2 / %s" % [session.round_index + 1, "HOW TO PLAY" if phase == Phase.TUTORIAL else "RESULTS"]
	if session.party_final:
		$Tag.text = "PARTY RESULTS / TWO GAMES COMPLETE"
		$Title.text = "PARTY MOTION"
	$Title.visible = not playing
	$Timer.visible = playing
	$Timer.offset_top = 28.0
	$Timer.offset_bottom = 76.0
	$Scoreboard.visible = playing
	$Scoreboard.offset_left = 32.0
	$Scoreboard.offset_top = 20.0
	$Scoreboard.offset_right = -480.0
	$Scoreboard.offset_bottom = 90.0
	$Scoreboard.add_theme_font_size_override("font_size", 14)
	$Arena/Tutorial/Instructions.text = "1. Hold your phone screen-up at a comfortable angle.\n2. Tap Calibrate on your phone and hold still until it says Ready.\n3. Tilt gently to steer. Return to neutral to stop.\nCollect lime snacks for 1 point each. Most points in %d seconds wins!\nThe party leader starts when everyone is ready." % int(round_seconds)
	$Arena/Tutorial.visible = phase == Phase.TUTORIAL
	$Arena/Countdown.visible = phase == Phase.COUNTDOWN
	$Arena/Results.visible = phase == Phase.RESULTS
	bodies.visible = phase == Phase.COUNTDOWN or phase == Phase.PLAYING
	snacks.visible = bodies.visible
	$Timer.text = "%02d SEC" % ceili(time_left)
	var scores: Array[String] = []
	for player in participants.values():
		scores.append("%s: %d" % [player["name"], player["score"]])
	$Scoreboard.text = "   /   ".join(scores)
	refresh_controls()


func _on_state_changed() -> void:
	session.changed.emit()
	session.sync_controllers()


## Keep the room code visible; show compact host controls only when needed.
func refresh_controls() -> void:
	var state := controller_state("")
	var button: Button = $HostControls/PrimaryButton
	button.text = state["hostButtonLabel"] if session.connected else "RECONNECT"
	button.disabled = session.busy or (session.connected and not state["hostButtonEnabled"])
	$RoomCode.text = session.room_code if not session.room_code.is_empty() else "------"
	$HostControls/BackToLobby.visible = phase == Phase.TUTORIAL or phase == Phase.RESULTS
	button.visible = not session.connected or not state["hostCommand"].is_empty()
	$HostControls.visible = button.visible or $HostControls/BackToLobby.visible
	$Hint.visible = phase == Phase.TUTORIAL or phase == Phase.RESULTS
	$Hint.offset_right = -440.0 if $HostControls.visible else -48.0
	$Hint.text = state["instructions"] if session.connected else session.status


func _on_primary_button() -> void:
	session.primary_action()


func _on_back_to_lobby() -> void:
	if phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		session.return_to_lobby()


func _exit_tree() -> void:
	if session.active_game == self:
		session.active_game = null


## Describe the current step for both the host button and each phone.
func controller_state(id: String) -> Dictionary:
	var spectator := not id.is_empty() and not participants.has(id)
	var command := ""
	var button := "ROUND IN PROGRESS"
	var instruction := "Tilt to steer. Munch the lime snacks. Most snacks wins!"
	var phone_title := "Motion Munch"
	var phone_mode := "tilt"
	if phase == Phase.TUTORIAL:
		phone_mode = "tutorial"
		command = "start_round"
		button = "START ROUND"
		instruction = "Calibrate at a comfortable angle. Tilt gently to move; return to neutral to stop. The leader starts when everyone is ready."
	elif phase == Phase.COUNTDOWN:
		phone_mode = "countdown"
		phone_title = "Starting in %d" % maxi(1, ceili(countdown))
		instruction = "Hold at your calibrated angle. Watch the shared screen — get ready to tilt!"
	elif phase == Phase.RESULTS:
		phone_mode = "results"
		phone_title = "You collected %d snacks" % participants[id]["score"] if participants.has(id) else "Round complete"
		command = "play_again"
		button = "PLAY AGAIN"
		instruction = "Check the shared screen for scores. Ready for another snack hunt?"
	if phase != Phase.RESULTS and online_count() == 0:
		command = "show_final"
		button = "END ROUND"
		instruction = "Waiting for players to reconnect. The leader can end this round."
	if spectator:
		instruction = "Watch this party. Join the next one when the leader selects Play Again." if session.party_running else "Watch this round. You can join the next one!"
	return session.decorate_game_state({
		"game": phone_mode,
		"roundLabel": "MOTION MUNCH", "title": phone_title,
		"instructions": instruction,
		"crowns": 0, "points": participants[id]["score"] if participants.has(id) else 0,
		"hostCommand": command, "hostButtonLabel": button,
		"hostButtonEnabled": not command.is_empty()
	}, id, phase == Phase.RESULTS)
