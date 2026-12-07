# Absolute left/right tilt controls the marker; fresh input in the moving
# target earns 10 points/second. Everyone follows the same target trajectory.
extends "res://party motion/scripts/motion_munch.gd"

@export var balance_row_scene: PackedScene = preload("res://party motion/scenes/balance_row.tscn")
@export_range(0.1, 0.4) var starting_half_width := 0.24
@export_range(0.1, 0.4) var ending_half_width := 0.17
@export var points_per_second := 10.0
var balance_rows: Dictionary = {}
var sparkle_timer := 0.0
var target_center := 0.0
var target_half_width := 0.24
var phone_update_remaining := 0.0


func begin(roster: Dictionary) -> void:
	for row in balance_rows.values():
		row.queue_free()
	balance_rows.clear()
	target_center = 0.0
	target_half_width = starting_half_width
	super.begin(roster)
	for player in participants.values():
		player["balanced_time"] = 0.0
		player["in_zone"] = false


func prepare_round() -> void:
	if phase != Phase.TUTORIAL:
		return
	super.prepare_round()
	for snack in snacks.get_children():
		snacks.remove_child(snack)
		snack.queue_free()
	for id in participants:
		var row := balance_row_scene.instantiate() as Control
		$Arena/BalanceRows.add_child(row)
		row.get_node("Name").text = participants[id]["name"]
		balance_rows[id] = row
	update_balance_display()


## Forward/back tilt is deliberately ignored, including when shaping the input.
func apply_motion(id: String, axes: Array) -> void:
	if not participants.has(id) or not participants[id]["connected"] or axes.is_empty():
		return
	if not (axes[0] is float or axes[0] is int) or not is_finite(float(axes[0])):
		return
	participants[id]["target_tilt"] = Vector2(clampf(float(axes[0]), -1.0, 1.0), 0)
	participants[id]["age"] = 0.0


func _physics_process(delta: float) -> void:
	# The all-ready beat lives in the intro, which the early return skips.
	tick_ready_beat(delta)
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	if phase == Phase.COUNTDOWN or online_count() == 0:
		super._physics_process(delta)
		return
	$Arena/Countdown.hide()
	var step := minf(delta, time_left)
	time_left = maxf(0.0, time_left - delta)
	update_timer()
	var elapsed := round_seconds - time_left
	# Continuous phase acceleration makes the target harder without sudden jumps.
	target_center = 0.60 * sin(0.35 * elapsed + 0.015 * elapsed * elapsed)
	target_half_width = lerpf(starting_half_width, ending_half_width, clampf(elapsed / round_seconds, 0, 1))
	for player in participants.values():
		player["age"] += delta
		var fresh: bool = player["connected"] and player["age"] < 0.22
		var target: Vector2 = player["target_tilt"] if fresh else Vector2.ZERO
		player["tilt"] = (player["tilt"] as Vector2).lerp(target, 1.0 - exp(-input_response * delta))
		var was_in_zone: bool = player["in_zone"]
		player["in_zone"] = fresh and absf(player["tilt"].x - target_center) <= target_half_width
		if player["in_zone"] and not was_in_zone:
			sfx("ding", rng.randf_range(0.95, 1.15), -9.0)
		if player["in_zone"]:
			player["balanced_time"] += step
			player["score"] = floori(player["balanced_time"] * points_per_second + 0.00001)
	update_balance_display()
	# The TV animates every physics step; phone status updates are capped at 4 Hz.
	phone_update_remaining -= delta
	if time_left <= 0.0:
		finish_round()
	elif phone_update_remaining <= 0.0:
		phone_update_remaining = 0.25
		session.sync_controllers()


func uses_chips() -> bool:
	return false


func score_label(player: Dictionary) -> String:
	return "%d pts · %.1fs balanced" % [player["score"], player["balanced_time"]]


## Slimes look toward the zone, doze off without input and sparkle while scoring.
func animate_avatars(delta: float) -> void:
	sparkle_timer -= delta
	var sparkle := sparkle_timer <= 0.0
	if sparkle:
		sparkle_timer = 0.12
	for id in avatars:
		var player: Dictionary = participants[id]
		var face: Control = avatars[id].get_node("Face")
		face.look = Vector2(clampf((target_center - player["tilt"].x) * 3.0, -1.0, 1.0), 0.0)
		face.sleepy = not player["connected"] or player["age"] >= 0.22
		face.hop = absf(sin(Time.get_ticks_msec() * 0.008 + face.face_variant)) * 4.0 if player["in_zone"] else 0.0
		if sparkle and player["in_zone"]:
			fx.sparkle(arena.position + avatars[id].position + Vector2(0, -20), player["color"], 1)


