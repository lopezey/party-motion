# Hot Slime: a bubbling bomb-slime sits on one player. Shake hard to pass it;
# whoever holds it when the hidden fuse runs out is OUT.
# Guideline: our attention is limited. There is one thing to watch: the bomb is
# the only moving object, flies on an arc with a trail, and pulses faster as
# the fuse burns. The holder's phone turns red and buzzes like a heartbeat.
extends "res://party motion/scripts/party_game.gd"

## Shake level that counts as a hard shake, and how long it must last.
@export_range(0.0, 1.0) var pass_threshold := 0.75
@export var pass_hold := 0.25
## A fresh holder can't pass straight away.
@export var receive_cooldown := 0.6
@export var survivor_bonus := 10
const FLIGHT := 0.35
const GAP := 1.0
const HOT := Color("ff6b5c")

var holder := ""
var last_passer := ""
var fuse_left := 0.0
var fuse_total := 1.0
var cooldown := 0.0
var shake_hold := 0.0
var gap_left := 0.0
var flight := 1.0
var flight_from := Vector2.ZERO
var bubble := 0.0


func setup_round() -> void:
	holder = ""
	last_passer = ""
	gap_left = 0.0
	flight = 1.0
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		player["out"] = false
		player["alive_time"] = 0.0
		var angle := -PI * 0.5 + TAU * index / ids.size()
		avatar_at(ids[index], seat(angle), false)
	new_bomb()


func seat(angle: float) -> Vector2:
	return Vector2(arena.size.x * 0.5, arena.size.y * 0.56) + Vector2(cos(angle) * 300.0, sin(angle) * 170.0)


func alive_ids(connected_only := false) -> Array:
	var ids: Array = []
	for id in ordered_ids():
		var player: Dictionary = participants[id]
		if not player["out"] and (player["connected"] or not connected_only):
			ids.append(id)
	return ids


func new_bomb() -> void:
	var choices := alive_ids(true)
	if choices.is_empty():
		holder = ""
		return
	holder = choices[rng.randi() % choices.size()]
	last_passer = ""
	fuse_total = rng.randf_range(8.0, 15.0)
	fuse_left = fuse_total
	cooldown = receive_cooldown
	shake_hold = 0.0
	flight = 1.0
	cue(holder, "hot")


## Pass to someone still in; never straight back to whoever passed it, if there's a choice.
func pass_bomb() -> void:
	var choices := alive_ids(true)
	choices.erase(holder)
	if choices.size() > 1:
		choices.erase(last_passer)
	if choices.is_empty():
		return
	var from := holder
	last_passer = from
	holder = choices[rng.randi() % choices.size()]
	cooldown = receive_cooldown
	shake_hold = 0.0
	flight = 0.0
	flight_from = avatars[from].position if avatars.has(from) else Vector2.ZERO
	cue(from, "pass")
	cue(holder, "hot")
	sfx("whoosh", 1.3)


func pop() -> void:
	var player: Dictionary = participants[holder]
	player["out"] = true
	cue(holder, "pop")
	sfx("horn", 0.6)
	shake_screen(0.6)
	if avatars.has(holder):
		var at: Vector2 = arena.position + avatars[holder].position
		fx.burst(at, HOT, 40, 420.0)
		fx.ring(at, HOT, 120.0, 10.0)
		fx.pop_text(at + Vector2(0, -70), "%s IS OUT!" % player["name"], HOT, 34)
	holder = ""
	gap_left = GAP


func play_step(delta: float) -> void:
	bubble += delta
	flight = minf(1.0, flight + delta / FLIGHT)
	for player in participants.values():
		if not player["out"]:
			player["alive_time"] += delta
		player["score"] = floori(player["alive_time"] + 0.00001)
	if holder.is_empty():
		gap_left -= delta
		if gap_left <= 0.0 and alive_ids().size() > 1:
			new_bomb()
		return
	var player: Dictionary = participants[holder]
	# A holder who drops off hands the bomb on, so nobody waits on a dead phone.
	if not player["connected"]:
		pass_bomb()
		return
	cooldown = maxf(0.0, cooldown - delta)
	shake_hold = shake_hold + delta if fresh(player) and player["shake"] > pass_threshold else 0.0
	if cooldown <= 0.0 and shake_hold >= pass_hold:
		pass_bomb()
	fuse_left -= delta
	if fuse_left <= 0.0:
		pop()


func round_over() -> bool:
	return participants.size() > 1 and alive_ids().size() <= 1 or alive_ids().is_empty()


func finish_round() -> void:
	if phase == Phase.RESULTS:
		return
	for player in participants.values():
		if not player["out"]:
			player["score"] = floori(player["alive_time"] + 0.00001) + survivor_bonus
	super.finish_round()


