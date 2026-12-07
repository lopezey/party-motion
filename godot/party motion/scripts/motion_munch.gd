# Runs a single tilt-controlled snack hunt and reports its state to the lobby.
extends Control

signal state_changed
## A participant tapped Ready (or undid it) on their phone during the intro.
signal readiness_changed(id: String, is_ready: bool)

enum Phase { TUTORIAL, COUNTDOWN, PLAYING, RESULTS }

@export_range(5, 120) var round_seconds := 30.0
@export var move_speed := 340.0
@export_range(1.0, 30.0) var input_response := 14.0
@export var acceleration := 1900.0
@export var braking := 2600.0
@export_range(0.0, 0.2) var input_deadzone := 0.035
@export var avatar_scene: PackedScene = preload("res://party motion/scenes/munch_avatar.tscn")
@export var snack_scene: PackedScene = preload("res://party motion/scenes/munch_snack.tscn")
## Signature color for this minigame's countdown, banners and highlights.
@export var theme_accent := Color("b7ed72")
## Which intro lines the party host uses: munch, sprint or balance.
@export var host_key := "munch"

const URGENT_SECONDS := 5
const TIMER_URGENT := Color("ff3d73")
const INK := Color("15101f")
## Pause between everyone readying up and the countdown starting.
const READY_BEAT := 1.2

var phase := Phase.TUTORIAL
var active := false
var participants: Dictionary = {}
var time_left := 0.0
var countdown := 3.0
var avatars: Dictionary = {}
var rng := RandomNumberGenerator.new()
var last_timer_second := -1
var trauma := 0.0
var shown_crown := ""
## Seconds left before an all-ready intro starts itself; negative when idle.
var ready_beat := -1.0

@onready var arena: Control = $Arena
@onready var bodies: Node2D = $Arena/Players
@onready var snacks: Node2D = $Arena/Snacks
@onready var fx: Node2D = $Fx
@onready var chips: Control = $ScoreChips
@onready var podium: Control = $Arena/Results/Podium
@onready var session: Node = get_node("/root/PartySession")
@onready var host: Control = $PartyHost


func _ready() -> void:
	rng.randomize()
	session.active_game = self
	session.transitioning = false
	session.changed.connect(refresh_controls)
	state_changed.connect(_on_state_changed)
	podium.revealed.connect(_on_podium_revealed)
	readiness_changed.connect(_on_readiness_changed)
	$Arena/Countdown.add_theme_color_override("font_color", theme_accent)
	$Arena/Tutorial/Demo.slime = theme_accent
	# F6 can preview this scene alone. Normal play uses the room's live roster.
	begin(session.round_roster())


func sfx(sound: String, pitch := 1.0, volume := 0.0) -> void:
	var player := get_node_or_null("/root/Sfx")
	if player:
		player.play(sound, pitch, volume)


