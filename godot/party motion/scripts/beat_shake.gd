# Beat Shake: notes slide into a ring on a 100 BPM beat; give a sharp shake as
# each one lands. Everyone gets the same notes.
# Guideline: we have time requirements. A ±0.15 s window is about what people
# perceive as "on the beat", ±0.30 s still feels close, and a fixed 0.10 s
# allowance absorbs relay lag so the network doesn't decide who wins.
extends "res://party motion/scripts/party_game.gd"

@export var bpm := 100.0
@export var perfect_window := 0.15
@export var good_window := 0.30
## Shakes arrive this much after the player made them (phone → relay → TV).
@export var lag_allowance := 0.10
@export var lead_in := 2.0
## Rising-edge thresholds on the phone's 0-1 shake level.
const ARM_BELOW := 0.35
const HIT_ABOVE := 0.55
## x = note on that beat. Repeats; learnable on purpose.
const PATTERN := "x.x.xxx.x.x.xx.x"
const PIXELS_PER_SECOND := 320.0

var notes: Array = []
var clock := 0.0
var last_beat := -1


func setup_round() -> void:
	clock = 0.0
	last_beat = -1
	notes.clear()
	var beat := 60.0 / bpm
	var index := 0
	while lead_in + index * beat < round_seconds - 1.0:
		if PATTERN[index % PATTERN.length()] == "x":
			notes.append(lead_in + index * beat)
		index += 1
	for player in participants.values():
		player["armed"] = true
		player["judged"] = {}
		player["next_note"] = 0
		player["word"] = ""
		player["word_age"] = 9.0
		player["perfects"] = 0
	var ids := ordered_ids()
	for index_id in range(ids.size()):
		avatar_at(ids[index_id], Vector2(160, row_y(index_id)), false)


func row_y(index: int) -> float:
	var top := 170.0
	var height := (arena.size.y - top - 50.0) / maxi(1, participants.size())
	return top + height * (index + 0.5)


func ring_x() -> float:
	return 260.0


func play_step(delta: float) -> void:
	clock += delta
	var beat := floori(clock / (60.0 / bpm))
	if beat != last_beat:
		last_beat = beat
		sfx("tick", 1.6 if beat % 4 == 0 else 1.3, -10.0)
	var judged_until := clock - lag_allowance - good_window
	for id in participants:
		var player: Dictionary = participants[id]
		player["word_age"] += delta
		# Notes that slid past unhit count as misses.
		while player["next_note"] < notes.size() and notes[player["next_note"]] < judged_until:
			if not player["judged"].has(player["next_note"]):
				player["judged"][player["next_note"]] = "MISS"
				say(id, "MISS", "")
			player["next_note"] += 1


## Sharp shakes only: the level must dip below ARM_BELOW before it counts again.
func on_packet(id: String) -> void:
	var player: Dictionary = participants[id]
	var level: float = player["shake"]
	if level < ARM_BELOW:
		player["armed"] = true
	elif level > HIT_ABOVE and player["armed"]:
		player["armed"] = false
		hit(id, clock - lag_allowance)


func hit(id: String, at: float) -> void:
	var player: Dictionary = participants[id]
	var best := -1
	var best_gap := INF
	for index in range(player["next_note"], notes.size()):
		if player["judged"].has(index):
			continue
		var gap := absf(notes[index] - at)
		if gap < best_gap:
			best_gap = gap
			best = index
		if notes[index] > at + good_window:
			break
	if best >= 0 and best_gap <= perfect_window:
		player["judged"][best] = "PERFECT"
		player["score"] += 3
		player["perfects"] += 1
		say(id, "PERFECT!", "perfect")
		sfx("ding", 1.3, -6.0)
	elif best >= 0 and best_gap <= good_window:
		player["judged"][best] = "GOOD"
		player["score"] += 1
		say(id, "GOOD", "good")
	else:
		say(id, "MISS", "miss")


func say(id: String, word: String, cue_name: String) -> void:
	participants[id]["word"] = word
	participants[id]["word_age"] = 0.0
	if not cue_name.is_empty():
		cue(id, cue_name)
	if avatars.has(id) and word != "MISS":
		fx.pop_text(arena.position + Vector2(ring_x(), avatars[id].position.y - 40), word, OK_GREEN if word == "PERFECT!" else Color("ffd84d"), 26)


