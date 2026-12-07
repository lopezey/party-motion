# Balloon Crank: twist your phone like a crank to pump up a balloon. Three
# balloons, 8 seconds each. An intact balloon scores its size at the bell; a
# popped one scores nothing. Each balloon has a secret pop size.
# Guideline: human decision making is rarely rational. Greed and fear of loss
# fight on every balloon; the strain cues (wobble, darkening) start at a random
# point before the pop, so they help but can't be fully trusted.
extends "res://party motion/scripts/party_game.gd"

@export var balloons := 3
@export var pump_seconds := 8.0
@export var break_seconds := 2.0
## Balloon size gained per full 360° of twisting.
@export var size_per_turn := 20.0

var balloon_index := 0
var pumping := true
var stage_left := 0.0
var wobble := 0.0


func setup_round() -> void:
	balloon_index = 0
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		player["banked"] = []
		avatar_at(ids[index], Vector2(arena.size.x * (index + 1) / (ids.size() + 1), arena.size.y * 0.84), false)
	start_balloon()


func start_balloon() -> void:
	pumping = true
	stage_left = pump_seconds
	for player in participants.values():
		player["size"] = 0.0
		player["popped"] = false
		player["pop_at"] = rng.randf_range(60.0, 100.0)
		player["strain_at"] = player["pop_at"] - rng.randf_range(10.0, 25.0)


func twist_rate(player: Dictionary) -> float:
	if not fresh(player):
		return 0.0
	var spin: Vector3 = player["spin"]
	return spin.length()


func play_step(delta: float) -> void:
	wobble += delta
	stage_left -= delta
	if pumping:
		for id in participants:
			var player: Dictionary = participants[id]
			if player["popped"]:
				continue
			player["size"] += twist_rate(player) / 360.0 * size_per_turn * delta
			if player["size"] >= player["pop_at"]:
				pop(id)
		if stage_left <= 0.0:
			ring_bell()
	elif stage_left <= 0.0:
		balloon_index += 1
		if balloon_index < balloons:
			start_balloon()
			sfx("go", 1.3)
			fx.show_banner("BALLOON %d!" % (balloon_index + 1), theme_accent, size * 0.5, 0.7, 110)


func pop(id: String) -> void:
	var player: Dictionary = participants[id]
	player["popped"] = true
	cue(id, "pop")
	sfx("pop", 0.7)
	shake_screen(0.2)
	if avatars.has(id):
		var at: Vector2 = arena.position + balloon_center(id)
		fx.burst(at, player["color"], 26, 380.0)
		fx.pop_text(at, "POP!", BAD_RED, 40)


## Bell: intact balloons bank their size, popped ones bank zero.
func ring_bell() -> void:
	pumping = false
	stage_left = break_seconds
	sfx("ding", 0.9)
	cue_all("bell")
	for id in participants:
		var player: Dictionary = participants[id]
		var gained := 0 if player["popped"] else mini(100, floori(player["size"]))
		player["banked"].append(gained)
		player["score"] += gained
		if avatars.has(id):
			fx.pop_text(arena.position + balloon_center(id), "+%d" % gained if gained > 0 else "0", OK_GREEN if gained > 0 else BAD_RED, 34)


func round_over() -> bool:
	return balloon_index >= balloons


func balloon_radius(player: Dictionary) -> float:
	return 14.0 + sqrt(maxf(0.0, player["size"])) * 9.0


func balloon_center(id: String) -> Vector2:
	var base: Vector2 = avatars[id].position if avatars.has(id) else Vector2.ZERO
	return base + Vector2(0, -130 - balloon_radius(participants[id]))


func animate_avatars(_delta: float) -> void:
	for id in avatars:
		var player: Dictionary = participants[id]
		var face: Control = avatars[id].get_node("Face")
		face.sleepy = not player["connected"]
		face.look = Vector2(0, -1)
		face.hop = absf(sin(wobble * 14.0)) * 5.0 if twist_rate(player) > 60.0 and pumping else 0.0


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	if player["popped"]:
		return "POPPED!"
	if not pumping:
		return "BANKED +%d" % player["banked"].back() if not player["banked"].is_empty() else "BANKED"
	if player["size"] >= player["strain_at"]:
		return "STRETCHING…"
	if twist_rate(player) > 60.0:
		return "PUMPING"
	return "TWIST TO PUMP" if fresh(player) else "WAITING FOR MOTION"


func phone_instructions(id: String) -> String:
	var player: Dictionary = participants[id]
	if player["popped"]:
		return "Popped! This balloon scores 0. Next one soon."
	return "Balloon %d of %d. Size %d. Stop twisting before it pops!" % [mini(balloon_index + 1, balloons), balloons, floori(player["size"])]


