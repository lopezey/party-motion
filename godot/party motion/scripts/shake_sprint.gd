# Shares the tutorial/countdown/results interface with Motion Munch. Race lanes
# and their styling live in editable scenes; only roster instances are dynamic.
extends "res://party motion/scripts/motion_munch.gd"

@export var lane_scene: PackedScene = preload("res://party motion/scenes/race_lane.tscn")
@export_range(1.0, 30.0) var shake_gain := 14.0
@export_range(10.0, 100.0) var finish_distance := 100.0
var lanes: Dictionary = {}


func begin(roster: Dictionary) -> void:
	for lane in lanes.values():
		lane.queue_free()
	lanes.clear()
	super.begin(roster)
	for player in participants.values():
		player["shake"] = 0.0
		player["score"] = 0.0


func prepare_round() -> void:
	if phase != Phase.TUTORIAL:
		return
	super.prepare_round()
	for snack in snacks.get_children():
		snacks.remove_child(snack)
		snack.queue_free()
	for id in participants:
		participants[id]["shake"] = 0.0
		var lane := lane_scene.instantiate() as Control
		$Arena/RaceLanes.add_child(lane)
		lane.get_node("Name").text = participants[id]["name"]
		lane.get_node("Progress").modulate = participants[id]["color"]
		lanes[id] = lane
	update_race_display()


func apply_motion_packet(message: Dictionary) -> void:
	var id := str(message.get("playerId", ""))
	if not participants.has(id) or not participants[id]["connected"]:
		return
	var value = message.get("shake", 0.0)
	if not (value is float or value is int) or not is_finite(float(value)):
		return
	participants[id]["shake"] = clampf(float(value), 0.0, 1.0)
	participants[id]["age"] = 0.0


func _physics_process(delta: float) -> void:
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	if phase == Phase.COUNTDOWN or online_count() == 0:
		super._physics_process(delta)
		return
	$Arena/Countdown.hide()
	time_left = maxf(0.0, time_left - delta)
	$Timer.text = "%02d SEC" % ceili(time_left)
	var reached_finish := false
	for player in participants.values():
		player["age"] += delta
		# Never reuse a held energy value after the phone stops sending packets.
		var energy: float = player["shake"] if player["connected"] and player["age"] < 0.22 else 0.0
		player["score"] = minf(finish_distance, player["score"] + energy * shake_gain * delta)
		reached_finish = reached_finish or player["score"] >= finish_distance
	update_race_display()
	# Evaluate after all lanes, so simultaneous finishes can share the win.
	if reached_finish or time_left <= 0.0:
		finish_round()


func update_race_display() -> void:
	var index := 0
	var lane_height := (arena.size.y - 170.0) / maxi(1, participants.size())
	for id in participants:
		if not lanes.has(id) or not avatars.has(id):
			continue
		var player: Dictionary = participants[id]
		var y := 140.0 + lane_height * (index + 0.5)
		var progress := float(player["score"]) / finish_distance
		var lane: Control = lanes[id]
		lane.position = Vector2(48, y - 24)
		lane.size = Vector2(arena.size.x - 96, 48)
		lane.get_node("Progress").value = progress * 100.0
		lane.get_node("Distance").text = "%d%%" % floori(progress * 100.0)
		lane.modulate.a = 1.0 if player["connected"] else 0.4
		var avatar: CharacterBody2D = avatars[id]
		avatar.position = Vector2(180.0 + progress * (arena.size.x - 300.0), y)
		avatar.velocity = Vector2.ZERO
		avatar.get_node("Name").hide()
		index += 1


func refresh_display() -> void:
	super.refresh_display()
	$Title.text = "PARTY MOTION" if session.party_final else "SHAKE SPRINT"
	$Arena/Tutorial/Heading.text = "SHAKE. RACE. CELEBRATE."
	$Arena/Tutorial/Instructions.text = "Shake your phone in short, comfortable strokes.\nYour character races forward while you shake.\nFirst to 100%% wins, or furthest after %d seconds.\nKeep a firm grip. Small movements are enough!\nThe leader starts when everyone is ready." % int(round_seconds)
	$Arena/RaceLanes.visible = phase == Phase.PLAYING or phase == Phase.COUNTDOWN
	$Arena/RaceLabels.visible = $Arena/RaceLanes.visible
	$Scoreboard.text = "ROUND 2 OF 2 / SHAKE SPRINT / Short strokes move you forward"


func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	super.finish_round()
	var lines := ""
	var ids := participants.keys()
	ids.sort_custom(func(a, b): return participants[a]["score"] > participants[b]["score"])
	for id in ids:
		lines += "%s    %d%% of the track\n" % [participants[id]["name"], floori(100.0 * participants[id]["score"] / finish_distance)]
	$Arena/Results/Heading.text = "PHOTO FINISH!" if ids.size() > 1 and is_equal_approx(participants[ids[0]]["score"], participants[ids[1]]["score"]) else "NICE RACING!"
	$Arena/Results/ScoreScroll/Scores.text = lines


func controller_state(id: String) -> Dictionary:
	var state := super.controller_state(id)
	if session.party_final:
		return state
	if not session.party_running:
		state["roundLabel"] = "SHAKE SPRINT"
	state["title"] = "Shake Sprint" if phase != Phase.COUNTDOWN else state["title"]
	state["game"] = "shake_tutorial" if phase == Phase.TUTORIAL else "shake" if phase == Phase.PLAYING else state["game"]
	state["instructions"] = "Shake in short, comfortable strokes. First to the finish wins! Keep a firm grip."
	if phase == Phase.COUNTDOWN:
		state["instructions"] = "Get ready! Start shaking when the shared screen says GO."
	elif phase == Phase.RESULTS:
		state["title"] = "You raced %d%%" % floori(100.0 * participants[id]["score"] / finish_distance) if participants.has(id) else "Race complete"
		state["instructions"] = "Check the race standings, then see who won the two-game party."
	if not id.is_empty() and not participants.has(id):
		state["instructions"] = "Watch this party. Join the next one when the leader selects Play Again."
	elif phase != Phase.RESULTS and online_count() == 0:
		state["instructions"] = "Waiting for players to reconnect. The leader can end the round."
	return state
