# Slime Toss: tilt to slide your aim marker along the grass, then flick to throw
# your slime onto it. Three throws, everyone at once. The marker shows exactly
# where you'll land; the aim locks when the flick starts, and flick strength
# only nudges the landing a little.
# Guideline: learning from experience. After each throw a faint ghost of your
# last arc stays on the field, so the next throw is a correction, not a guess.
extends "res://party motion/scripts/party_game.gd"

@export var throws := 3
@export var aim_seconds := 5.0
@export var flight_seconds := 1.0
@export var result_seconds := 1.5
## How far a very soft or very hard flick moves the landing off the marker (px).
@export var flick_spread := 45.0
const FLICK_START := 0.4
const ARM_BELOW := 0.3
const FLICK_WINDOW := 0.3
## A flick of this strength lands exactly on the marker.
const NORMAL_FLICK := 0.7
## Distance from the bullseye → points.
const BANDS := [[55.0, 10], [130.0, 5], [220.0, 2]]

var throw_index := 0
## "aim" while anyone can throw, then "result" once everyone has landed.
var stage_name := "aim"
var stage_left := 0.0


func setup_round() -> void:
	throw_index = 0
	for player in participants.values():
		player["throws"] = []
		player["ghost"] = PackedVector2Array()
	start_throw()


func pad() -> Vector2:
	return Vector2(200.0, ground_y())


func ground_y() -> float:
	return arena.size.y * 0.82


func target_x() -> float:
	return arena.size.x * 0.72


func start_throw() -> void:
	stage_name = "aim"
	stage_left = aim_seconds
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		player["state"] = "aim"
		player["armed"] = true
		player["peak"] = 0.0
		player["flick_left"] = 0.0
		player["aim_lock"] = 0.0
		player["flight"] = 0.0
		player["arc"] = PackedVector2Array()
		player["last_points"] = 0
		var row := index / 4
		avatar_at(ids[index], Vector2(80.0 + (index % 4) * 46.0 + row * 23.0, ground_y() - row * 40.0), false)


## Where the slime will land, from forward/back tilt: level is short of the
## bullseye, a little forward tilt reaches it.
func aim_x(player: Dictionary) -> float:
	var tilt: Vector2 = player["tilt"]
	return lerpf(pad().x + 170.0, arena.size.x - 70.0, clampf((tilt.y + 1.0) * 0.5, 0.0, 1.0))


## A friendly arc from the springboard to the landing spot.
func trajectory(landing_x: float) -> PackedVector2Array:
	var distance := maxf(40.0, landing_x - pad().x)
	var height := clampf(distance * 0.45, 90.0, ground_y() - 170.0)
	var points := PackedVector2Array()
	for step in range(25):
		var t := step / 24.0
		points.append(pad() + Vector2(distance * t, -4.0 * height * t * (1.0 - t)))
	return points


func points_for(landing_x: float) -> int:
	var gap := absf(landing_x - target_x())
	for band in BANDS:
		if gap <= band[0]:
			return band[1]
	return 0


func on_packet(id: String) -> void:
	var player: Dictionary = participants[id]
	var level: float = player["shake"]
	if level < ARM_BELOW:
		player["armed"] = true
	if player["state"] == "aim" and stage_name == "aim" and player["armed"] and level > FLICK_START:
		player["state"] = "flick"
		player["flick_left"] = FLICK_WINDOW
		player["peak"] = level
		# Lock the aim before the flick itself tips the phone.
		player["aim_lock"] = aim_x(player)
	elif player["state"] == "flick":
		player["peak"] = maxf(player["peak"], level)


func launch(id: String) -> void:
	var player: Dictionary = participants[id]
	player["state"] = "flying"
	player["flight"] = 0.0
	var nudge := clampf((player["peak"] - NORMAL_FLICK) / (1.0 - NORMAL_FLICK), -1.0, 1.0) * flick_spread
	player["arc"] = trajectory(player["aim_lock"] + nudge)
	cue(id, "throw")
	sfx("whoosh", 1.4)


func land(id: String) -> void:
	var player: Dictionary = participants[id]
	var arc: PackedVector2Array = player["arc"]
	var landing := arc[arc.size() - 1]
	var gained := points_for(landing.x)
	player["state"] = "landed"
	player["last_points"] = gained
	player["throws"].append(gained)
	player["score"] += gained
	player["ghost"] = arc
	cue(id, "bullseye" if gained == 10 else "land")
	if gained > 0:
		sfx("ding", 1.0 + gained * 0.03)
	fx.pop_text(arena.position + landing + Vector2(0, -50), "BULLSEYE! +10" if gained == 10 else "+%d" % gained if gained > 0 else "MISS", OK_GREEN if gained > 0 else BAD_RED, 30 if gained == 10 else 24)


