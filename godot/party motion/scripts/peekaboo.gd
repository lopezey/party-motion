# Peekaboo: screen up collects sparkles; when the monster wakes, flip your phone
# face down to hide. Phones send face_up / face_down actions when they flip.
# Guideline: we perceive what we expect. The monster always stirs (eyes
# flutter, "!", warn sound, a buzz) before it looks, so players learn to expect
# the look and the game never breaks that expectation.
extends "res://party motion/scripts/party_game.gd"

enum Monster { SLEEP, STIR, AWAKE }

@export var points_per_second := 10.0
@export var caught_penalty := 5
@export var stun_seconds := 1.5
const STIR_SECONDS := 0.8
const NIGHT := Color("b29aee")

var monster := Monster.SLEEP
var monster_left := 0.0
var monster_time := 0.0
var twinkle := 0.0
var sparkle_clock := 0.0


func begin(roster: Dictionary) -> void:
	super.begin(roster)
	for player in participants.values():
		player["face_down"] = false


func setup_round() -> void:
	set_monster(Monster.SLEEP)
	var ids := ordered_ids()
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		player["points"] = 0.0
		player["stun"] = 0.0
		player["caught_this_look"] = false
		var t := (index + 0.5) / ids.size()
		avatar_at(ids[index], Vector2(arena.size.x * (0.1 + 0.8 * t), arena.size.y * (0.78 - sin(t * PI) * 0.1)), false)


## Phones report flips at any time; scoring only reads them during play.
func handle_action(id: String, action: String) -> void:
	if action == "face_up" or action == "face_down":
		if participants.has(id) and participants[id]["connected"]:
			participants[id]["face_down"] = action == "face_down"
		return
	super.handle_action(id, action)


func set_monster(state: Monster) -> void:
	monster = state
	monster_time = 0.0
	match state:
		Monster.SLEEP:
			monster_left = rng.randf_range(2.0, 5.0)
			for player in participants.values():
				player["caught_this_look"] = false
		Monster.STIR:
			monster_left = STIR_SECONDS
			sfx("warn", 0.8)
			cue_all("stir")
		Monster.AWAKE:
			monster_left = rng.randf_range(1.5, 2.5)
			sfx("horn", 0.7)
			shake_screen(0.35)


func play_step(delta: float) -> void:
	twinkle += delta
	monster_time += delta
	sparkle_clock -= delta
	var sparkle := sparkle_clock <= 0.0
	if sparkle:
		sparkle_clock = 0.25
	monster_left -= delta
	if monster_left <= 0.0:
		set_monster(Monster.STIR if monster == Monster.SLEEP else Monster.AWAKE if monster == Monster.STIR else Monster.SLEEP)
	for id in participants:
		var player: Dictionary = participants[id]
		player["stun"] = maxf(0.0, player["stun"] - delta)
		var exposed: bool = player["connected"] and not player["face_down"]
		if monster == Monster.AWAKE and exposed and not player["caught_this_look"]:
			catch(id)
		elif monster != Monster.AWAKE and exposed and fresh(player) and player["stun"] <= 0.0:
			player["points"] += points_per_second * delta
			if sparkle and avatars.has(id):
				fx.sparkle(arena.position + avatars[id].position + Vector2(rng.randf_range(-24, 24), -30), Color("fff3c4"), 1)
		player["score"] = floori(player["points"] + 0.00001)


func catch(id: String) -> void:
	var player: Dictionary = participants[id]
	player["caught_this_look"] = true
	player["stun"] = stun_seconds
	player["points"] = maxf(0.0, player["points"] - caught_penalty)
	cue(id, "caught")
	sfx("pop", 0.5)
	if avatars.has(id):
		var at: Vector2 = arena.position + avatars[id].position
		fx.pop_text(at + Vector2(0, -60), "CAUGHT! -%d" % caught_penalty, BAD_RED, 28)
		fx.ring(at, BAD_RED, 60.0, 6.0)