func balance_status(player: Dictionary) -> String:
	if not player["connected"]:
		return "RECONNECTING"
	if player["age"] >= 0.22:
		return "WAITING FOR MOTION"
	if player["in_zone"]:
		return "BALANCED!"
	return "TILT RIGHT" if player["tilt"].x < target_center else "TILT LEFT"


func update_balance_display() -> void:
	var index := 0
	var row_height := (arena.size.y - 166.0) / maxi(1, participants.size())
	for id in balance_rows:
		var player: Dictionary = participants[id]
		var row: Control = balance_rows[id]
		var y := 136.0 + row_height * (index + 0.5)
		row.position = Vector2(40, y - 24)
		row.size = Vector2(arena.size.x - 80, 54)
		var rail_width := maxf(10, row.size.x - 276.0)
		var zone: Panel = row.get_node("Track/Target")
		zone.position = Vector2((target_center - target_half_width + 1.0) * 0.5 * rail_width, -12)
		zone.size = Vector2(target_half_width * rail_width, 44)
		var glow := 1.0 + 0.25 * sin(Time.get_ticks_msec() * 0.012) if player["in_zone"] else 1.0
		zone.modulate = Color(Color("8cf28a") * glow, 1.0) if player["in_zone"] else Color("58d6ff")
		row.get_node("Status").text = balance_status(player) if phase == Phase.PLAYING else "GET READY"
		row.get_node("Status").add_theme_color_override("font_color", Color("8cf28a") if player["in_zone"] else Color("aab3c5"))
		row.get_node("Score").text = "%d PTS" % player["score"]
		row.modulate.a = 1.0 if player["connected"] else 0.45
		var avatar: CharacterBody2D = avatars[id]
		avatar.position = Vector2(176.0 + (player["tilt"].x + 1.0) * 0.5 * rail_width, y)
		avatar.velocity = Vector2.ZERO
		avatar.get_node("Name").hide()
		index += 1


func refresh_display() -> void:
	super.refresh_display()
	$Title.text = "PARTY MOTION" if session.party_final else "SLIME BALANCE"
	$Arena/Tutorial/Heading.text = "SMALL TILTS. STEADY POINTS."
	$Arena/Tutorial/Instructions.text = "1   Calibrate at a comfortable angle.\n2   Tilt LEFT or RIGHT to keep your slime in the moving zone.\n3   Score 10 points every second you stay BALANCED.\nThe zone speeds up and shrinks. Most points in %d seconds wins!" % int(round_seconds)
	$Arena/Tutorial/Demo.mode = "balance"
	$Arena/BalanceRows.visible = phase == Phase.PLAYING or phase == Phase.COUNTDOWN
	$Arena/BalanceHint.visible = $Arena/BalanceRows.visible
	$Scoreboard.text = round_caption("SLIME BALANCE  ·  left and right tilt only")
	if not balance_rows.is_empty():
		update_balance_display()


func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	super.finish_round()
	var ids := participants.keys()
	ids.sort_custom(func(a, b): return participants[a]["score"] > participants[b]["score"])
	var winners: Array[String] = []
	for id in ids:
		var player: Dictionary = participants[id]
		if player["score"] == participants[ids[0]]["score"]:
			winners.append(player["name"])
	$Arena/Results/Heading.text = "SHARED BALANCE WIN!" if winners.size() > 1 else "STEADY WIN!"
	$Arena/Results/Winner.text = ", ".join(winners) if not winners.is_empty() else "Round complete"


func controller_state(id: String) -> Dictionary:
	var state := super.controller_state(id)
	if session.party_final:
		return state
	if not session.party_running:
		state["roundLabel"] = "SLIME BALANCE"
	if phase != Phase.COUNTDOWN:
		state["title"] = "Slime Balance"
	state["game"] = "balance_tutorial" if phase == Phase.TUTORIAL else "balance" if phase == Phase.PLAYING else state["game"]
	state["instructions"] = "Calibrate, then tilt LEFT or RIGHT to match the moving zone. Hold inside it to score."
	if phase == Phase.PLAYING and participants.has(id):
		state["title"] = balance_status(participants[id])
		state["instructions"] = "%d points. Watch your slime and the moving zone on the shared screen." % participants[id]["score"]
	elif phase == Phase.COUNTDOWN:
		state["instructions"] = "Hold your neutral angle. Small left/right tilts are enough!"
	elif phase == Phase.RESULTS:
		state["title"] = "%d balance points" % participants[id]["score"] if participants.has(id) else "Round complete"
		state["instructions"] = "See the balance scores, then open Party Results for the overall champion."
	if not id.is_empty() and not participants.has(id):
		state["instructions"] = "Watch this party. Join the next one when the leader selects Play Again."
	elif phase != Phase.RESULTS and online_count() == 0:
		state["instructions"] = "Waiting for players to reconnect. The leader can end the round."
	return state