func play_step(delta: float) -> void:
	stage_left -= delta
	var busy := false
	for id in participants:
		var player: Dictionary = participants[id]
		smooth_tilt(player, delta)
		match player["state"]:
			"flick":
				player["flick_left"] -= delta
				if player["flick_left"] <= 0.0:
					launch(id)
				busy = true
			"flying":
				player["flight"] = minf(1.0, player["flight"] + delta / flight_seconds)
				var arc: PackedVector2Array = player["arc"]
				avatar_at(id, arc[mini(arc.size() - 1, floori(player["flight"] * (arc.size() - 1)))], false)
				if player["flight"] >= 1.0:
					land(id)
				busy = true
			"aim":
				if stage_name == "aim" and stage_left <= 0.0:
					player["state"] = "none"
					player["throws"].append(0)
					player["last_points"] = 0
					cue(id, "miss")
	if stage_name == "aim":
		var waiting := false
		for player in participants.values():
			waiting = waiting or player["state"] == "aim"
		if (stage_left <= 0.0 or not waiting) and not busy:
			stage_name = "result"
			stage_left = result_seconds
	elif stage_left <= 0.0:
		throw_index += 1
		if throw_index < throws:
			start_throw()
			fx.show_banner("THROW %d!" % (throw_index + 1), theme_accent, size * 0.5, 0.7, 110)


func round_over() -> bool:
	return throw_index >= throws


func animate_avatars(_delta: float) -> void:
	for id in avatars:
		var player: Dictionary = participants[id]
		var face: Control = avatars[id].get_node("Face")
		face.sleepy = not player["connected"]
		face.look = Vector2(1, -0.4)
		avatars[id].rotation = player["flight"] * TAU if player["state"] == "flying" else 0.0


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	match player["state"]:
		"flick":
			return "FLICK!"
		"flying":
			return "FLYING"
		"landed":
			return "BULLSEYE!" if player["last_points"] == 10 else "+%d" % player["last_points"]
		"none":
			return "NO THROW"
	if not fresh(player):
		return "WAITING FOR MOTION"
	var gap := aim_x(player) - target_x()
	if absf(gap) <= BANDS[0][0]:
		return "ON TARGET!"
	return "AIM FARTHER" if gap < 0.0 else "AIM CLOSER"


func phone_instructions(id: String) -> String:
	var on_target := status_word(id) == "ON TARGET!"
	return "Throw %d of %d. %sTilt to move your marker, then flick!" % [mini(throw_index + 1, throws), throws, "You're on target! " if on_target else ""]


func how_to_phone() -> String:
	return "Tilt to slide your aim marker onto the bullseye, then flick to throw."


func tutorial_text() -> Array:
	return ["AIM. FLICK. BULLSEYE.", "1   Calibrate at a comfortable angle.\n2   Tilt to slide your aim marker onto the bullseye.\n3   Then FLICK your phone. You land on your marker.\nBullseye 10, close 5, near 2. Highest %d-throw total wins!" % throws]


func caption() -> String:
	return "SLIME TOSS  ·  tilt to move your marker  ·  flick to throw"


func score_label(player: Dictionary) -> String:
	return "%d pts" % player["score"]


func status_fill(word: String) -> Color:
	if word == "BULLSEYE!" or (word.begins_with("+") and word != "+0"):
		return Art.GOOD
	if word in ["NO THROW", "+0"]:
		return Art.BAD
	if word == "FLICK!" or word == "FLYING":
		return Art.GOLD
	if word == "ON TARGET!":
		return Art.GOOD
	if word.begins_with("AIM"):
		return Color.WHITE
	return super.status_fill(word)


