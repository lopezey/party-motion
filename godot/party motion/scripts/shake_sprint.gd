# Shares the tutorial/countdown/results interface with Motion Munch. Race lanes
# and their styling live in editable scenes; only roster instances are dynamic.
extends "res://party motion/scripts/motion_munch.gd"

@export var lane_scene: PackedScene = preload("res://party motion/scenes/race_lane.tscn")
@export_range(1.0, 30.0) var shake_gain := 14.0
@export_range(10.0, 100.0) var finish_distance := 100.0
var lanes: Dictionary = {}
var race_leader := ""
var milestones: Dictionary = {}
var dust_timer := 0.0


func begin(roster: Dictionary) -> void:
	for lane in lanes.values():
		lane.queue_free()
	lanes.clear()
	milestones.clear()
	race_leader = ""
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
		lane.lane_color = participants[id]["color"]
		lanes[id] = lane
		milestones[id] = 0
	update_race_display()


func uses_chips() -> bool:
	return false


func score_label(player: Dictionary) -> String:
	return "%d%% of the track" % floori(100.0 * player["score"] / finish_distance)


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
	# The all-ready beat lives in the intro, which the early return skips.
	tick_ready_beat(delta)
	if not active or phase == Phase.TUTORIAL or phase == Phase.RESULTS:
		return
	if phase == Phase.COUNTDOWN or online_count() == 0:
		super._physics_process(delta)
		return
	$Arena/Countdown.hide()
	time_left = maxf(0.0, time_left - delta)
	update_timer()
	var reached_finish := false
	for id in participants:
		var player: Dictionary = participants[id]
		player["age"] += delta
		# Never reuse a held energy value after the phone stops sending packets.
		var energy: float = player["shake"] if player["connected"] and player["age"] < 0.22 else 0.0
		player["energy"] = energy
		player["score"] = minf(finish_distance, player["score"] + energy * shake_gain * delta)
		reached_finish = reached_finish or player["score"] >= finish_distance
		check_milestone(id)
	update_race_display()
	# Evaluate after all lanes, so simultaneous finishes can share the win.
	if reached_finish or time_left <= 0.0:
		finish_round()


## Cheer every quarter of the track and when the lead changes hands.
func check_milestone(id: String) -> void:
	if not avatars.has(id):
		return
	var quarter := floori(4.0 * participants[id]["score"] / finish_distance)
	if quarter > milestones.get(id, 0) and quarter < 4:
		milestones[id] = quarter
		var at: Vector2 = arena.position + avatars[id].position
		fx.pop_text(at + Vector2(0, -44), "%d%%" % (quarter * 25), participants[id]["color"], 24)
		sfx("ding", 0.9 + quarter * 0.1, -6.0)
	elif quarter >= 4 and milestones.get(id, 0) < 4:
		milestones[id] = 4
		var at: Vector2 = arena.position + avatars[id].position
		fx.burst(at, participants[id]["color"], 30, 380.0)
		fx.ring(at, Color("ffd84d"), 90.0, 8.0)


func animate_avatars(delta: float) -> void:
	dust_timer -= delta
	var puff := dust_timer <= 0.0
	if puff:
		dust_timer = 0.05
	var t := Time.get_ticks_msec() * 0.001
	for id in avatars:
		var face: Control = avatars[id].get_node("Face")
		var energy: float = participants[id].get("energy", 0.0)
		face.look = Vector2(1.0, -0.2) * energy
		face.hop = absf(sin(t * 18.0 + face.face_variant)) * 14.0 * energy
		if puff and energy > 0.15:
			fx.dust(arena.position + avatars[id].position + Vector2(-20, 20), Color(1, 1, 1, 0.6))


func update_race_display() -> void:
	var index := 0
	var lane_height := (arena.size.y - 170.0) / maxi(1, participants.size())
	var leader := ""
	var best := 0.0
	for id in participants:
		if participants[id]["score"] > best:
			best = participants[id]["score"]
			leader = id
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
		lane.leading = id == leader
		lane.modulate.a = 1.0 if player["connected"] else 0.4
		var avatar: CharacterBody2D = avatars[id]
		avatar.position = Vector2(180.0 + progress * (arena.size.x - 300.0), y)
		avatar.velocity = Vector2.ZERO
		avatar.get_node("Name").hide()
		avatar.get_node("Face").crown = id == leader
		index += 1
	if leader != race_leader and not leader.is_empty() and phase == Phase.PLAYING:
		if not race_leader.is_empty() and avatars.has(leader):
			fx.sparkle(arena.position + avatars[leader].position + Vector2(0, -40), Color("ffd84d"), 10)
			fx.pop_text(arena.position + avatars[leader].position + Vector2(0, -64), "TAKES THE LEAD!", Color("ffd84d"), 20)
			sfx("join", 1.2, -4.0)
		race_leader = leader


func refresh_display() -> void:
	super.refresh_display()
	$Title.text = "PARTY MOTION" if session.party_final else "SHAKE SPRINT"
	$Arena/Tutorial/Heading.text = "SHAKE. RACE. CELEBRATE."
	$Arena/Tutorial/Instructions.text = "1   Grip your phone firmly and make some space.\n2   Shake in short, quick strokes to run.\n3   Hit 25%%, 50%% and 75%% for a cheer from the crowd.\nFirst to the finish wins, or furthest after %d seconds." % int(round_seconds)
	$Arena/Tutorial/Demo.mode = "shake"
	$Arena/RaceLanes.visible = phase == Phase.PLAYING or phase == Phase.COUNTDOWN
	$Arena/RaceLabels.visible = $Arena/RaceLanes.visible
	$Scoreboard.text = round_caption("SHAKE SPRINT  ·  short strokes move you forward")


func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	super.finish_round()
	var ids := participants.keys()
	ids.sort_custom(func(a, b): return participants[a]["score"] > participants[b]["score"])
	$Arena/Results/Heading.text = "PHOTO FINISH!" if ids.size() > 1 and is_equal_approx(participants[ids[0]]["score"], participants[ids[1]]["score"]) else "NICE RACING!"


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
		state["instructions"] = "Check the race standings. Next up: Slime Balance — gentle left/right tilt."
	if not id.is_empty() and not participants.has(id):
		state["instructions"] = "Watch this party. Join the next one when the leader selects Play Again."
	elif phase != Phase.RESULTS and online_count() == 0:
		state["instructions"] = "Waiting for players to reconnect. The leader can end the round."
	return state