func animate_avatars(_delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var monster_at := Vector2(arena.size.x * 0.5, arena.size.y * 0.36)
	for id in avatars:
		var player: Dictionary = participants[id]
		var avatar: CharacterBody2D = avatars[id]
		var face: Control = avatar.get_node("Face")
		var hidden: bool = player["face_down"]
		face.look = (monster_at - avatar.position).normalized()
		face.sleepy = hidden or not player["connected"]
		avatar.scale = avatar.scale.lerp(Vector2(1.15, 0.6) if hidden else Vector2.ONE, 0.25)
		avatar.modulate = Color(1, 1, 1, 0.55) if hidden else Color(1, 0.6, 0.6) if player["stun"] > 0.0 else Color.WHITE
		face.hop = 0.0 if hidden else absf(sin(now * 5.0 + face.face_variant)) * 4.0


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	if player["stun"] > 0.0:
		return "CAUGHT!"
	if player["face_down"]:
		return "HIDDEN"
	if monster == Monster.STIR:
		return "HIDE NOW!"
	if not fresh(player):
		return "WAITING FOR MOTION"
	return "COLLECTING"


func phone_instructions(id: String) -> String:
	if participants[id]["face_down"]:
		return "Hidden and safe. Flip back up when the monster sleeps."
	if monster == Monster.STIR:
		return "It's waking up! Flip your phone face down!"
	return "Screen up to collect sparkles. %d so far." % participants[id]["score"]


func how_to_phone() -> String:
	return "Screen up collects. When the monster stirs, flip your phone face down to hide."


func tutorial_text() -> Array:
	return ["DON'T WAKE THE MONSTER.", "1   Calibrate with your screen facing up.\n2   Screen up: your slime collects sparkles.\n3   Monster STIRS? Flip your phone face down to hide.\nCaught looking: -%d. Most sparkles in %d seconds wins!" % [caught_penalty, int(round_seconds)]]


func caption() -> String:
	return "PEEKABOO  ·  screen up to collect, face down to hide"


func score_label(player: Dictionary) -> String:
	return "%d sparkles" % player["score"]


func status_fill(word: String) -> Color:
	match word:
		"COLLECTING":
			return Art.GOOD
		"HIDDEN":
			return NIGHT
		"CAUGHT!", "HIDE NOW!":
			return Art.BAD
	return super.status_fill(word)


func monster_center(area: Vector2) -> Vector2:
	return Vector2(area.x * 0.5, area.y * 0.34)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	# Moon and twinkling stars on the fluid night sky.
	Art.circle(canvas, Vector2(150, 190), 40, Color("fff3c4"), 5.0, false)
	canvas.draw_circle(Vector2(168, 178), 34, Color(0.2, 0.17, 0.4))
	for index in range(12):
		var point := Vector2(fmod(index * 271.0 + 90.0, area.x - 120.0) + 60.0, 130.0 + fmod(index * 97.0, 190.0))
		var radius := 6.0 + 3.0 * absf(sin(twinkle * 2.0 + index))
		Art.polygon(canvas, Art.star(point, radius, index), Color("fff3c4"), 0.0, Vector2(1, 2))
	# One big sticker hill for the slimes to sit on.
	var hill := PackedVector2Array()
	for index in range(41):
		var t := index / 40.0
		hill.append(Vector2(-20.0 + (area.x + 40.0) * t, area.y * 0.6 - sin(t * PI) * 56.0))
	hill.append(Vector2(area.x + 20, area.y + 40))
	hill.append(Vector2(-20, area.y + 40))
	Art.polygon(canvas, hill, Color("2f6b45"), 6.0, Vector2(0, -6))
	# The monster: a big sleepy slime.
	var at := monster_center(area)
	var breathe := sin(twinkle * 1.6) * 0.03
	Art.polygon(canvas, Art.blob(at, 96.0 * (1.0 + breathe), twinkle, 0.04), Color("3c2f6b"), 7.0, Vector2(6, 9))
	canvas.draw_circle(at + Vector2(-36, -44), 14, Color(1, 1, 1, 0.18))
	for side: float in [-1.0, 1.0]:
		var eye := at + Vector2(side * 34, -10)
		match monster:
			Monster.SLEEP:
				canvas.draw_arc(eye, 14.0, 0.25, PI - 0.25, 12, Color("ffd84d"), 5.0, true)
			Monster.STIR:
				var open := absf(sin(monster_time * 18.0))
				canvas.draw_circle(eye, 6.0 + open * 9.0, INK)
				canvas.draw_circle(eye, 3.0 + open * 7.0, Color("ffd84d"))
			Monster.AWAKE:
				Art.circle(canvas, eye, 19.0, Color("ffd84d"), 0.0, false)
				canvas.draw_circle(eye + Vector2(0, 3), 8.0, INK)
	if monster == Monster.AWAKE:
		canvas.draw_arc(at + Vector2(0, 34), 24.0, 0.2, PI - 0.2, 16, INK, 6.0, true)
	elif monster == Monster.SLEEP:
		for z in range(3):
			var rise := fmod(twinkle * 0.6 + z * 0.33, 1.0)
			Art.text(canvas, at + Vector2(110 + rise * 40.0, -60 - rise * 70.0), "Z", int(18 + z * 6), Color(1, 1, 1, 1.0 - rise), 6)
	if monster == Monster.STIR:
		Art.pill(canvas, at + Vector2(0, -132), "!", 34, Art.BAD)
	var word := "SLEEPING" if monster == Monster.SLEEP else "STIRRING… HIDE!" if monster == Monster.STIR else "LOOKING!"
	Art.pill(canvas, at + Vector2(0, 126), word, 22, Art.SOFT if monster == Monster.SLEEP else Art.GOLD if monster == Monster.STIR else Art.BAD)
	for id in avatars:
		var spot: Vector2 = avatars[id].position
		plate(canvas, id, spot + Vector2(0, 52))
		score_pill(canvas, spot + Vector2(0, -60), "%d" % participants[id]["score"])


## Bushes go in front of hiding slimes, so they really look hidden.
func draw_front(canvas: Control) -> void:
	for id in avatars:
		if not participants[id]["face_down"]:
			continue
		var spot: Vector2 = avatars[id].position + Vector2(0, 4)
		for leaf: Vector2 in [Vector2(-24, 6), Vector2(24, 6), Vector2(0, -10)]:
			Art.circle(canvas, spot + leaf, 21, Color("3b8455"), 3.0, false)
	if monster == Monster.AWAKE:
		canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(1, 0.85, 0.3, 0.07))