func dotted(canvas: Control, points: PackedVector2Array, color: Color, radius := 4.0, every := 1) -> void:
	for index in range(0, points.size(), every):
		canvas.draw_circle(points[index], radius + 1.5, Color(INK, color.a))
		canvas.draw_circle(points[index], radius, color)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	var ground := ground_y()
	# Grass: one long sticker strip along the bottom.
	Art.rect(canvas, Rect2(-30, ground, area.x + 60, area.y - ground + 40), Color("4f9a5c"), 26, 6, 3, Vector2(0, -6))
	# Springboard.
	Art.rect(canvas, Rect2(pad() + Vector2(-38, -10), Vector2(76, 14)), Art.GOLD, 7, 3, 2, Vector2(2, 3))
	# Bullseye lying on the grass.
	var target := Vector2(target_x(), ground + 4)
	var colors := [Color("ff5c8a"), Color.WHITE, Color("ff5c8a")]
	for band_index in range(BANDS.size() - 1, -1, -1):
		var radius: float = BANDS[band_index][0]
		var points := Art.ellipse(target, radius, radius * 0.3)
		if band_index == BANDS.size() - 1:
			Art.polygon(canvas, points, colors[band_index], 5.0, Vector2(3, 5))
		else:
			canvas.draw_colored_polygon(points, colors[band_index])
	canvas.draw_colored_polygon(Art.ellipse(target, 12, 4), Art.GOLD)
	Art.pill(canvas, target + Vector2(0, 62), "10 · 5 · 2", 14, Color.WHITE)
	Art.pill(canvas, Vector2(area.x * 0.5, 150), "THROW %d OF %d" % [mini(throw_index + 1, throws), throws] if stage_name == "aim" else "RESULTS", 22, Art.GOLD)
	if stage_name == "aim":
		var bar := Rect2(area.x * 0.38, 180, area.x * 0.24, 18)
		Art.rect(canvas, bar, Color("2a2148"), 9, 3, 2, Vector2(2, 3))
		var box := StyleBoxFlat.new()
		box.bg_color = theme_accent
		box.set_corner_radius_all(4)
		canvas.draw_style_box(box, Rect2(bar.position + Vector2(5, 5), Vector2((bar.size.x - 10) * clampf(stage_left / aim_seconds, 0, 1), bar.size.y - 10)))
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		var color: Color = player["color"]
		# Ghost of the last throw: the learning aid.
		var ghost: PackedVector2Array = player["ghost"]
		if ghost.size() > 1:
			dotted(canvas, ghost, Color(color.lightened(0.35), 0.75), 4.5, 2)
			Art.circle(canvas, ghost[ghost.size() - 1] + Vector2(0, 2), 6, Color(color, 0.6), 2.0, false)
		# Aim marker: exactly where this slime will land, with a dotted arc to it.
		if player["state"] in ["aim", "flick"] and fresh(player):
			var aim: float = player["aim_lock"] if player["state"] == "flick" else aim_x(player)
			dotted(canvas, trajectory(aim).slice(2, 23), Color(color.lightened(0.5), 1.0), 5.0, 2)
			draw_marker(canvas, Vector2(aim, ground + 6), color, player["name"])
		if player["state"] == "landed":
			var arc: PackedVector2Array = player["arc"]
			Art.circle(canvas, arc[arc.size() - 1] + Vector2(0, 6), 8, color, 2.5, false)
	# Scoreboard card.
	var board := Rect2(area.x - 400, 230, 370, 30 + ids.size() * 40)
	Art.rect(canvas, board, Color(0.08, 0.06, 0.16, 0.85), 20, 5, 2, Vector2(4, 6))
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		var y := board.position.y + 35 + index * 40
		Art.circle(canvas, Vector2(board.position.x + 30, y), 9, player["color"], 2.0, false)
		board_text(canvas, Vector2(board.position.x + 50, y), player["name"], 15)
		var word := status_word(ids[index])
		Art.pill(canvas, Vector2(board.position.x + 230, y), word, 12, status_fill(word))
		score_pill(canvas, Vector2(board.end.x - 32, y), "%d" % player["score"], 14)


func board_text(canvas: Control, at: Vector2, value: String, font_size: int) -> void:
	var clipped := value if Art.text_width(value, font_size) < 110 else value.substr(0, 8) + "…"
	canvas.draw_string_outline(Art.font(), at + Vector2(0, font_size * 0.36), clipped, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, INK)
	canvas.draw_string(Art.font(), at + Vector2(0, font_size * 0.36), clipped, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


## A colored pin on the grass: where the slime lands if you flick now.
func draw_marker(canvas: Control, at: Vector2, color: Color, name: String) -> void:
	canvas.draw_colored_polygon(Art.ellipse(at, 20, 7), Color(0, 0, 0, 0.25))
	canvas.draw_line(at, at + Vector2(0, -38), INK, 4.0, true)
	Art.polygon(canvas, PackedVector2Array([at + Vector2(0, -50), at + Vector2(26, -42), at + Vector2(0, -32)]), color, 2.5, Vector2(2, 3))
	Art.text(canvas, at + Vector2(0, 26), name.substr(0, 1), 16, Color.WHITE, 6)
