# Freeze Dance: wiggle to dance and score; when FREEZE! hits, hold still.
# Guideline: our peripheral vision is poor. Players watch their own slime, so
# FREEZE arrives on every channel at once: horn, full-screen ice flash, a big
# word in the middle of the screen, and a long buzz on every phone.
extends "res://party motion/scripts/party_game.gd"

enum Beat { DANCE, FREEZE }

@export var dance_points_per_second := 10.0
@export var slip_penalty := 5
## Shake level (0-1) that counts as moving during a freeze.
@export_range(0.0, 1.0) var move_threshold := 0.35
## Twist speed (°/s) that counts as moving during a freeze.
@export var spin_threshold := 90.0
## Reaction time allowed after FREEZE! before movement counts.
const GRACE := 0.35
const ICE := Color("9fd8ff")

var beat := Beat.DANCE
var beat_left := 0.0
var freeze_elapsed := 0.0
var flash := 0.0
var music_clock := 0.0
var lights := 0.0


func setup_round() -> void:
	beat = Beat.DANCE
	beat_left = rng.randf_range(3.0, 6.0)
	freeze_elapsed = 0.0
	flash = 0.0
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		player["energy"] = 0.0
		player["slipped"] = false
		player["points"] = 0.0
		avatar_at(ids[index], Vector2(arena.size.x * (index + 1) / (ids.size() + 1), arena.size.y * 0.6), false)


## 0-1 dance energy from shaking or twisting; stale input is not dancing.
func energy_of(player: Dictionary) -> float:
	if not fresh(player):
		return 0.0
	var spin: Vector3 = player["spin"]
	return clampf(maxf(player["shake"], spin.length() / 360.0), 0.0, 1.0)


func moving(player: Dictionary) -> bool:
	var spin: Vector3 = player["spin"]
	return fresh(player) and (player["shake"] > move_threshold or spin.length() > spin_threshold)


func play_step(delta: float) -> void:
	lights += delta
	flash = maxf(0.0, flash - delta * 1.6)
	beat_left -= delta
	if beat_left <= 0.0:
		switch_beat()
	if beat == Beat.DANCE:
		music_clock += delta
		if music_clock >= 0.5:
			music_clock = 0.0
			sfx("tick", 1.5, -14.0)
	else:
		freeze_elapsed += delta
	for id in participants:
		var player: Dictionary = participants[id]
		var energy := energy_of(player)
		player["energy"] = lerpf(player["energy"], energy, 1.0 - exp(-10.0 * delta))
		if beat == Beat.DANCE:
			player["points"] += energy * dance_points_per_second * delta
		elif freeze_elapsed > GRACE and not player["slipped"] and moving(player):
			slip(id)
		player["score"] = floori(player["points"] + 0.00001)


func switch_beat() -> void:
	if beat == Beat.DANCE:
		beat = Beat.FREEZE
		beat_left = rng.randf_range(1.5, 3.0)
		freeze_elapsed = 0.0
		flash = 1.0
		sfx("horn", 1.1)
		fx.show_banner("FREEZE!", ICE, size * 0.5, 0.9, 170)
		shake_screen(0.3)
		cue_all("freeze")
	else:
		beat = Beat.DANCE
		beat_left = rng.randf_range(3.0, 6.0)
		for player in participants.values():
			player["slipped"] = false
		sfx("go", 1.2)
		fx.show_banner("DANCE!", theme_accent, size * 0.5, 0.7, 130)
		cue_all("dance")


func slip(id: String) -> void:
	var player: Dictionary = participants[id]
	player["slipped"] = true
	player["points"] = maxf(0.0, player["points"] - slip_penalty)
	cue(id, "slip")
	sfx("pop", 0.6)
	if avatars.has(id):
		var at: Vector2 = arena.position + avatars[id].position
		fx.pop_text(at + Vector2(0, -60), "-%d" % slip_penalty, BAD_RED, 34)
		fx.burst(at, ICE, 14, 220.0)