func animate_avatars(_delta: float) -> void:
	var beat_phase := fmod(clock, 60.0 / bpm) / (60.0 / bpm)
	for id in avatars:
		var face: Control = avatars[id].get_node("Face")
		face.sleepy = not participants[id]["connected"]
		face.hop = maxf(0.0, 1.0 - beat_phase * 4.0) * 10.0
		face.look = Vector2(1, 0)


func status_word(id: String) -> String:
	var player: Dictionary = participants[id]
	if not player["connected"]:
		return "RECONNECTING"
	if player["word_age"] < 0.5:
		return player["word"]
	return "SHAKE ON THE BEAT" if fresh(player) else "WAITING FOR MOTION"


func phone_instructions(id: String) -> String:
	return "One sharp shake as each note hits the ring. %d points." % participants[id]["score"]


func how_to_phone() -> String:
	return "Give one sharp shake each time a note lands in the ring."


func tutorial_text() -> Array:
	return ["FEEL THE BEAT.", "1   Calibrate, then grip your phone tight.\n2   Notes slide into the ring. Listen for the tick.\n3   One sharp shake as a note lands: PERFECT 3, GOOD 1.\nSame notes for everyone. Most points in %d seconds wins!" % int(round_seconds)]


func caption() -> String:
	return "BEAT SHAKE  ·  one sharp shake per note  ·  PERFECT 3 · GOOD 1"


func score_label(player: Dictionary) -> String:
	return "%d pts · %d perfect" % [player["score"], player["perfects"]]


func status_fill(word: String) -> Color:
	match word:
		"PERFECT!":
			return Art.GOOD
		"GOOD":
			return Art.GOLD
		"MISS":
			return Art.BAD
		"SHAKE ON THE BEAT":
			return Color.WHITE
	return super.status_fill(word)


func draw_stage(canvas: Control) -> void:
	var area := canvas.size
	var beat_phase := fmod(clock, 60.0 / bpm) / (60.0 / bpm)
	var thump := maxf(0.0, 1.0 - beat_phase * 3.0)
	# Speaker stack on the right thumps with the beat.
	for stack in range(2):
		var box := Rect2(area.x - 150, area.y * (0.2 + stack * 0.38), 116, 170)
		Art.rect(canvas, box, Color("2a2148"), 18, 5, 2, Vector2(4, 6))
		var cone := box.get_center() + Vector2(0, 14)
		Art.circle(canvas, cone, 30 + thump * 6, Color("4a4166"), 3.0, false)
		canvas.draw_circle(cone, 10 + thump * 3, INK)
		Art.circle(canvas, box.get_center() + Vector2(0, -56), 10, Color("4a4166"), 2.0, false)
	var ids := ordered_ids()
	var row_height := minf(84.0, (area.y - 220.0) / maxi(1, ids.size()))
	for index in range(ids.size()):
		var player: Dictionary = participants[ids[index]]
		var y := row_y(index)
		var row := Rect2(Vector2(ring_x() - 50, y - row_height * 0.36), Vector2(area.x - ring_x() - 220, row_height * 0.72))
		Art.rect(canvas, row, Color(0.08, 0.06, 0.16, 0.82), 18, 4, 2, Vector2(4, 5))
		# Notes still to come in this row.
		for note_index in range(player["next_note"], notes.size()):
			var x: float = ring_x() + (notes[note_index] - clock) * PIXELS_PER_SECOND
			if x > row.end.x - 26:
				break
			var result: String = player["judged"].get(note_index, "")
			if result == "PERFECT" or result == "GOOD":
				continue
			Art.circle(canvas, Vector2(x, y), minf(13.0, row_height * 0.18), theme_accent, 2.5)
		var word := status_word(ids[index])
		var ring_color := status_fill(word) if word in ["PERFECT!", "GOOD", "MISS"] else Color.WHITE
		var ring_radius := minf(24.0, row_height * 0.3) + thump * 3.0
		canvas.draw_arc(Vector2(ring_x(), y), ring_radius, 0, TAU, 40, INK, 11.0, true)
		canvas.draw_arc(Vector2(ring_x(), y), ring_radius, 0, TAU, 40, ring_color, 6.0, true)
		Art.text(canvas, Vector2(70, y - 2), player["name"], 15, Color.WHITE, 6)
		if word in ["PERFECT!", "GOOD", "MISS"]:
			Art.pill(canvas, Vector2(ring_x() + 70, y - row_height * 0.36 - 4), word, 13, ring_color)
		score_pill(canvas, Vector2(row.end.x + 34, y), "%d" % player["score"], 16)