## Small screen shake; the shared screen should feel physical when big things happen.
func shake_screen(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


func _process(delta: float) -> void:
	trauma = maxf(0.0, trauma - delta * 2.2)
	var jolt := trauma * trauma * 14.0
	position = Vector2(rng.randf_range(-jolt, jolt), rng.randf_range(-jolt, jolt))
	if phase == Phase.PLAYING:
		animate_avatars(delta)


## Eyes follow movement and the body bobs while moving. Subclasses add their own flavor.
func animate_avatars(_delta: float) -> void:
	for id in avatars:
		var avatar: CharacterBody2D = avatars[id]
		var face: Control = avatar.get_node("Face")
		var speed_ratio := clampf(avatar.velocity.length() / move_speed, 0.0, 1.0)
		face.look = avatar.velocity / move_speed
		face.hop = absf(sin(Time.get_ticks_msec() * 0.014 + face.face_variant)) * 6.0 * speed_ratio


func uses_chips() -> bool:
	return true


## How a player's round score reads on the podium and results list.
func score_label(player: Dictionary) -> String:
	var snacks_eaten := int(player["score"])
	return "%d %s" % [snacks_eaten, "snack" if snacks_eaten == 1 else "snacks"]


func update_timer() -> void:
	var seconds := ceili(time_left)
	$Timer.text = str(seconds)
	var urgent := seconds <= URGENT_SECONDS and phase == Phase.PLAYING
	$Timer.add_theme_color_override("font_color", TIMER_URGENT if urgent else INK)
	if seconds != last_timer_second:
		last_timer_second = seconds
		if urgent and seconds > 0:
			sfx("warn", 1.0 + (URGENT_SECONDS - seconds) * 0.06)
			$Timer.scale = Vector2.ONE * 1.3
			create_tween().tween_property($Timer, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func countdown_beat(number: int) -> void:
	sfx("tick", 0.9 + (3 - number) * 0.12)
	var label: Label = $Arena/Countdown
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2.ONE * 1.6
	label.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 1.0, 0.12)


func on_go() -> void:
	sfx("go")
	fx.show_banner("GO!", theme_accent, size * 0.5, 0.85)
	fx.ring(size * 0.5, theme_accent, 260.0, 10.0)
	shake_screen(0.45)


## Lock in this round's roster; late joiners can play in the next round.
func begin(roster: Dictionary) -> void:
	clear_arena()
	participants.clear()
	for id in roster:
		if roster[id]["connected"]:
			participants[id] = {
				"name": roster[id]["name"], "color": roster[id]["color"],
				"connected": true, "score": 0, "tilt": Vector2.ZERO,
				"target_tilt": Vector2.ZERO, "age": 1.0, "ready": false
			}
	ready_beat = -1.0
	active = true
	visible = true
	phase = Phase.TUTORIAL
	time_left = round_seconds
	host.say("intro_" + host_key)
	refresh_display()
	state_changed.emit()


## Reconcile reconnects without resetting scores or admitting mid-round players.
func sync_roster(roster: Dictionary) -> void:
	for id in participants:
		participants[id]["connected"] = roster.has(id) and roster[id]["connected"]
		if not participants[id]["connected"]:
			# Leavers come back un-ready, so they can't trigger a surprise start.
			participants[id]["ready"] = false
			participants[id]["tilt"] = Vector2.ZERO
			participants[id]["target_tilt"] = Vector2.ZERO
		if avatars.has(id):
			avatars[id].visible = participants[id]["connected"]
	check_ready_beat()
	refresh_display()


func ready_count() -> int:
	var count := 0
	for player in participants.values():
		count += int(player["connected"] and player.get("ready", false))
	return count


func everyone_ready() -> bool:
	return online_count() > 0 and ready_count() == online_count()


## Phones send `ready`/`unready` actions through the relay during the intro.
func handle_action(id: String, action: String) -> void:
	if phase != Phase.TUTORIAL or not participants.has(id) or not participants[id]["connected"]:
		return
	if action != "ready" and action != "unready":
		return
	var value := action == "ready"
	if participants[id]["ready"] == value:
		return
	participants[id]["ready"] = value
	readiness_changed.emit(id, value)
	check_ready_beat()
	refresh_display()
	state_changed.emit()


func _on_readiness_changed(id: String, is_ready: bool) -> void:
	var at: Vector2 = $Arena/Tutorial/ReadyRow.mark(id, is_ready)
	if is_ready:
		fx.burst(at - fx.global_position, participants[id]["color"], 18, 240.0)
		sfx("join", 1.1)
		if not everyone_ready():
			host.say("player_ready", {"name": participants[id]["name"]})


## Start the short all-ready beat, or cancel it when someone drops out of ready.
func check_ready_beat() -> void:
	if phase != Phase.TUTORIAL:
		ready_beat = -1.0
	elif everyone_ready():
		if ready_beat < 0.0:
			ready_beat = READY_BEAT
			fx.show_banner("EVERYONE'S READY!", theme_accent, size * 0.5, 1.1, 96)
			host.say("all_ready")
			sfx("whoosh", 1.2)
	else:
		ready_beat = -1.0


func tick_ready_beat(delta: float) -> void:
	if ready_beat < 0.0 or phase != Phase.TUTORIAL:
		return
	ready_beat -= delta
	if ready_beat <= 0.0:
		ready_beat = -1.0
		prepare_round()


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
		elif not session.party_final and command == session.next_round_command():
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
	ready_beat = -1.0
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
	last_timer_second = -1
	fx.clear()
	refresh_display()
	$Arena/Countdown.text = "3"
	countdown_beat(3)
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
	tick_ready_beat(delta)
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	for player in participants.values():
		player["age"] += delta
	# Pause the clock if the relay drops or all round participants disconnect.
	if online_count() == 0:
		$Timer.text = "II"
		$Arena/Countdown.add_theme_font_size_override("font_size", 44)
		$Arena/Countdown.text = "PAUSED
Waiting for players to reconnect"
		$Arena/Countdown.show()
		return
	$Arena/Countdown.add_theme_font_size_override("font_size", 180)
	if phase == Phase.COUNTDOWN:
		var previous_second := ceili(countdown)
		countdown = maxf(0.0, countdown - delta)
		$Arena/Countdown.text = str(ceili(countdown))
		if countdown <= 0.0:
			phase = Phase.PLAYING
			$Arena/Countdown.hide()
			on_go()
			refresh_display()
			state_changed.emit()
		elif ceili(countdown) != previous_second:
			countdown_beat(ceili(countdown))
			state_changed.emit()
		return
	$Arena/Countdown.hide()
	time_left = maxf(0.0, time_left - delta)
	update_timer()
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
		avatar.position = avatar.position.clamp(Vector2(30, 134), arena.size - Vector2(30, 90))


func spawn_snack() -> void:
	var snack := snack_scene.instantiate() as Area2D
	snacks.add_child(snack)
	# Prefer open space so fresh snacks do not appear inside a player or each other.
	for attempt in range(40):
		snack.position = Vector2(rng.randf_range(40, arena.size.x - 40), rng.randf_range(140, arena.size.y - 100))
		var clear := true
		for avatar in avatars.values():
			if avatar.position.distance_to(snack.position) < 65:
				clear = false
		for other in snacks.get_children():
			if other != snack and other.position.distance_to(snack.position) < 40:
				clear = false
		if clear:
			break
	snack.look = rng.randi() % 3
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
	var at := Vector2.ZERO
	var snack_color: Color = theme_accent
	if is_instance_valid(snack):
		at = arena.position + snack.position
		snack_color = snack.snack_color()
		snack.queue_free()
	if phase != Phase.PLAYING:
		return
	participants[id]["score"] += 1
	celebrate_snack(id, at, snack_color)
	spawn_snack()
	refresh_display()
	state_changed.emit()


## Munch feedback: chomp face, burst, floating +1 and a pop whose pitch climbs with quick combos.
func celebrate_snack(id: String, at: Vector2, snack_color: Color) -> void:
	# Combos are per player: snacks eaten within 1.4 s of each other chain up.
	var now := Time.get_ticks_msec() * 0.001
	var player: Dictionary = participants[id]
	var combo: int = player.get("combo", 0) + 1 if now - float(player.get("last_snack", -10.0)) < 1.4 else 1
	player["combo"] = combo
	player["last_snack"] = now
	var color: Color = player["color"]
	fx.burst(at, snack_color, 16, 300.0)
	fx.ring(at, color, 54.0, 5.0)
	fx.pop_text(at + Vector2(0, -26), "+1" if combo < 3 else "+1  x%d" % combo, color, 30 if combo < 3 else 34)
	sfx("pop", 1.0 + minf(combo - 1, 8) * 0.07)
	if avatars.has(id):
		var face: Control = avatars[id].get_node("Face")
		face.chomp = 1.0
		face.squash(0.28)


## Unique leader wears the crown during play.
func update_crowns() -> void:
	var best := 0.0
	var leader := ""
	var tied := false
	for id in participants:
		var score := float(participants[id]["score"])
		if score > best:
			best = score
			leader = id
			tied = false
		elif score == best and score > 0.0:
			tied = true
	if tied:
		leader = ""
	if leader != shown_crown and not leader.is_empty() and avatars.has(leader):
		fx.sparkle(arena.position + avatars[leader].position + Vector2(0, -40), Color("ffd84d"), 8)
	shown_crown = leader
	for id in avatars:
		avatars[id].get_node("Face").crown = id == leader


## Shared place numbers: everyone with the same score shares the better place.
func placements(ids: Array, scores: Dictionary) -> Dictionary:
	var places := {}
	for id in ids:
		var ahead := 0
		for other in ids:
			if float(scores[other]) > float(scores[id]) and not is_equal_approx(float(scores[other]), float(scores[id])):
				ahead += 1
		places[id] = ahead + 1
	return places


## Fill the podium and ranked list for this round.
func present_results(ids: Array) -> void:
	var scores := {}
	for id in ids:
		scores[id] = participants[id]["score"]
	var places := placements(ids, scores)
	var top: Array = []
	var lines := ""
	for id in ids:
		var player: Dictionary = participants[id]
		if top.size() < 3:
			top.append({"name": player["name"], "color": player["color"], "value": score_label(player), "place": places[id]})
		lines += "%d.  %s   —   %s\n" % [places[id], player["name"], score_label(player)]
	$Arena/Results/ScoreScroll/Scores.text = lines
	podium.present(top)
	sfx("horn")
	shake_screen(0.35)


func _on_podium_revealed() -> void:
	sfx("fanfare")
	fx.confetti(Rect2(Vector2.ZERO, size), 220 if session.party_final else 130)
	fx.ring(podium.winner_point() - global_position, Color("ffd84d"), 140.0, 8.0)


## Rank everyone who entered the round, awarding shared wins for equal scores.
func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	phase = Phase.RESULTS
	session.record_round(participants)
	var ids := participants.keys()
	ids.sort_custom(func(a, b): return participants[a]["score"] > participants[b]["score"])
	var winners: Array[String] = []
	var best := float(participants[ids[0]]["score"]) if not ids.is_empty() else 0.0
	for id in ids:
		var player: Dictionary = participants[id]
		if is_equal_approx(float(player["score"]), best):
			winners.append(player["name"])
	if winners.size() > 1:
		host.say("round_tie")
	elif not winners.is_empty():
		host.say("round_winner", {"name": winners[0]})
	$Arena/Results/Heading.text = "SHARED WIN!" if winners.size() > 1 else "NICE MUNCHING!"
	$Arena/Results/Winner.text = ", ".join(winners) if winners.size() <= 3 else "%d players tied on %s" % [winners.size(), score_label(participants[ids[0]])]
	present_results(ids)
	refresh_display()
	state_changed.emit()


func show_party_results() -> void:
	$Tag.text = "PARTY RESULTS / %d GAMES COMPLETE" % session.party_length()
	$Title.text = "PARTY MOTION"
	var ids: Array = session.ranked_party_ids()
	var winners: Array[String] = []
	var lines := ""
	var top: Array = []
	var place := 0
	for index in range(ids.size()):
		var player: Dictionary = session.party_scores[ids[index]]
		var best: Dictionary = session.party_scores[ids[0]]
		if player["crowns"] == best["crowns"] and player["points"] == best["points"]:
			winners.append(player["name"])
		var previous: Dictionary = session.party_scores[ids[index - 1]] if index > 0 else {}
		if index == 0 or player["crowns"] != previous["crowns"] or player["points"] != previous["points"]:
			place = index + 1
		var crowns_text := "%d %s · %d pts" % [player["crowns"], "crown" if player["crowns"] == 1 else "crowns", player["points"]]
		var color: Color = session.players[ids[index]]["color"] if session.players.has(ids[index]) else Color("b29aee")
		if top.size() < 3:
			top.append({"name": player["name"], "color": color, "value": crowns_text, "place": place})
		lines += "%d.  %s   —   %s\n" % [place, player["name"], crowns_text]
	if winners.size() == 1:
		host.say("party_champion", {"name": winners[0]})
	elif winners.size() > 1:
		host.say("round_tie")
	$Arena/Results/Heading.text = "PARTY CHAMPIONS!" if winners.size() > 1 else "PARTY CHAMPION!"
	$Arena/Results/Winner.text = ", ".join(winners) if not winners.is_empty() else "Party complete"
	$Arena/Results/ScoreScroll/Scores.text = lines + "\nMost crowns wins. Placement points break ties."
	podium.present(top)
	fit_header.call_deferred()
	sfx("whoosh")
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
	# The fluid stays bright on menus and dims during play so the slimes pop.
	$Backdrop.fade_dim(0.42 if playing else 0.0)
	fit_header.call_deferred()
	$Tag.visible = not playing
	# The host chats between rounds and steps aside while people play.
	if playing and host.visible:
		host.hush()
	host.visible = not playing
	$RoomCaption.text = "ROOM CODE" if playing else session.server_base.trim_prefix("https://").trim_prefix("http://")
	$Tag.text = "HOW TO PLAY" if phase == Phase.TUTORIAL else "ROUND RESULTS"
	if session.party_running:
		$Tag.text = "ROUND %d OF %d / %s" % [session.round_index + 1, session.party_length(), "HOW TO PLAY" if phase == Phase.TUTORIAL else "RESULTS"]
	if session.party_final:
		$Tag.text = "PARTY RESULTS / %d GAMES COMPLETE" % session.party_length()
		$Title.text = "PARTY MOTION"
	$Title.visible = not playing
	$Timer.visible = playing
	$Scoreboard.visible = playing
	$Scoreboard.offset_left = 32.0
	$Scoreboard.offset_top = 30.0
	$Scoreboard.offset_right = -800.0
	$Scoreboard.offset_bottom = 70.0
	$Scoreboard.add_theme_font_size_override("font_size", 14)
	$Arena/Tutorial/Instructions.text = "1   Hold your phone screen-up and tap Calibrate.\n2   Tilt gently to steer your slime. Level out to stop.\n3   Munch snacks for 1 point each. Chain them for combos!\nMost snacks after %d seconds wins." % int(round_seconds)
	$Arena/Tutorial.visible = phase == Phase.TUTORIAL
	if phase == Phase.TUTORIAL:
		$Arena/Tutorial/ReadyRow.update_entries(participants)
		$Arena/Tutorial/ReadyCount.text = "%d of %d ready" % [ready_count(), online_count()]
	$Arena/Countdown.visible = phase == Phase.COUNTDOWN
	$Arena/Results.visible = phase == Phase.RESULTS
	bodies.visible = phase == Phase.COUNTDOWN or phase == Phase.PLAYING
	snacks.visible = bodies.visible
	if phase != Phase.PLAYING:
		$Timer.text = str(ceili(time_left))
		$Timer.add_theme_color_override("font_color", INK)
	$Scoreboard.text = round_caption("MOTION MUNCH")
	chips.visible = playing and uses_chips()
	if chips.visible:
		chips.update_entries(participants)
		update_crowns()
	refresh_controls()


## Title and tag are stickers: shrink them to their text (subclasses set the text after us).
func fit_header() -> void:
	for label: Label in [$Tag, $Title]:
		label.size = label.get_minimum_size()
		label.pivot_offset = label.size * 0.5


func round_caption(title: String) -> String:
	if session.party_running:
		return "ROUND %d OF %d  ·  %s" % [session.round_index + 1, session.party_length(), title]
	return title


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
	# The hint only matters when the connection needs attention; otherwise the
	# tutorial card and phones already say what to do.
	$Hint.visible = (phase == Phase.TUTORIAL or phase == Phase.RESULTS) and not session.connected
	$BottomBar.visible = $Hint.visible
	$Hint.offset_right = -470.0 if $HostControls.visible else -48.0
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
		button = "START ROUND" if everyone_ready() else "START ANYWAY (%d/%d READY)" % [ready_count(), online_count()]
		instruction = "Calibrate, then tap Ready. The round starts when everyone's ready."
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
		"ready": participants[id].get("ready", false) if participants.has(id) else false,
		"canReady": participants.has(id) and phase == Phase.TUTORIAL,
		"hostCommand": command, "hostButtonLabel": button,
		"hostButtonEnabled": not command.is_empty()
	}, id, phase == Phase.RESULTS)