func animate_avatars(_delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for id in avatars:
		var player: Dictionary = participants[id]
		var avatar: CharacterBody2D = avatars[id]
		var face: Control = avatar.get_node("Face")
		var energy: float = player["energy"]
		face.sleepy = not fresh(player)
		if beat == Beat.DANCE:
			face.hop = absf(sin(now * 12.0 + face.face_variant)) * 22.0 * energy
			avatar.rotation = sin(now * 10.0 + face.face_variant) * 0.3 * energy
			avatar.modulate = Color.WHITE
		else:
			face.hop = 0.0
			avatar.rotation = lerpf(avatar.rotation, PI * 0.5 if player["slipped"] else 0.0, 0.25)
			avatar.modulate = Color(0.78, 0.9, 1.0) if not player["slipped"] else Color(1, 0.8, 0.8)


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	if beat == Beat.FREEZE:
		return "SLIPPED!" if player["slipped"] else "FREEZE!" if freeze_elapsed < GRACE else "FROZEN"
	return "DANCE!" if fresh(player) else "WAITING FOR MOTION"


func phone_instructions(id: String) -> String:
	if beat == Beat.FREEZE:
		return "Moved during the freeze: -%d points. Wait for DANCE!" % slip_penalty if participants[id]["slipped"] else "FREEZE! Hold perfectly still."
	return "Wiggle and shake to dance. %d points so far." % participants[id]["score"]


func how_to_phone() -> String:
	return "Dance by wiggling your phone. On FREEZE, hold perfectly still."


func tutorial_text() -> Array:
	return ["WIGGLE. THEN STATUE.", "1   Calibrate, then hold your phone like a dance partner.\n2   DANCE: wiggle and shake it. More moves, more points.\n3   FREEZE!: hold perfectly still. Moving costs %d points.\nListen for the horn. Most points in %d seconds wins!" % [slip_penalty, int(round_seconds)]]


func caption() -> String:
	return "FREEZE DANCE  ·  dance to score, hold still on FREEZE"


func score_label(player: Dictionary) -> String:
	return "%d pts" % player["score"]


func status_fill(word: String) -> Color:
	match word:
		"DANCE!":
			return Art.GOOD
		"FREEZE!", "FROZEN":
			return ICE
		"SLIPPED!":
			return Art.BAD
	return super.status_fill(word)


func floor_rect(area: Vector2) -> Rect2:
	return Rect2(60, area.y * 0.42, area.x - 120, area.y * 0.5)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	var frozen := beat == Beat.FREEZE
	# Soft spotlights sweep across the floor while the music plays.
	for index in range(4):
		var top := Vector2(area.x * (0.14 + index * 0.24), 70)
		var swing := 0.0 if frozen else sin(lights * 1.3 + index * 1.7) * area.x * 0.1
		var beam := PackedVector2Array([top + Vector2(-14, 0), top + Vector2(14, 0), top + Vector2(swing + 110, area.y * 0.78), top + Vector2(swing - 110, area.y * 0.78)])
		canvas.draw_colored_polygon(beam, Color(ICE if frozen else Color.WHITE, 0.07))
	# The dance floor: one big sticker with glowing tiles.
	var dance_floor := floor_rect(area)
	Art.rect(canvas, dance_floor, Color("251b45"), 30, 7, 3, Vector2(6, 9))
	var inner := dance_floor.grow(-24)
	var tile := 58.0
	var columns := floori(inner.size.x / tile)
	var rows := floori(inner.size.y / tile)
	var offset := (inner.size - Vector2(columns, rows) * tile) * 0.5
	var palette := [Color("ff5c8a"), Color("ffd84d"), Color("59d6ff"), Color("b29aee"), Color("8cf28a")]
	for row in range(rows):
		for column in range(columns):
			var cell := Rect2(inner.position + offset + Vector2(column, row) * tile, Vector2(tile - 8, tile - 8))
			var wave := 0.5 + 0.5 * sin(lights * 5.0 - (row + column) * 0.7)
			var color: Color = Color(ICE, 0.35) if frozen else Color(palette[(row * 2 + column) % palette.size()], 0.18 + wave * 0.45)
			var box := StyleBoxFlat.new()
			box.bg_color = color
			box.set_corner_radius_all(10)
			canvas.draw_style_box(box, cell)
	# Disco ball.
	var ball := Vector2(area.x * 0.5, 150 + sin(lights * 1.2) * 4.0)
	canvas.draw_line(Vector2(ball.x, 92), ball - Vector2(0, 34), Color(1, 1, 1, 0.6), 3.0, true)
	Art.circle(canvas, ball, 30, Color("c9d2e6") if not frozen else ICE, 4.0)
	for facet in range(5):
		var angle := lights * 1.5 + facet * TAU / 5.0
		canvas.draw_circle(ball + Vector2(cos(angle) * 16, sin(angle) * 9), 3.5, Color(1, 1, 1, 0.85))
	Art.pill(canvas, Vector2(area.x * 0.5, 218), "FREEZE! HOLD STILL" if frozen else "DANCE!", 24, ICE if frozen else Color("ffd84d"))
	for id in avatars:
		var at: Vector2 = avatars[id].position
		plate(canvas, id, at + Vector2(0, 52))
		score_pill(canvas, at + Vector2(0, -60), "%d" % participants[id]["score"])


func draw_front(canvas: Control) -> void:
	if flash > 0.0:
		canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(ICE, flash * 0.4))