func how_to_phone() -> String:
	return "Twist your phone like a crank to pump. Stop before your balloon pops!"


func tutorial_text() -> Array:
	return ["HOW BRAVE ARE YOU?", "1   Calibrate, then hold your phone like a crank handle.\n2   TWIST it round and round to pump your balloon.\n3   At the bell, an unpopped balloon scores its size.\nEach pops at a secret size. Biggest %d-balloon total wins!" % balloons]


func caption() -> String:
	return "BALLOON CRANK  ·  twist to pump  ·  popped = 0"


func score_label(player: Dictionary) -> String:
	return "%d pts" % player["score"]


func status_fill(word: String) -> Color:
	if word.begins_with("BANKED") or word == "PUMPING":
		return Art.GOOD
	if word in ["POPPED!", "STRETCHING…"]:
		return Art.BAD
	if word == "TWIST TO PUMP":
		return Color.WHITE
	return super.status_fill(word)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	# Fairground stall: a striped sticker awning with scallops, and a counter.
	var awning := Rect2(-20, 62, area.x + 40, 60)
	Art.rect(canvas, awning, Color("ff5c8a"), 0, 0, 3, Vector2(0, 6))
	var stripe := area.x / 14.0
	for index in range(14):
		if index % 2 == 1:
			canvas.draw_rect(Rect2(index * stripe, 65, stripe, 54), Color("fff3e6"))
	for index in range(14):
		var scallop := Vector2(index * stripe + stripe * 0.5, 118)
		var radius := stripe * 0.36
		canvas.draw_circle(scallop + Vector2(0, 4), radius + 3, Color(0, 0, 0, 0.25))
		canvas.draw_circle(scallop, radius + 3, INK)
		canvas.draw_circle(scallop, radius, Color("ff5c8a") if index % 2 == 0 else Color("fff3e6"))
	Art.rect(canvas, Rect2(30, area.y * 0.86, area.x - 60, area.y * 0.2), Color("a86a45"), 22, 6, 3, Vector2(5, 8))
	var label := "BALLOON %d OF %d" % [mini(balloon_index + 1, balloons), balloons]
	Art.pill(canvas, Vector2(area.x * 0.5, 196), label if pumping else "DING! " + label, 22, Art.GOLD if pumping else Color.WHITE)
	# Pump timer: a sticker bar that empties.
	var bar := Rect2(area.x * 0.32, 226, area.x * 0.36, 20)
	Art.rect(canvas, bar, Color("2a2148"), 10, 3, 2, Vector2(2, 3))
	if pumping and stage_left > 0.0:
		var fill := Rect2(bar.position + Vector2(5, 5), Vector2((bar.size.x - 10) * clampf(stage_left / pump_seconds, 0, 1), bar.size.y - 10))
		var box := StyleBoxFlat.new()
		box.bg_color = theme_accent
		box.set_corner_radius_all(5)
		canvas.draw_style_box(box, fill)
	for id in avatars:
		var player: Dictionary = participants[id]
		var spot: Vector2 = avatars[id].position
		var center := balloon_center(id)
		var radius := balloon_radius(player)
		canvas.draw_line(spot + Vector2(0, -26), center + Vector2(0, radius + 6), Color(1, 1, 1, 0.8), 2.5, true)
		if player["popped"]:
			for shred in range(6):
				var dir := Vector2.from_angle(TAU * shred / 6.0 + 0.3)
				Art.polygon(canvas, PackedVector2Array([center + dir * 12, center + dir * 34 + dir.orthogonal() * 6, center + dir * 30 - dir.orthogonal() * 6]), player["color"], 2.0, Vector2(1, 2))
		else:
			var straining: bool = player["size"] >= player["strain_at"]
			var jiggle := Vector2(sin(wobble * 40.0), cos(wobble * 33.0)) * (3.0 if straining else 0.0)
			var fill_color: Color = player["color"].darkened(0.25 + 0.1 * sin(wobble * 20.0)) if straining else player["color"]
			Art.polygon(canvas, PackedVector2Array([center + jiggle + Vector2(-7, radius + 2), center + jiggle + Vector2(7, radius + 2), center + jiggle + Vector2(0, radius + 12)]), fill_color, 2.0, Vector2(1, 2))
			Art.circle(canvas, center + jiggle, radius, fill_color, 5.0)
			Art.text(canvas, center + jiggle, "%d" % floori(player["size"]), 20 if radius > 30 else 14, Color.WHITE, 6)
			if straining:
				Art.pill(canvas, center + jiggle + Vector2(radius + 6, -radius - 4), "!", 16, Art.BAD)
		plate(canvas, id, spot + Vector2(0, 44), 14)
		score_pill(canvas, spot + Vector2(56, -16), "%d" % player["score"], 14)