func animate_avatars(_delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for id in avatars:
		var player: Dictionary = participants[id]
		var avatar: CharacterBody2D = avatars[id]
		var face: Control = avatar.get_node("Face")
		face.sleepy = player["out"] or not player["connected"]
		avatar.modulate = Color(0.5, 0.5, 0.55, 0.6) if player["out"] else Color.WHITE
		face.hop = absf(sin(now * 20.0)) * 8.0 if id == holder else 0.0
		if not holder.is_empty() and avatars.has(holder) and id != holder:
			face.look = (avatars[holder].position - avatar.position).normalized()


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if player["out"]:
		return "OUT"
	if not player["connected"]:
		return "RECONNECTING"
	if id == holder:
		return "YOU HAVE IT! SHAKE!"
	return "SAFE"


func phone_instructions(id: String) -> String:
	if participants[id]["out"]:
		return "Popped! Cheer on the others."
	if id == holder:
		return "Shake HARD to pass the hot slime!"
	return "Stay safe. You've lasted %d seconds." % participants[id]["score"]


func how_to_phone() -> String:
	return "When the hot slime lands on you, shake hard to pass it on."


func tutorial_text() -> Array:
	return ["DON'T HOLD THE HOT SLIME.", "1   Calibrate, then grip your phone tight.\n2   Got the hot slime? SHAKE HARD to pass it on.\n3   Holding it when the secret fuse pops puts you OUT.\n1 point per second you last, +%d if you're still in." % survivor_bonus]


func caption() -> String:
	return "HOT SLIME  ·  shake hard to pass  ·  don't hold it when it pops"


func score_label(player: Dictionary) -> String:
	return "%d pts" % player["score"]


func status_fill(word: String) -> Color:
	match word:
		"SAFE":
			return Art.GOOD
		"YOU HAVE IT! SHAKE!":
			return HOT
		"OUT":
			return Color("8d879e")
	return super.status_fill(word)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	var center := Vector2(area.x * 0.5, area.y * 0.56)
	# Picnic blanket sticker with a gingham ring pattern.
	Art.polygon(canvas, Art.ellipse(center, 400, 236, 64), Color("e85d6a"), 7.0, Vector2(6, 10))
	for ring in range(1, 4):
		var points := Art.ellipse(center, 400.0 - ring * 92.0, 236.0 - ring * 54.0, 64)
		points.append(points[0])
		canvas.draw_polyline(points, Color(1, 1, 1, 0.28), 14.0, true)
	Art.pill(canvas, Vector2(area.x * 0.5, 130), "%d STILL IN" % alive_ids().size(), 22, Color.WHITE)
	if holder.is_empty() and alive_ids().size() > 1:
		Art.pill(canvas, center, "NEW HOT SLIME INCOMING…", 22, Art.GOLD)
	for id in avatars:
		var spot: Vector2 = avatars[id].position
		var word := status_word(id)
		var short := "HOT!" if id == holder else word
		Art.nameplate(canvas, spot + Vector2(0, 50), participants[id]["name"], short, status_fill(word), 15)
		score_pill(canvas, spot + Vector2(0, -60) if id != holder else spot + Vector2(-70, -20), "%d" % participants[id]["score"], 14)


## The bomb flies over everything: the one thing to watch.
func draw_front(canvas: Control) -> void:
	if holder.is_empty() or not avatars.has(holder):
		return
	var target: Vector2 = avatars[holder].position + Vector2(0, -82)
	var at := target
	if flight < 1.0:
		var start := flight_from + Vector2(0, -82)
		at = start.lerp(target, flight) - Vector2(0, sin(flight * PI) * 150.0)
		for trail in range(1, 6):
			var back := maxf(0.0, flight - trail * 0.06)
			var ghost := start.lerp(target, back) - Vector2(0, sin(back * PI) * 150.0)
			canvas.draw_circle(ghost, 30.0 - trail * 4.0, Color(HOT, 0.4 - trail * 0.06))
	var burnt := 1.0 - fuse_left / fuse_total
	var pulse := 1.0 + sin(bubble * (6.0 + burnt * 24.0)) * (0.06 + burnt * 0.1)
	var radius := 34.0 * pulse
	canvas.draw_line(at + Vector2(12, -radius + 2), at + Vector2(24, -radius - 20), INK, 5.0, true)
	Art.circle(canvas, at, radius, HOT.lerp(Color("c41e1e"), burnt), 5.0)
	# Angry little face so it reads as a slime, not a ball.
	for side: float in [-1.0, 1.0]:
		canvas.draw_circle(at + Vector2(side * 11, -2), 5.0, Color.WHITE)
		canvas.draw_circle(at + Vector2(side * 11, -1), 2.5, INK)
		canvas.draw_line(at + Vector2(side * 18, -14), at + Vector2(side * 5, -9), INK, 3.0, true)
	Art.polygon(canvas, Art.star(at + Vector2(25, -radius - 22), 10.0 + sin(bubble * 30.0) * 2.5, bubble * 6.0), Art.GOLD, 2.0, Vector2(1, 2))
